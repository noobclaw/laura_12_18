import AVFoundation
import UIKit

enum CaptionArtwork {
    static let gold = UIColor(red: 245/255, green: 183/255, blue: 49/255, alpha: 1)
    static let coral = UIColor(red: 1, green: 77/255, blue: 46/255, alpha: 1)

    // Shared metrics keep the player, PNGs and exported frames aligned.
    struct Layout {
        let rows: [[TimedWord]]
        let font: UIFont
        let height: CGFloat
        let preset: StudioPreset
        func label(_ w: TimedWord) -> NSString {
            (preset == .box ? w.text.uppercased() : w.text) as NSString
        }
        func cell(_ w: TimedWord) -> CGFloat {
            label(w).size(withAttributes:[.font:font]).width + font.pointSize*0.32
        }
        func span(_ row: [TimedWord]) -> CGFloat { row.reduce(0) { $0 + cell($1) } }
    }
    static func layout(_ cue: CaptionCue, style: CaptionStyle, width: CGFloat) -> Layout {
        let preset = style.preset
        var point = CGFloat(style.size) * width / 460
        let family = preset == .cinema ? "Georgia-Italic" : preset == .minimal ? "Inter-Medium" : "Inter-Bold"
        let rows = cue.words.reduce(into: [[TimedWord]]()) { lines, word in
            if lines.isEmpty || word.breakBefore { lines.append([]) }
            lines[lines.count-1].append(word)
        }
        func label(_ word: TimedWord) -> NSString {
            (preset == .box ? word.text.uppercased() : word.text) as NSString
        }
        func face() -> UIFont { UIFont(name: family, size: point) ?? .boldSystemFont(ofSize: point) }
        func length(_ row: [TimedWord], _ font: UIFont) -> CGFloat {
            row.reduce(CGFloat.zero) { $0 + label($1).size(withAttributes: [.font:font]).width + font.pointSize*0.32 }
        }
        let longest = rows.map { length($0, face()) }.max() ?? 1
        point *= min(1, width*0.92 / max(1,longest))
        let font = face()
        let step = point * 1.43
        return Layout(rows:rows,font:font,height:ceil(step * CGFloat(rows.count) + point*0.4),preset:preset)
    }
    static func draw(_ cue: CaptionCue, style: CaptionStyle, width: CGFloat, active: String?) -> UIImage {
        let plan = layout(cue,style:style,width:width)
        let font = plan.font, point = plan.font.pointSize, preset = style.preset
        let step = point * 1.43
        let size = CGSize(width:width,height:plan.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let ctx = renderer.cgContext
            for (i,row) in plan.rows.enumerated() {
                let span = plan.span(row)
                var x = preset == .third ? width*0.04 : (width-span)/2
                let y = CGFloat(i)*step + point*0.2
                let band = CGRect(x:x, y:y, width:span, height:step)
                if preset == .box || preset == .third {
                    ctx.setFillColor((preset == .box ? UIColor.white : UIColor.black.withAlphaComponent(0.82)).cgColor)
                    ctx.fill(band)
                    if preset == .third {
                        ctx.setFillColor(coral.cgColor)
                        ctx.fill(CGRect(x:x, y:y, width:point*0.09, height:step))
                    }
                }
                for w in row {
                    let s = plan.label(w)
                    let hot = active == w.id || w.isEmphasized
                    let measure = s.size(withAttributes: [.font:font])
                    let cell = measure.width + point*0.32
                    var color: UIColor = preset == .box ? .black : preset == .coral ? coral : .white
                    if hot && preset == .gold {
                        gold.setFill()
                        UIBezierPath(roundedRect: CGRect(x:x,y:y,width:cell,height:step),cornerRadius:point*0.23).fill()
                        color = .black
                    } else if hot { color = preset == .box ? coral : gold }
                    ctx.saveGState()
                    if color != .black && preset != .box {
                        ctx.setShadow(offset: CGSize(width:0,height:point*0.06), blur:point*0.12, color:UIColor.black.cgColor)
                    }
                    s.draw(at: CGPoint(x:x+point*0.16,y:y+(step-measure.height)/2),
                           withAttributes:[.font:font,.foregroundColor:color])
                    ctx.restoreGState()
                    x += cell
                }
            }
        }
    }
}

enum NativeFPSVideoBurnInExporter {
    static func export(source: URL, cues: [CaptionCue], style: CaptionStyle, fpsLimit: Int = 0) async throws -> URL {
        let asset = AVURLAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw StudioError.invalid }
        let audio = try await asset.loadTracks(withMediaType: .audio)
        let duration = try await asset.load(.duration)
        let (raw, transform, nominal) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
        let timeScale = try await track.load(.naturalTimeScale)
        let bounds = CGRect(origin: .zero, size: raw).applying(transform).standardized
        guard duration.isNumeric, duration.seconds > 0, bounds.width.isFinite, bounds.height.isFinite,
              bounds.width > 0, bounds.height > 0 else { throw StudioError.invalid }
        func even(_ dimension: CGFloat) -> CGFloat { max(2, ceil(dimension / 2) * 2) }
        let size = CGSize(width: even(bounds.width), height: even(bounds.height))
        let sourceFPS = nominal > 0 ? nominal : 30
        let minimumDelta = fpsLimit > 0 ? 1.0 / Double(fpsLimit) - 0.0005 : 0
        // Keeping original timestamps limits a constant-rate source to whole frame steps.
        let frameStep = max(1, ceil(Double(sourceFPS) * minimumDelta))
        let fps = sourceFPS / Float(frameStep)

        let reader = try AVAssetReader(asset: asset)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        do {
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            output.alwaysCopiesSampleData = false
            let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: Int(size.width), AVVideoHeightKey: Int(size.height),
                AVVideoCompressionPropertiesKey: [
                    AVVideoExpectedSourceFrameRateKey: fps, AVVideoAllowFrameReorderingKey: false
                ] as [String: Any]
            ])
            if timeScale > 0 { input.mediaTimeScale = timeScale }
            let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
                kCVPixelBufferWidthKey as String: Int(size.width), kCVPixelBufferHeightKey as String: Int(size.height),
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
            ])
            var renderer = FrameRenderer(raw: raw, transform: transform, bounds: bounds, size: size,
                                         cues: cues, style: style)
            var lastPTS: CMTime?
            let video = try TrackPump(reader: reader, output: output, writer: writer, input: input) { sample in
                let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                guard pts.isNumeric else { throw StudioError.invalid }
                if fpsLimit > 0, let lastPTS, CMTimeSubtract(pts, lastPTS).seconds < minimumDelta { return }
                guard let source = CMSampleBufferGetImageBuffer(sample), let pool = adaptor.pixelBufferPool
                else { throw StudioError.exportFailed }
                let ptsMs = Int((pts.seconds * 1000).rounded())
                let frame = try renderer.render(source, pool: pool, ptsMs: ptsMs)
                guard adaptor.append(frame, withPresentationTime: pts) else { throw writer.error ?? StudioError.exportFailed }
                lastPTS = pts
            }
            var pumps = [video]
            if let sound = audio.first {
                pumps.append(try await audioPump(track: sound, reader: reader, writer: writer))
            }
            guard reader.startReading() else { throw reader.error ?? StudioError.exportFailed }
            guard writer.startWriting() else { throw writer.error ?? StudioError.exportFailed }
            writer.startSession(atSourceTime: .zero)
            try await withThrowingTaskGroup(of: Void.self) { group in
                for pump in pumps { group.addTask { try await pump.run() } }
                // Propagate the first failure immediately, cancelling any backpressured sibling.
                while try await group.next() != nil {}
            }
            guard reader.status == .completed else { throw reader.error ?? StudioError.exportFailed }
            guard writer.status == .writing else { throw writer.error ?? StudioError.exportFailed }
            writer.endSession(atSourceTime: duration)
            await writer.finishWriting()
            guard writer.status == .completed else { throw writer.error ?? StudioError.exportFailed }
            _ = try await ExportIntegrityVerifier.verify(url, sourceHadAudio: !audio.isEmpty, expectedFPS: fps)
            return url
        } catch {
            if reader.status == .reading { reader.cancelReading() }
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private static func audioPump(track: AVAssetTrack, reader: AVAssetReader, writer: AVAssetWriter) async throws -> TrackPump {
        let formats = try await track.load(.formatDescriptions)
        guard let format = formats.first,
              let stream = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              stream.mChannelsPerFrame > 0 else { throw StudioError.invalid }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ])
        var settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVEncoderBitRateKey: 128_000,
            AVSampleRateKey: stream.mSampleRate == 48_000 ? 48_000 : 44_100,
            AVNumberOfChannelsKey: Int(stream.mChannelsPerFrame)
        ]
        if stream.mChannelsPerFrame > 2 {
            var length = 0
            guard let layout = CMAudioFormatDescriptionGetChannelLayout(format, sizeOut: &length)
            else { throw StudioError.invalid }
            settings[AVChannelLayoutKey] = Data(bytes: layout, count: length)
        }
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        return try TrackPump(reader: reader, output: output, writer: writer, input: input) { sample in
            guard input.append(sample) else { throw writer.error ?? StudioError.exportFailed }
        }
    }

    // Each input, its append closure and all mutable state are confined to one serial queue.
    private final class TrackPump: @unchecked Sendable {
        private let queue: DispatchQueue
        private let reader: AVAssetReader
        private let output: AVAssetReaderTrackOutput
        private let writer: AVAssetWriter
        private let input: AVAssetWriterInput
        private let append: (CMSampleBuffer) throws -> Void
        private var continuation: CheckedContinuation<Void, Error>?
        private var cancelled = false

        init(reader: AVAssetReader, output: AVAssetReaderTrackOutput, writer: AVAssetWriter,
             input: AVAssetWriterInput, append: @escaping (CMSampleBuffer) throws -> Void) throws {
            guard reader.canAdd(output), writer.canAdd(input) else { throw StudioError.exportFailed }
            reader.add(output)
            writer.add(input)
            self.reader = reader
            self.output = output
            self.writer = writer
            self.input = input
            self.append = append
            queue = DispatchQueue(label: "CueWeave.export.\(input.mediaType.rawValue)")
        }

        func run() async throws {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
                    queue.async {
                        guard !self.cancelled else { done.resume(throwing: CancellationError()); return }
                        self.continuation = done
                        self.input.requestMediaDataWhenReady(on: self.queue) { [weak self] in self?.drain() }
                    }
                }
            } onCancel: {
                self.queue.async {
                    self.cancelled = true
                    self.finish(CancellationError())
                }
            }
        }

        private func drain() {
            guard continuation != nil else { return }
            do {
                while input.isReadyForMoreMediaData {
                    let hasSample = try autoreleasepool { () throws -> Bool in
                        guard let sample = output.copyNextSampleBuffer() else { return false }
                        try append(sample)
                        return true
                    }
                    if !hasSample {
                        guard reader.status == .reading || reader.status == .completed
                        else { throw reader.error ?? StudioError.exportFailed }
                        finish()
                        return
                    }
                }
                guard writer.status == .writing else { throw writer.error ?? StudioError.exportFailed }
            } catch {
                finish(error)
            }
        }

        private func finish(_ error: Error? = nil) {
            guard let done = continuation else { return }
            continuation = nil
            if writer.status == .writing { input.markAsFinished() }
            if let error { done.resume(throwing: error) }
            else { done.resume() }
        }
    }

    private struct FrameRenderer {
        let raw: CGSize
        let transform: CGAffineTransform
        let bounds: CGRect
        let size: CGSize
        let cues: [CaptionCue]
        let style: CaptionStyle
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        var cueIndex = 0
        var artwork: [String: CGImage] = [:]

        mutating func render(_ source: CVPixelBuffer, pool: CVPixelBufferPool, ptsMs: Int) throws -> CVPixelBuffer {
            var value: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &value) == kCVReturnSuccess, let frame = value,
                  CVPixelBufferLockBaseAddress(frame, []) == kCVReturnSuccess else { throw StudioError.exportFailed }
            defer { CVPixelBufferUnlockBaseAddress(frame, []) }
            guard let base = CVPixelBufferGetBaseAddress(frame),
                  let context = CGContext(data: base, width: Int(size.width), height: Int(size.height),
                                          bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(frame),
                                          space: colorSpace, bitmapInfo: bitmapInfo) else { throw StudioError.exportFailed }
            try drawVideo(source, in: context)
            if let caption = try overlay(at: ptsMs) {
                let height = CGFloat(caption.height)
                // A bitmap CGContext measures y from the bottom. The editor measures the center from the top.
                let y = size.height * (1 - CGFloat(style.y) / 100) - height / 2
                context.draw(caption, in: CGRect(x: 0, y: y.rounded(), width: size.width, height: height))
            }
            return frame
        }

        private func drawVideo(_ source: CVPixelBuffer, in context: CGContext) throws {
            guard CVPixelBufferLockBaseAddress(source, .readOnly) == kCVReturnSuccess else { throw StudioError.exportFailed }
            defer { CVPixelBufferUnlockBaseAddress(source, .readOnly) }
            let width = CVPixelBufferGetWidth(source), height = CVPixelBufferGetHeight(source)
            let stride = CVPixelBufferGetBytesPerRow(source)
            guard let base = CVPixelBufferGetBaseAddress(source),
                  let provider = CGDataProvider(dataInfo: nil, data: base, size: stride * height, releaseData: { _, _, _ in }),
                  let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                                      bytesPerRow: stride, space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                                      provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
            else { throw StudioError.exportFailed }

            context.saveGState()
            if (transform.a != 0 && transform.b != 0) || (transform.c != 0 && transform.d != 0) {
                // Arbitrary rotations can leave corners of the reused buffer uncovered.
                context.setFillColor(gray: 0, alpha: 1)
                context.fill(CGRect(origin: .zero, size: size))
            }
            // Convert between Quartz and top-left video coordinates on both sides of the track transform.
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: size.width / bounds.width, y: -size.height / bounds.height)
            context.translateBy(x: -bounds.minX, y: -bounds.minY)
            context.concatenate(transform)
            context.translateBy(x: 0, y: raw.height)
            context.scaleBy(x: 1, y: -1)
            context.draw(image, in: CGRect(origin: .zero, size: raw))
            context.restoreGState()
        }

        private mutating func overlay(at ptsMs: Int) throws -> CGImage? {
            // The decoder emits presentation order. Retire bitmaps as soon as their cue ends.
            while cueIndex < cues.count && cues[cueIndex].endMs <= ptsMs {
                cueIndex += 1
                artwork.removeAll(keepingCapacity: true)
            }
            guard cueIndex < cues.count, cues[cueIndex].startMs <= ptsMs else { return nil }
            let cue = cues[cueIndex]
            let activeWord = cue.words.first { $0.startMs <= ptsMs && ptsMs < $0.endMs }
            let key = "\(cue.id)|\(activeWord?.id ?? "")"
            if let cached = artwork[key] { return cached }
            guard let image = CaptionArtwork.draw(cue, style: style, width: size.width, active: activeWord?.id).cgImage
            else { throw StudioError.exportFailed }
            artwork[key] = image
            return image
        }
    }
}
