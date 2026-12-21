import AVFoundation
import Accelerate
import MediaPlayer

struct Prepared {
    let audio:URL?
    let video:URL?
    let length:Double
    let peaks:[Float]

    static func load(_ url:URL) async throws -> Prepared {
        let asset = AVURLAsset(url:url)
        guard try await asset.load(.isPlayable) else { throw PracticeError.invalid }
        let videoTracks = try await asset.loadTracks(withMediaType:.video)
        let video = !videoTracks.isEmpty
        var source = url
        if video {
            if try await asset.loadTracks(withMediaType:.audio).isEmpty {
                let seconds = try await asset.load(.duration).seconds
                guard seconds.isFinite, seconds > 0 else { throw PracticeError.invalid }
                return Prepared(audio:nil,video:url,length:seconds,peaks:Array(repeating:0,count:160))
            }
            // Let the same frame clock drive pitch, EQ and A/B playback for movie soundtracks.
            source = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".m4a")
            guard let session = AVAssetExportSession(asset:asset,presetName:AVAssetExportPresetAppleM4A)
                else { throw PracticeError.invalid }
            session.outputURL = source
            session.outputFileType = .m4a
            await session.export()
            guard session.status == .completed else { throw PracticeError.invalid }
        }
        let file = try AVAudioFile(forReading:source)
        let format = file.processingFormat
        guard file.length > 0, format.sampleRate > 0, (1...2).contains(format.channelCount),
              let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:8192)
              else { throw PracticeError.invalid }
        var peaks = [Float](repeating:0,count:160)
        let total = file.length
        while file.framePosition < total {
            try Task.checkCancellation()
            let start = file.framePosition
            try file.read(into:buffer,frameCount:AVAudioFrameCount(min(8192,total-start)))
            guard buffer.frameLength > 0, let samples = buffer.floatChannelData else { break }
            var offset = 0
            while offset < Int(buffer.frameLength) {
                let i = start+Int64(offset)
                let bin = min(159,Int(i*160/total))
                let end = (Int64(bin+1)*total+159)/160
                let size = min(Int(end-i),Int(buffer.frameLength)-offset)
                for channel in 0..<Int(format.channelCount) {
                    var peak:Float = 0
                    vDSP_maxmgv(samples[channel]+offset,1,&peak,vDSP_Length(size))
                    if peak.isFinite { peaks[bin] = max(peak,peaks[bin]) }
                }
                offset += size
            }
        }
        guard file.framePosition > 0 else { throw PracticeError.invalid }
        let top = max(0.0001,peaks.max() ?? 0)
        return Prepared(audio:source,video:video ? url : nil,length:Double(total)/format.sampleRate,
                        peaks:peaks.map { sqrt($0/top) })
    }
}

final class SignalPath {
    let engine = AVAudioEngine()
    let player = AVAudioPlayerNode()
    let pitch = AVAudioUnitTimePitch()
    let eq = AVAudioUnitEQ(numberOfBands:3)
    let file:AVAudioFile
    var hz:Double { file.processingFormat.sampleRate }
    init(_ url:URL) throws {
        file = try AVAudioFile(forReading:url)
        engine.attach(player); engine.attach(pitch); engine.attach(eq)
        let format = file.processingFormat
        engine.connect(player,to:pitch,format:format)
        engine.connect(pitch,to:eq,format:format)
        engine.connect(eq,to:engine.mainMixerNode,format:format)
        for (i,band) in eq.bands.enumerated() {
            band.filterType = .parametric
            band.frequency = min(Float(hz*0.43),[120,1200,6500][i])
            band.bandwidth = 1.8
            band.bypass = false
        }
    }
    func tune(_ tempo:Int,_ st:Int,_ cents:Int,_ gains:[Int]) {
        pitch.rate = Float(tempo)/100
        pitch.pitch = Float(st*100+cents)
        for (i,band) in eq.bands.enumerated() { band.gain = Float(gains[i]) }
    }
    static func render(_ input:URL,_ output:URL,_ region:Region,_ tempo:Int,
                       _ st:Int,_ cents:Int,_ gains:[Int]) throws {
        let path = try SignalPath(input)
        path.tune(tempo,st,cents,gains)
        let format = path.file.processingFormat
        let engine = path.engine
        try engine.enableManualRenderingMode(.offline,format:format,maximumFrameCount:4096)
        let settings:[String:Any] = [AVFormatIDKey:kAudioFormatLinearPCM, AVSampleRateKey:path.hz,
            AVNumberOfChannelsKey:format.channelCount, AVLinearPCMBitDepthKey:16,
            AVLinearPCMIsFloatKey:false, AVLinearPCMIsBigEndianKey:false]
        let out = try AVAudioFile(forWriting:output,settings:settings)
        let a = max(0,frame(region.a,path.hz))
        let b = min(path.file.length,frame(region.b,path.hz))
        let count = Int64((Double(b-a)*100/Double(tempo)).rounded())
        guard b>a, count>0, count*Int64(format.channelCount)*2 < 4294967200,
              let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:4096)
              else { throw PracticeError.invalid }
        try engine.start()
        defer { path.player.stop(); engine.stop() }
        path.player.scheduleSegment(path.file,startingFrame:a,frameCount:AVAudioFrameCount(b-a),at:nil,completionHandler:nil)
        path.player.play()
        var remaining = count
        var retries = 0
        while remaining > 0 {
            try Task.checkCancellation()
            let status = try engine.renderOffline(AVAudioFrameCount(min(4096,remaining)),to:buffer)
            if status == .success && buffer.frameLength > 0 {
                try out.write(from:buffer)
                remaining -= Int64(buffer.frameLength)
                retries = 0
            } else if status == .cannotDoInCurrentContext && retries < 128 {
                retries += 1
            } else { throw PracticeError.invalid }
        }
    }
}

// Queue several contiguous segments before starting. Replenish as each one
// is consumed. Generation tokens discard callbacks from previous seeks.
@MainActor final class Transport {
    private var path:SignalPath?
    private(set) var movie:AVPlayer?
    private var boundary:Any?
    private var observer:Any?
    private var generation = 0
    private var first:Int64 = 0, lo:Int64 = 0, hi:Int64 = 0, wraps:Int64 = 0
    private var looping = false
    private var rate:Float = 1
    private var seeking = false
    private var running = false
    var onTick:((Double,Int,Bool)->Void)?
    func open(_ prepared:Prepared) throws {
        let next = try prepared.audio.map { try SignalPath($0) }
        stop()
        if let boundary { movie?.removeTimeObserver(boundary) }
        if let observer { movie?.removeTimeObserver(observer) }
        boundary = nil; observer = nil
        path?.engine.stop()
        path = next
        movie = prepared.video.map { AVPlayer(url:$0) }
        movie?.currentItem?.audioTimePitchAlgorithm = .timeDomain
        movie?.isMuted = next != nil
        observer = movie?.addPeriodicTimeObserver(forInterval:CMTime(seconds:0.04,preferredTimescale:600),
            queue:.main) { [weak self] _ in Task { @MainActor in self?.videoTick() } }
    }
    func tune(_ tempo:Int,_ st:Int,_ cents:Int,_ gains:[Int]) {
        rate = Float(tempo)/100
        path?.tune(tempo,st,cents,gains)
        if let movie, movie.rate != 0 { movie.rate = rate }
    }
    func stop() {
        generation += 1
        running = false
        path?.player.stop()
        path?.engine.pause()
        movie?.pause()
        seeking = false
    }
    func preview(_ seconds:Double) {
        movie?.seek(to:CMTime(seconds:seconds,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
    }
    func start(_ position:Double,_ range:Region,_ loop:Bool,_ length:Double) throws {
        stop()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        try session.setActive(true)
        let hz = path?.hz ?? 600
        looping = loop
        wraps = 0
        lo = loop ? frame(range.a,hz) : 0
        hi = max(lo+1,frame(loop ? range.b : length,hz))
        first = min(hi-1,max(lo,frame(position,hz)))
        running = true
        if let path {
            try path.engine.start()
            queue(first,generation)
            if loop { for _ in 0..<4 { queue(lo,generation) } }
            path.player.play()
        }
        if let movie {
            if let boundary { movie.removeTimeObserver(boundary) }
            let end = CMTime(seconds:Double(hi)/hz,preferredTimescale:600)
            boundary = movie.addBoundaryTimeObserver(forTimes:[NSValue(time:end)],queue:.main) { [weak self] in
                Task { @MainActor in self?.videoTick() }
            }
            sync(Double(first)/hz)
        }
    }
    private func queue(_ start:Int64,_ token:Int) {
        guard let path, generation == token, hi > start else { return }
        let count = AVAudioFrameCount(min(Int64(UInt32.max),hi-start))
        let finalChunk = start+Int64(count) == hi
        path.player.scheduleSegment(path.file,startingFrame:start,frameCount:count,at:nil,
            completionCallbackType:.dataConsumed) { [weak self] _ in
            Task { @MainActor in
                guard let self, finalChunk, self.generation == token, self.looping else { return }
                self.queue(self.lo,token)
            }
        }
        if start+Int64(count)<hi { queue(start+Int64(count),token) }
    }
    private func sync(_ seconds:Double) {
        guard let movie, !seeking else { return }
        seeking = true
        let token = generation
        movie.seek(to:CMTime(seconds:seconds,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero) {
            [weak self] ok in
            Task { @MainActor in
                guard let self,self.generation == token else { return }
                self.seeking = false
                if ok { self.movie?.playImmediately(atRate:self.rate) }
            }
        }
    }
    private func videoTick() {
        guard running, path == nil, let movie, !seeking, onTick != nil else { return }
        let seconds = movie.currentTime().seconds
        guard seconds.isFinite else { return }
        if frame(seconds,600) >= hi-1 {
            if looping { sync(Double(lo)/600); onTick?(Double(lo)/600,1,false) }
            else { onTick?(0,0,true) }
        } else { onTick?(seconds,0,false) }
    }
    func poll() {
        guard running, let path, let time = path.player.lastRenderTime,
              let played = path.player.playerTime(forNodeTime:time) else { return }
        let absolute = first+max(0,played.sampleTime)
        if !looping && absolute >= hi { onTick?(0,0,true); return }
        let cycles = (absolute-lo)/(hi-lo)
        let pos = Double(lo+(absolute-lo)%(hi-lo))/path.hz
        let delta = cycles-wraps
        wraps = cycles
        if let movie, delta>0 || abs(movie.currentTime().seconds-pos)>0.12 { sync(pos) }
        onTick?(pos,Int(max(0,delta)),false)
    }
}
