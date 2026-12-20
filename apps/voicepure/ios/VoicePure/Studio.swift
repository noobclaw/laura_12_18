import SwiftUI
import AVFoundation

let demos = ["wind","hum","cafe"]
let formats = ["M4A · AAC","WAV · 16-bit","WAV · 24-bit","MOV"]

enum Panel: String, Identifiable {
    case settings, pro, export, destination, share, custom
    var id: String { rawValue }
}

@MainActor final class Studio: ObservableObject {
    @Published var result: Render?
    @Published var mix = presets[1]
    @Published var panel: Panel?
    @Published var playing = false
    @Published var clean = true
    @Published var position = 0.0
    @Published var progress = ""
    @Published var error = false
    @Published var format = 0
    @Published var urls = [URL]()
    @Published var card: UIImage?
    @Published var importing = false
    var batch = false
    var countFree = false
    private var players = [AVAudioPlayer]()
    private var scheduledStart = 0.0
    private var update: Task<Void,Never>?
    private var worker: Task<Render,Error>?
    private var partialBatch = false
    private static let root: URL = {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("VoicePure",isDirectory:true)
        // Only clear this app's scratch media, once per process.
        try? FileManager.default.removeItem(at:url)
        return url
    }()
    private let session = Studio.root.appendingPathComponent(UUID().uuidString,isDirectory:true)

    private func directory() throws -> URL {
        let dir = session.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        return dir
    }
    func compare(_ processed: Bool) {
        clean = processed
        for (i,p) in players.enumerated() { p.volume = processed == (i == 1) ? 1 : 0 }
    }
    func pause() {
        players.forEach { $0.pause() }
        playing = false
    }
    func toggle() {
        guard let first = players.first else { return }
        if playing { pause(); return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback,mode:.default)
            try session.setActive(true)
            let time = first.deviceCurrentTime + 0.05
            scheduledStart = time
            for player in players {
                player.currentTime = position
                guard player.play(atTime:time) else { throw MediaError.invalid }
            }
            playing = true
        } catch { pause(); self.error = true }
    }
    func seek(_ seconds: Double) {
        position = min(result?.source.seconds ?? 0,max(0,seconds))
        players.forEach { $0.currentTime = position }
    }
    func tick() {
        guard playing, let player = players.first, player.deviceCurrentTime >= scheduledStart else { return }
        if !player.isPlaying { pause(); seek(0) }
        else { position = player.currentTime }
    }
    private func install(_ next: Render, reset: Bool) throws {
        let pair = try [next.source.raw,next.clean].map { try AVAudioPlayer(contentsOf:$0) }
        guard pair.allSatisfy({ $0.prepareToPlay() }) else { throw MediaError.invalid }
        let resume = !reset && playing
        let old = result
        pause()
        players = pair
        result = next
        mix = next.mix
        compare(reset ? true : clean)
        seek(reset ? 0 : position)
        if resume { toggle() }
        if let old {
            try? FileManager.default.removeItem(at:reset ? old.source.raw.deletingLastPathComponent() : old.clean)
        }
    }
    func change(_ new: Mix) {
        mix = new
        update?.cancel()
        worker?.cancel()
        guard let current = result, current.mix != new else { return }
        let target = current.clean.deletingLastPathComponent().appendingPathComponent(UUID().uuidString+".wav")
        update = Task {
            do {
                try await Task.sleep(nanoseconds:180_000_000)
                let job = Task.detached(priority:.userInitiated) {
                    try Media.render(current.source,to:target,mix:new)
                }
                worker = job
                let next = try await job.value
                try Task.checkCancellation()
                try install(next,reset:false)
            } catch {
                try? FileManager.default.removeItem(at:target)
                if !Task.isCancelled { mix = current.mix; self.error = true }
            }
        }
    }

    func load(_ url: URL? = nil, kind: Int = 0, autoplay: Bool = false) {
        guard progress.isEmpty else { return }
        update?.cancel()
        worker?.cancel()
        pause()
        progress = "…"
        let params = url == nil ? presets[[1,2,0][kind]] : mix
        Task {
            defer { progress = "" }
            do {
                let dir = try directory()
                var installed = false
                defer { if !installed { try? FileManager.default.removeItem(at:dir) } }
                let next = try await Task.detached(priority:.userInitiated) {
                    let source: Source
                    if let url { source = try await Media.decode(url,dir:dir) }
                    else { source = try Media.generate(dir,kind:kind) }
                    return try Media.render(source,to:dir.appendingPathComponent("Clean.wav"),mix:params)
                }.value
                try install(next,reset:true)
                installed = true
                if autoplay { toggle() }
            } catch { mix = result?.mix ?? params; self.error = true }
        }
    }

    func save(strip: Bool, free: Bool) {
        guard let current = result, current.mix == mix, progress.isEmpty else { return }
        pause()
        let choice = format
        panel = nil
        progress = "…"
        Task {
            defer { progress = "" }
            do {
                let dir = try directory()
                let file = try await Media.save(current,format:choice,strip:strip,dir:dir,name:"VoicePure")
                countFree = free
                urls = [file]
                await presentDestination()
            } catch { self.error = true }
        }
    }
    // The export sheet may still be animating out when a WAV copy completes.
    private func presentDestination() async {
        try? await Task.sleep(nanoseconds:450_000_000)
        panel = .destination
    }
    func sheetDismissed() {
        guard progress.isEmpty, !urls.isEmpty else { return }
        for file in urls { try? FileManager.default.removeItem(at:file.deletingLastPathComponent()) }
        urls = []
        countFree = false
        if partialBatch { partialBatch = false; error = true }
    }
    func runBatch(_ items: [URL], wav: Bool, strip: Bool) {
        guard !items.isEmpty && progress.isEmpty else { return }
        pause()
        update?.cancel()
        worker?.cancel()
        let params = mix
        if let result { mix = result.mix }
        progress = "…"
        Task {
            defer { progress = "" }
            var saved = [URL]()
            for (index,item) in items.enumerated() {
                progress = "\(index+1) / \(items.count)"
                do {
                    let work = try directory()
                    defer { try? FileManager.default.removeItem(at:work) }
                    let output = try directory()
                    let file = try await Task.detached(priority:.userInitiated) {
                        let source = try await Media.decode(item,dir:work)
                        let rendered = try Media.render(source,to:work.appendingPathComponent("Clean.wav"),mix:params)
                        return try await Media.save(rendered,format:wav ? 1 : 0,strip:strip,dir:output,name:"VoicePure-\(index+1)")
                    }.value
                    saved.append(file)
                } catch { continue }
            }
            guard !saved.isEmpty else { self.error = true; return }
            partialBatch = saved.count != items.count
            countFree = false
            urls = saved
            await presentDestination()
        }
    }
}

struct Destination: UIViewControllerRepresentable {
    let urls: [URL]
    let complete: (Bool) -> Void
    class Coordinator: NSObject, UIDocumentPickerDelegate {
        let complete: (Bool) -> Void
        init(_ complete: @escaping (Bool) -> Void) { self.complete = complete }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            complete(!urls.isEmpty)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { complete(false) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(complete) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting:urls,asCopy:true)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

struct ShareCard: UIViewControllerRepresentable {
    let image: UIImage
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[image],applicationActivities:nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
