import AVFoundation
import Speech
import SwiftUI
#if canImport(WhisperKit)
import WhisperKit
#endif

enum WhisperVariant: String, CaseIterable, Identifiable {
    case tiny, base
    var id: String { rawValue }
    var modelId: String { "openai_whisper-" + rawValue }
    var label: String { self == .tiny ? "Whisper Tiny CoreML" : "Whisper Base CoreML" }
    var bytesLabel: String { self == .tiny ? "75 MB" : "142 MB" }
    var root: URL { CaptionProject.folder.appendingPathComponent(modelId, isDirectory: true) }
    var marker: URL { root.appendingPathComponent("ready.txt") }
    var cached: URL? {
        guard let relative = try? String(contentsOf: marker, encoding:.utf8) else { return nil }
        let path = root.appendingPathComponent(relative)
        return FileManager.default.fileExists(atPath:path.path) ? path : nil
    }
}

@MainActor
final class ModelManager: ObservableObject {
    @Published var downloading: WhisperVariant?
    @Published var progress = 0.0
    @Published var failed = false
    private var task: Task<Void,Never>?

    func cancel() { task?.cancel() }
    func delete(_ variant: WhisperVariant) {
        do { try FileManager.default.removeItem(at:variant.root); objectWillChange.send() }
        catch { failed = true }
    }
    func download(_ variant: WhisperVariant) {
        guard downloading == nil else { return }
        downloading = variant
        progress = 0
        task = Task {
            defer { downloading = nil }
            do {
                #if canImport(WhisperKit)
                var root = variant.root
                try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try root.setResourceValues(values)
                let folder = try await WhisperKit.download(variant:variant.modelId,downloadBase:root) { progress in
                    let fraction = progress.fractionCompleted
                    Task { @MainActor in self.progress = fraction }
                }
                try Task.checkCancellation()
                // Load tokenizer and weights before advertising offline readiness.
                let config = WhisperKitConfig(model:variant.modelId,downloadBase:root,
                                              modelFolder:folder.path,load:true,download:true)
                _ = try await WhisperKit(config)
                try Task.checkCancellation()
                guard folder.path.hasPrefix(root.path + "/") else { throw StudioError.invalid }
                try String(folder.path.dropFirst(root.path.count+1)).write(to:variant.marker,atomically:true,encoding:.utf8)
                #else
                throw StudioError.unavailable
                #endif
            } catch {
                try? FileManager.default.removeItem(at:variant.root)
                if !Task.isCancelled { failed = true }
            }
        }
    }
}

enum DualTranscriptionEngine {
    static func request(_ url: URL) -> SFSpeechURLRecognitionRequest {
        let request = SFSpeechURLRecognitionRequest(url:url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        return request
    }

    private static func instant(_ url: URL, locale: Locale) async throws -> [TimedWord] {
        let permission = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning:$0) }
        }
        guard permission == .authorized, let recognizer = SFSpeechRecognizer(locale:locale),
              recognizer.supportsOnDeviceRecognition else { throw StudioError.unavailable }
        let stream = AsyncThrowingStream<[TimedWord],Error> { continuation in
            let task = recognizer.recognitionTask(with:request(url)) { result,error in
                if let result, result.isFinal {
                    continuation.yield(result.bestTranscription.segments.map { s in
                        TimedWord(text:s.substring,startMs:Int((s.timestamp*1000).rounded()),
                                  endMs:Int(((s.timestamp+s.duration)*1000).rounded()))
                    })
                    continuation.finish()
                } else if let error { continuation.finish(throwing:error) }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
        for try await words in stream { return words }
        throw StudioError.unavailable
    }

    static func transcribe(_ video: URL, variant: WhisperVariant?, locale: Locale) async throws -> WordLockedTimelineEngine {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a")
        defer { try? FileManager.default.removeItem(at:url) }
        let asset = AVURLAsset(url:video)
        guard !(try await asset.loadTracks(withMediaType:.audio)).isEmpty,
              let session = AVAssetExportSession(asset:asset,presetName:AVAssetExportPresetAppleM4A)
        else { throw StudioError.unavailable }
        session.outputURL = url
        session.outputFileType = .m4a
        await session.export()
        guard session.status == .completed else { throw StudioError.unavailable }
        let raw: [TimedWord]
        if let variant {
            #if canImport(WhisperKit)
            guard let folder = variant.cached else { throw StudioError.unavailable }
            let config = WhisperKitConfig(model:variant.modelId,downloadBase:variant.root,
                                          modelFolder:folder.path,load:true,download:false)
            let kit = try await WhisperKit(config)
            let results: [TranscriptionResult] = try await kit.transcribe(
                audioPath:url.path,decodeOptions:DecodingOptions(detectLanguage:true,skipSpecialTokens:true,wordTimestamps:true))
            var words: [TimedWord] = []
            for result in results {
                for segment in result.segments {
                    for word in segment.words ?? [] {
                        let text: String = word.word.trimmingCharacters(in: .whitespacesAndNewlines)
                        let startMs: Int = Int((word.start * 1000).rounded())
                        let endMs: Int = Int((word.end * 1000).rounded())
                        words.append(TimedWord(text: text, startMs: startMs, endMs: endMs))
                    }
                }
            }
            raw = words
            #else
            throw StudioError.unavailable
            #endif
        } else { raw = try await instant(url,locale:locale) }
        var clean = [TimedWord]()
        for w in raw where !w.text.isEmpty {
            let a = max(w.startMs,clean.last?.endMs ?? 0)
            guard w.endMs > a else { continue }
            clean.append(TimedWord(text:w.text,startMs:a,endMs:w.endMs))
        }
        guard !clean.isEmpty else { throw StudioError.unavailable }
        var timeline = WordLockedTimelineEngine(cues:[CaptionCue(words:clean)])
        timeline.autoRewrap()
        return timeline
    }

    static func waveform(url: URL, duration: Double) async throws -> [Float] {
        let asset = AVURLAsset(url:url)
        guard let track = try await asset.loadTracks(withMediaType:.audio).first else { return [] }
        let reader = try AVAssetReader(asset:asset)
        let output = AVAssetReaderTrackOutput(track:track,outputSettings:[
            AVFormatIDKey:kAudioFormatLinearPCM, AVLinearPCMBitDepthKey:16,
            AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false])
        guard reader.canAdd(output) else { return [] }
        reader.add(output)
        guard reader.startReading() else { return [] }
        var peaks = [Float](repeating:0,count:max(1,Int(ceil(duration*32))))
        while let sample = output.copyNextSampleBuffer() {
            guard let data = CMSampleBufferGetDataBuffer(sample) else { continue }
            let index = Int(CMSampleBufferGetPresentationTimeStamp(sample).seconds*32)
            guard peaks.indices.contains(index) else { continue }
            var ptr: UnsafeMutablePointer<Int8>?
            var length = 0
            guard CMBlockBufferGetDataPointer(data,atOffset:0,lengthAtOffsetOut:&length,totalLengthOut:nil,
                                               dataPointerOut:&ptr) == 0, let ptr else { continue }
            ptr.withMemoryRebound(to:Int16.self,capacity:length/2) { samples in
                for i in stride(from:0,to:length/2,by:8) {
                    peaks[index] = max(peaks[index],abs(Float(samples[i]))/32768)
                }
            }
        }
        return peaks
    }
}
