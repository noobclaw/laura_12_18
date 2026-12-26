import XCTest
import AVFoundation
import UIKit
import Speech
@testable import CueWeave

final class CueWeaveTests: XCTestCase {
    struct Corpus: Decodable {
        let cues: [CaptionCue]
        let srt: String
        let vtt: String
    }
    private func fixture() throws -> Corpus {
        let url = try XCTUnwrap(Bundle.main.url(forResource:"sample_captions_fixture",withExtension:"json"))
        return try JSONDecoder().decode(Corpus.self,from:Data(contentsOf:url))
    }

    @MainActor
    func testTC01ColdLaunchDemo() throws {
        let studio = Studio()
        XCTAssertTrue(studio.path.isEmpty)
        let demo = try XCTUnwrap(studio.projects.first(where:\.demo))
        XCTAssertTrue(FileManager.default.fileExists(atPath:demo.url.path))
        XCTAssertEqual(demo.timeline.cues,try fixture().cues)
        studio.path.append(.editor(demo.id))
        XCTAssertEqual(studio.path,[.editor(demo.id)])
    }

    func testTC02ZeroDrift() throws {
        let project = try CaptionProject.demoProject()
        for replacement in ["Without!", "with no further"] {
            var timeline = project.timeline
            let before = timeline.words
            let old = timeline.cues[2].words[2]
            try timeline.editWordText(cueId:"c2",wordId:old.id,newText:replacement)
            let outside = timeline.words.filter { $0.endMs <= old.startMs || $0.startMs >= old.endMs }
            XCTAssertEqual(outside,before.filter { $0.id != old.id })
            let inside = timeline.words.filter { $0.startMs >= old.startMs && $0.endMs <= old.endMs }
            XCTAssertEqual(inside.first?.startMs,old.startMs)
            XCTAssertEqual(inside.last?.endMs,old.endMs)
            XCTAssertEqual(inside.map(\.text).joined(separator:" "),replacement)
            XCTAssertTrue(inside.allSatisfy { $0.startMs < $0.endMs && $0.isEmphasized })
        }
        XCTAssertThrowsError(try WordLockedTimelineEngine.distribute("a b",from:5,to:6))
    }

    func testTC03SplitMergeWrapShift() throws {
        var timeline = try CaptionProject.demoProject().timeline
        let before = timeline
        timeline.splitCue(cueId:"c2",atWordIndex:2)
        XCTAssertEqual(timeline.cues.count,before.cues.count+1)
        XCTAssertTrue(zip(timeline.cues,timeline.cues.dropFirst()).allSatisfy { $0.endMs <= $1.startMs })
        timeline.mergeCues(firstCueId:"c2",secondCueId:timeline.cues[3].id)
        XCTAssertEqual(timeline,before)
        timeline.autoRewrap(maxCharsPerLine:18,maxLines:1)
        XCTAssertEqual(timeline.words.map(\.id),before.words.map(\.id))
        XCTAssertEqual(timeline.words.map(\.startMs),before.words.map(\.startMs))
        XCTAssertEqual(timeline.words.map(\.endMs),before.words.map(\.endMs))
        let id = timeline.cues[1].id
        timeline.shiftCue(cueId:id,deltaMs:100000)
        XCTAssertEqual(timeline.cues[1].endMs,timeline.cues[2].startMs)
        timeline.shiftCue(cueId:id,deltaMs:-100000)
        XCTAssertEqual(timeline.cues[1].startMs,timeline.cues[0].endMs)
        XCTAssertTrue(zip(timeline.words,timeline.words.dropFirst()).allSatisfy { $0.endMs <= $1.startMs })
    }

    func testTC04RoundTrip() throws {
        let data = try fixture()
        for vtt in [true,false] {
            let source = vtt ? data.vtt : data.srt
            let parsed = try SrtVttCodec.parse(source.replacingOccurrences(of:"\n",with:"\r\n"))
            XCTAssertEqual(parsed[0].startMs,1250)
            XCTAssertEqual(parsed[0].endMs,3800)
            XCTAssertEqual(parsed[0].text,"Café 東京\n你好 세계")
            XCTAssertEqual(SrtVttCodec.serialize(parsed,vtt:vtt),source)
        }
        XCTAssertThrowsError(try SrtVttCodec.parse("1\n00:00:01.250 --> 00:00:02.000\na"))
        XCTAssertThrowsError(try SrtVttCodec.parse(data.srt+"\n"+data.srt))
    }

    private func movie(_ url: URL) async throws {
        let width = 270, height = 480
        let writer = try AVAssetWriter(outputURL:url,fileType:.mp4)
        let input = AVAssetWriterInput(mediaType:.video,outputSettings:[
            AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height,
            AVVideoCompressionPropertiesKey:[AVVideoExpectedSourceFrameRateKey:60,AVVideoAllowFrameReorderingKey:false] as [String:Any]
        ])
        input.mediaTimeScale = 600
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA
        ])
        guard writer.canAdd(input) else { throw StudioError.invalid }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? StudioError.invalid }
        writer.startSession(atSourceTime:.zero)
        let pool = try XCTUnwrap(adaptor.pixelBufferPool)
        func blueFrame(_ frame: Int) throws -> CVPixelBuffer {
            var value: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&value) == kCVReturnSuccess, let buffer = value
            else { throw StudioError.invalid }
            guard CVPixelBufferLockBaseAddress(buffer,[]) == kCVReturnSuccess else { throw StudioError.invalid }
            defer { CVPixelBufferUnlockBaseAddress(buffer,[]) }
            let base = try XCTUnwrap(CVPixelBufferGetBaseAddress(buffer))
            base.initializeMemory(as:UInt32.self,repeating:0xff1522cc + UInt32(frame)*256,
                                  count:CVPixelBufferGetBytesPerRow(buffer)*height/4)
            return buffer
        }

        let queue = DispatchQueue(label:"CueWeaveTests.movie")
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            var frame = 0
            var finished = false
            input.requestMediaDataWhenReady(on:queue) {
                guard !finished else { return }
                do {
                    while frame < 60 {
                        guard writer.status == .writing else { throw writer.error ?? StudioError.exportFailed }
                        guard input.isReadyForMoreMediaData else { return }
                        let buffer = try blueFrame(frame)
                        guard adaptor.append(buffer,withPresentationTime:CMTime(value:Int64(frame),timescale:60))
                        else { throw writer.error ?? StudioError.exportFailed }
                        frame += 1
                    }
                    finished = true
                    writer.endSession(atSourceTime:CMTime(value:1,timescale:1))
                    input.markAsFinished()
                    done.resume()
                } catch {
                    finished = true
                    if writer.status == .writing { writer.cancelWriting() }
                    done.resume(throwing:error)
                }
            }
        }
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? StudioError.exportFailed }
    }

    func testTC05Real60FPSBurnInAndAudioGate() async throws {
        let input = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".mp4")
        defer { try? FileManager.default.removeItem(at:input) }
        try await movie(input)
        let cue = CaptionCue(words:try WordLockedTimelineEngine.distribute("Keep going",from:0,to:1000))
        let url = try await NativeFPSVideoBurnInExporter.export(source:input,cues:[cue],style:CaptionStyle())
        defer { try? FileManager.default.removeItem(at:url) }
        let result = try await ExportIntegrityVerifier.verify(url,sourceHadAudio:false)
        XCTAssertGreaterThanOrEqual(result.videoTracks,1)
        XCTAssertEqual(result.naturalSize,CGSize(width:270,height:480))
        XCTAssertEqual(result.duration,1,accuracy:0.05)
        XCTAssertGreaterThanOrEqual(result.nominalFrameRate,55)
        let generator = AVAssetImageGenerator(asset:AVURLAsset(url:url))
        let image = try await generator.image(at:CMTime(value:1,timescale:4)).image
        let bitmap = try XCTUnwrap(CGContext(data:nil,width:180,height:320,bitsPerComponent:8,bytesPerRow:720,
                                             space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.draw(image,in:CGRect(x:0,y:0,width:180,height:320))
        let pixels = try XCTUnwrap(bitmap.data).assumingMemoryBound(to:UInt8.self)
        // The default caption is centered at 72% from the top, around row 230.
        let hasHighlight = stride(from:215*720,to:245*720,by:4).contains { n in
            pixels[n] > 180 && pixels[n+1] > 100 && pixels[n+2] < 110
        }
        XCTAssertTrue(hasHighlight,"Expected a visible gold caption on the blue source")
        do {
            _ = try await ExportIntegrityVerifier.verify(url,sourceHadAudio:true)
            XCTFail("Missing audio should fail verification")
        } catch StudioError.exportFailed {}
    }

    func testTC05RotatedStereoExportAt30FPS() async throws {
        guard let source = Bundle(for: CueWeaveTests.self).url(forResource: "rotated-stereo", withExtension: "mp4")
        else { throw XCTSkip("Run the rotated stereo fixture step in cueweave-ci.yml before XcodeGen") }
        let url = try await NativeFPSVideoBurnInExporter.export(source: source, cues: [], style: CaptionStyle(), fpsLimit: 30)
        defer { try? FileManager.default.removeItem(at: url) }
        let probe = try await ExportIntegrityVerifier.verify(url, sourceHadAudio: true, expectedFPS: 30)
        XCTAssertEqual(probe.naturalSize, CGSize(width: 180, height: 320))
        XCTAssertEqual(probe.duration, 3, accuracy: 0.05)

        let asset = AVURLAsset(url: url)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        let sound = try XCTUnwrap(audio.first)
        let (formats, range) = try await sound.load(.formatDescriptions, .timeRange)
        let format = try XCTUnwrap(formats.first)
        let stream = try XCTUnwrap(CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee)
        XCTAssertEqual(stream.mFormatID, kAudioFormatMPEG4AAC)
        XCTAssertEqual(stream.mSampleRate, 48_000)
        XCTAssertEqual(stream.mChannelsPerFrame, 2)
        XCTAssertEqual(range.duration.seconds, 3, accuracy: 0.05)

        let video = try await asset.loadTracks(withMediaType: .video)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: try XCTUnwrap(video.first), outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var count = 0
        while let sample = output.copyNextSampleBuffer() {
            let pts = CMSampleBufferGetPresentationTimeStamp(sample)
            XCTAssertEqual(CMTimeCompare(pts, CMTime(value: Int64(count), timescale: 30)), 0)
            if count == 0 {
                // The source's left red stripe must rotate to the top, with blue below it.
                let frame = try XCTUnwrap(CMSampleBufferGetImageBuffer(sample))
                CVPixelBufferLockBaseAddress(frame, .readOnly)
                defer { CVPixelBufferUnlockBaseAddress(frame, .readOnly) }
                let bytes = try XCTUnwrap(CVPixelBufferGetBaseAddress(frame)).assumingMemoryBound(to: UInt8.self)
                let row = CVPixelBufferGetBytesPerRow(frame)
                XCTAssertGreaterThan(bytes[40 * row + 90 * 4 + 2], 180)
                XCTAssertGreaterThan(bytes[200 * row + 90 * 4], 180)
            }
            count += 1
        }
        XCTAssertEqual(reader.status, .completed)
        XCTAssertEqual(count, 90)
    }

    func testTC06Access() throws {
        var p = try CaptionProject.demoProject()
        p.durationMs = 60000
        XCTAssertTrue(p.allowsVideo(pro:false,used:false))
        XCTAssertFalse(p.allowsVideo(pro:false,used:true))
        p.durationMs += 1
        XCTAssertFalse(p.allowsVideo(pro:false,used:false))
        XCTAssertTrue(p.allowsVideo(pro:true,used:true))
        XCTAssertTrue(ReviewPromptManager.eligible(last:0,now:1))
        XCTAssertFalse(ReviewPromptManager.eligible(last:1,now:29*86400))
        XCTAssertTrue(ReviewPromptManager.eligible(last:1,now:31*86400))
    }
    func testTC07OfflineGuards() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("local.m4a")
        XCTAssertTrue(DualTranscriptionEngine.request(file).requiresOnDeviceRecognition)
        XCTAssertEqual(WhisperVariant.allCases.map(\.modelId),["openai_whisper-tiny","openai_whisper-base"])
        for variant in WhisperVariant.allCases where variant.cached == nil {
            XCTAssertFalse(FileManager.default.fileExists(atPath:variant.marker.path))
        }
        let demo = try CaptionProject.demoProject()
        do {
            _ = try await DualTranscriptionEngine.transcribe(demo.url,variant:nil,locale:Locale(identifier:"en"))
            XCTFail("Silent media should offer subtitle import")
        } catch StudioError.unavailable {}
    }
    @MainActor
    func testTC08Card() throws {
        let bytes = try ShareCardRenderer.png(CaptionProject.demoProject(),at:12480)
        XCTAssertEqual(Array(bytes.prefix(4)),[137,80,78,71])
        let image = try XCTUnwrap(UIImage(data:bytes)?.cgImage)
        XCTAssertEqual(image.width,1080)
        XCTAssertEqual(image.height,1350)
    }
    @MainActor
    func testTC09Languages() throws {
        let studio = Studio()
        let initial = studio.language
        defer { studio.language = initial }
        XCTAssertEqual(locales.count,10)
        var keys: Set<String>?
        for code in locales {
            let folder = Bundle.main.bundleURL.appendingPathComponent(code+".lproj")
            let data = try Data(contentsOf:folder.appendingPathComponent("Localizable.strings"))
            let table = try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:String])
            if let keys { XCTAssertEqual(Set(table.keys),keys) }
            keys = Set(table.keys)
            XCTAssertGreaterThan(table.count,70)
            studio.language = code
            XCTAssertEqual(studio.t("projects"),table["projects"])
            XCTAssertTrue(FileManager.default.fileExists(atPath:folder.appendingPathComponent("InfoPlist.strings").path))
        }
    }
}
