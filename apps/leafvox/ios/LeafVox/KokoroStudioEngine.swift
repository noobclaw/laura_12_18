import AVFoundation
import Combine
import Foundation
#if canImport(FluidAudio)
import FluidAudio
#endif

@MainActor final class KokoroStudioEngine: ObservableObject {
    static let directory = URL.applicationSupportDirectory.appending(path:"Kokoro",directoryHint:.isDirectory)
    private static var marker: URL { directory.appending(path:"ready") }
    @Published private(set) var ready = FileManager.default.fileExists(atPath:KokoroStudioEngine.marker.path)
    @Published private(set) var loading = false
    @Published var failed = false
    private var downloadTask: Task<Void,Never>?
    private var player: AVAudioPlayer?
    private var ahead: (text: String, speed: Float, audio: Task<Data,Error>)?
    #if canImport(FluidAudio)
    private let manager = KokoroAneManager(variant: .english, directory: KokoroStudioEngine.directory)
    // Type-check the full integration on Simulator without downloading or running models.
    #if targetEnvironment(simulator)
    private static let supportsStudio = false
    #else
    private static let supportsStudio = true
    #endif
    #endif
    func download() {
        guard !loading else { return }
        loading = true; failed = false
        downloadTask = Task {
            defer { self.loading = false }
            #if canImport(FluidAudio)
            guard Self.supportsStudio else { self.failed = true; return }
            do {
                var dir = Self.directory
                try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try dir.setResourceValues(values)
                try await self.manager.initialize()
                try await self.manager.prepareEnglishFrontend()
                try Task.checkCancellation()
                try Data().write(to:Self.marker,options:.atomic)
                self.ready = true
            } catch {
                self.failed = !Task.isCancelled
                await self.clear()
            }
            #else
            self.failed = true
            #endif
        }
    }
    func cancel() { downloadTask?.cancel() }
    func clear() async {
        stop(); ready = false
        #if canImport(FluidAudio)
        await manager.cleanup()
        #endif
        if FileManager.default.fileExists(atPath:Self.directory.path) {
            do { try FileManager.default.removeItem(at:Self.directory) } catch { failed = true }
        }
    }
    func stop() {
        ahead?.audio.cancel(); ahead = nil
        player?.stop(); player = nil
    }
    func play(_ text: String, speed: Float, next: String?, progress: (Double) -> Void) async throws {
        #if canImport(FluidAudio)
        guard Self.supportsStudio, ready else { throw ImportFailure.invalid }
        if !(await manager.isAvailable()) { try await manager.initialize() }
        let wav: Data
        if let cached = ahead, cached.text == text && cached.speed == speed {
            wav = try await cached.audio.value
        } else {
            ahead?.audio.cancel()
            wav = try await manager.synthesize(text:text,voice:"af_heart",speed:speed)
        }
        try Task.checkCancellation()
        ahead = nil
        let audio = try AVAudioPlayer(data: wav)
        guard audio.format.sampleRate == 24000, audio.play() else { throw ImportFailure.invalid }
        player = audio
        if let next {
            let model = manager
            let task = Task<Data,Error> {
                try Task.checkCancellation()
                return try await model.synthesize(text:next,voice:"af_heart",speed:speed)
            }
            ahead = (next,speed,task)
        }
        while audio.isPlaying {
            try await Task.sleep(for:.milliseconds(30))
            try Task.checkCancellation()
            progress(audio.currentTime/max(0.001,audio.duration))
        }
        try Task.checkCancellation()
        #else
        throw ImportFailure.invalid
        #endif
    }
}
