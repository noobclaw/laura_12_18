import AVFoundation

enum MediaError: Error { case invalid }

final class WaveWriter {
    private let file: FileHandle
    private let bits: Int
    private var bytes = Data()
    private var length = 0
    init(_ url: URL, bits: Int = 16) throws {
        self.bits = bits
        try Data(count:44).write(to:url)
        file = try FileHandle(forWritingTo:url)
        try file.seekToEnd()
    }
    func write(_ sample: Double) throws {
        let scale = Double((1 << (bits-1))-1)
        let x = sample.isFinite ? Int((max(-1,min(1,sample))*scale).rounded()) : 0
        bytes.append(UInt8(truncatingIfNeeded:x))
        bytes.append(UInt8(truncatingIfNeeded:x >> 8))
        if bits == 24 { bytes.append(UInt8(truncatingIfNeeded:x >> 16)) }
        if bytes.count >= 65536 { try flush() }
    }
    private func flush() throws {
        length += bytes.count
        guard length <= Int(UInt32.max)-37 else { throw MediaError.invalid }
        try file.write(contentsOf:bytes)
        bytes.removeAll(keepingCapacity:true)
    }
    func finish() throws {
        try flush()
        guard length > 0 else { throw MediaError.invalid }
        if length%2 == 1 { try file.write(contentsOf:Data([0])) }
        var header = Data()
        func text(_ s: String) { header.append(contentsOf:s.utf8) }
        func number(_ x: Int, _ count: Int = 4) {
            for i in 0..<count { header.append(UInt8(truncatingIfNeeded:x >> (i*8))) }
        }
        text("RIFF"); number(36+length+length%2); text("WAVEfmt ")
        number(16); number(1,2); number(1,2); number(44100)
        number(44100*bits/8); number(bits/8,2); number(bits,2)
        text("data"); number(length)
        try file.seek(toOffset:0)
        try file.write(contentsOf:header)
        try file.close()
    }
}

struct Source {
    let raw: URL
    let samples: Int
    var original: URL?
    var video = false
    var offset = CMTime.zero
    var demo: Int?
    var seconds: Double { Double(samples)/44100 }
}

struct Render {
    let source: Source
    let clean: URL
    let before, after: [Double]
    let reduction: Double
    let mix: Mix
}

enum Media {
    static func generate(_ dir: URL, kind: Int) throws -> Source {
        let raw = dir.appendingPathComponent("Original.wav")
        let writer = try WaveWriter(raw)
        var demo = Demo(kind:kind)
        for i in 0..<44100*12 {
            if i%4096 == 0 { try Task.checkCancellation() }
            try writer.write(demo.sample(i))
        }
        try writer.finish()
        return Source(raw:raw,samples:44100*12,demo:kind)
    }

    static func decode(_ url: URL, dir: URL) async throws -> Source {
        let local = dir.appendingPathComponent("input").appendingPathExtension(url.pathExtension)
        try copyScoped(url,to:local)
        let asset = AVURLAsset(url:local)
        guard let track = try await asset.loadTracks(withMediaType:.audio).first else { throw MediaError.invalid }
        let videoTracks = try await asset.loadTracks(withMediaType:.video)
        let reader = try AVAssetReader(asset:asset)
        let settings: [String:Any] = [
            AVFormatIDKey:kAudioFormatLinearPCM, AVSampleRateKey:44100, AVNumberOfChannelsKey:1,
            AVLinearPCMBitDepthKey:16, AVLinearPCMIsFloatKey:false,
            AVLinearPCMIsBigEndianKey:false, AVLinearPCMIsNonInterleaved:false
        ]
        let output = AVAssetReaderAudioMixOutput(audioTracks:[track],audioSettings:settings)
        guard reader.canAdd(output) else { throw MediaError.invalid }
        reader.add(output)
        guard reader.startReading() else { throw MediaError.invalid }
        let raw = dir.appendingPathComponent("Original.wav")
        let writer = try WaveWriter(raw)
        var samples = 0
        var offset = CMTime.zero
        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            if samples == 0 {
                let pts = CMSampleBufferGetPresentationTimeStamp(sample)
                if pts.isNumeric && pts > .zero { offset = pts }
            }
            guard let block = CMSampleBufferGetDataBuffer(sample) else { throw MediaError.invalid }
            let length = CMBlockBufferGetDataLength(block)
            guard length > 0, length%2 == 0, length <= 16*1024*1024 else { throw MediaError.invalid }
            var pcm = [Int16](repeating:0,count:length/2)
            let status = pcm.withUnsafeMutableBytes { buf in
                CMBlockBufferCopyDataBytes(block,atOffset:0,dataLength:length,destination:buf.baseAddress!)
            }
            guard status == noErr else { throw MediaError.invalid }
            for x in pcm { try writer.write(Double(x)/32768) }
            samples += pcm.count
        }
        guard reader.status == .completed else { throw MediaError.invalid }
        try writer.finish()
        return Source(raw:raw,samples:samples,original:local,video:!videoTracks.isEmpty,offset:offset)
    }

    private static func copyScoped(_ url: URL, to destination: URL) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var coordinationError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt:url,options:[],error:&coordinationError) { readable in
            do { try FileManager.default.copyItem(at:readable,to:destination) }
            catch { copyError = error }
        }
        if let error = coordinationError ?? (copyError as NSError?) { throw error }
    }

    static func render(_ source: Source, to url: URL, mix: Mix, bits: Int = 16) throws -> Render {
        let engine = Engine(rate:44100,mix:mix)
        let writer = try WaveWriter(url,bits:bits)
        let file = try FileHandle(forReadingFrom:source.raw)
        defer { try? file.close() }
        try file.seek(toOffset:44)
        let length = source.samples, hop = Engine.hop
        guard length > 0 else { throw MediaError.invalid }
        var before = [Double](repeating:0,count:144), after = before
        var count = [Int](repeating:0,count:144)
        var input = [Double](repeating:0,count:hop), output = input
        var read = 0, written = 0
        var block = Data(), cursor = 0
        while written < length {
            try Task.checkCancellation()
            for i in input.indices {
                guard read < length else { input[i] = 0; continue }
                if cursor == block.count {
                    block = try file.read(upToCount:65536) ?? Data()
                    cursor = 0
                }
                guard cursor+1 < block.count else { throw MediaError.invalid }
                let value = UInt16(block[cursor]) | (UInt16(block[cursor+1]) << 8)
                let x = Double(Int16(bitPattern:value))/32768
                let k = read*144/length
                before[k] += x*x
                count[k] += 1
                input[i] = x
                cursor += 2
                read += 1
            }
            if engine.process(input,&output) {
                for y in output {
                    if written == length { break }
                    after[written*144/length] += y*y
                    try writer.write(y)
                    written += 1
                }
            }
        }
        try writer.finish()
        let active = before.indices.filter { before[$0] > 1e-10 }
        let quiet = active.sorted { before[$0]/Double(count[$0]) < before[$1]/Double(count[$1]) }
            .prefix(max(1,active.count/5))
        func power(_ a: [Double]) -> Double { quiet.reduce(1e-12) { $0+a[$1] } }
        func rms(_ a: [Double]) -> [Double] { a.indices.map { sqrt(a[$0]/Double(max(1,count[$0]))) } }
        let db = 10*log10(power(after)/power(before))
        return Render(source:source,clean:url,before:rms(before),after:rms(after),reduction:db,mix:mix)
    }

    private static func export(_ asset: AVAsset, preset: String, type: AVFileType,
                               to url: URL, metadata: [AVMetadataItem]) async throws {
        guard let session = AVAssetExportSession(asset:asset,presetName:preset),
              session.supportedFileTypes.contains(type) else { throw MediaError.invalid }
        session.outputURL = url
        session.outputFileType = type
        session.metadata = metadata
        await session.export()
        guard session.status == .completed else { throw session.error ?? MediaError.invalid }
    }

    static func save(_ render: Render, format: Int, strip: Bool, dir: URL, name: String) async throws -> URL {
        let out = dir.appendingPathComponent(name)
        if format == 1 {
            let wav = out.appendingPathExtension("wav")
            try FileManager.default.copyItem(at:render.clean,to:wav)
            return wav
        }
        if format == 2 {
            return try self.render(render.source,to:out.appendingPathExtension("wav"),mix:render.mix,bits:24).clean
        }
        let original = render.source.original.map { AVURLAsset(url:$0) }
        var metadata: [AVMetadataItem] = []
        if !strip, let original { metadata = try await original.load(.metadata) }
        let audio = out.appendingPathExtension("m4a")
        try await export(AVURLAsset(url:render.clean),preset:AVAssetExportPresetAppleM4A,
                         type:.m4a,to:audio,metadata:metadata)
        if format == 0 { return audio }
        guard let original else { throw MediaError.invalid }
        let composition = AVMutableComposition()
        let aac = AVURLAsset(url:audio)
        guard let v = try await original.loadTracks(withMediaType:.video).first,
              let a = try await aac.loadTracks(withMediaType:.audio).first,
              let video = composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid),
              let sound = composition.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid)
        else { throw MediaError.invalid }
        let vr = try await v.load(.timeRange)
        try video.insertTimeRange(vr,of:v,at:CMTimeMaximum(.zero,vr.start))
        video.preferredTransform = try await v.load(.preferredTransform)
        let ar = try await a.load(.timeRange)
        try sound.insertTimeRange(ar,of:a,at:render.source.offset)
        let mov = out.appendingPathExtension("mov")
        try await export(composition,preset:AVAssetExportPresetPassthrough,type:.mov,to:mov,metadata:metadata)
        return mov
    }
}
