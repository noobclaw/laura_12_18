import XCTest
import AVFoundation
@testable import LoopDeck

final class PracticeTests:XCTestCase {
    func temporary() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
    }
    func test_TC_LD_01() async throws {
        XCTAssertEqual(demos.count,3)
        for i in demos.indices {
            let url = temporary()
            defer { try? FileManager.default.removeItem(at:url) }
            let bytes = Demo.wav(i)
            XCTAssertEqual(bytes.count,44+[16,12,14][i]*22050*2)
            XCTAssertEqual(String(decoding:bytes.prefix(4),as:UTF8.self),"RIFF")
            try bytes.write(to:url)
            let p = try await Prepared.load(url)
            XCTAssertEqual(p.length,Double(lengths[i]),accuracy:0.001)
            XCTAssertEqual(p.peaks.count,160)
            XCTAssertTrue(p.peaks.allSatisfy { (0...1).contains($0) })
            XCTAssertGreaterThan(p.peaks.max() ?? 0,0)
        }
    }
    func test_TC_LD_02() {
        var region = Region(a:1,b:3)
        region.move(true,4,4); region.move(false,0,4)
        XCTAssertLessThan(region.a,region.b)
        XCTAssertEqual(frame(region.b,48000)-frame(region.a,48000),4800)
        XCTAssertEqual(ratio(12,0),2,accuracy:1e-8)
        XCTAssertEqual(ratio(-12,0),0.5,accuracy:1e-8)
        XCTAssertEqual(ratio(0,50),1.02930224,accuracy:1e-6)
    }
    func test_TC_LD_03() {
        var tracks = ["a","b","c"]
        XCTAssertFalse(allowed(tracks.count,false))
        tracks.removeLast()
        XCTAssertTrue(allowed(tracks.count,false))
        XCTAssertTrue(allowed(100,true))
        XCTAssertEqual(frame(3600,48000),172800000)
    }
    func test_TC_LD_04() {
        var stage = Stage()
        stage.scale(8); stage.mirror.toggle()
        XCTAssertEqual(stage.scaleX,-3)
        stage.scale(0.5); XCTAssertEqual(stage.zoom,1)
        var region = Region(a:0,b:2)
        region.move(true,0.1,2); region.move(false,1.9,2)
        XCTAssertEqual(region.a,0.1,accuracy:1e-9)
        XCTAssertEqual(region.b,1.9,accuracy:1e-9)
        XCTAssertEqual([24,75+1,205].map(speed),[25,76,200])
        let ramp = Ramp(start:65)
        XCTAssertEqual([0,1,2,13,14,30].map(ramp.rate),[65,65,70,95,100,100])
    }
    func test_TC_LD_05() throws {
        let m = SectionMark(title:"Intro",startSec:0.1,endSec:1.1,tempoPct:75,pitchSemitones:-2,eqPreset:"-2,4,1",cents:25)
        let data = try Pack(trackName:"Midnight Riff",sections:[m]).bytes()
        XCTAssertEqual(try Pack.merge(data,16,[]),[m])
        XCTAssertEqual(try Pack.merge(data,16,[m]),[m])
        XCTAssertThrowsError(try Pack.merge(data,0.9,[]))
        let input = temporary(), output = temporary()
        defer {
            try? FileManager.default.removeItem(at:input)
            try? FileManager.default.removeItem(at:output)
        }
        try Demo.wav(0).write(to:input)
        try SignalPath.render(input,output,Region(a:0.1,b:1.1),75,-2,25,m.gains)
        let result = try Data(contentsOf:output)
        XCTAssertGreaterThan(result.count,44)
        XCTAssertEqual(String(decoding:result.prefix(4),as:UTF8.self),"RIFF")
        XCTAssertEqual(try AVAudioFile(forReading:output).length,29400)
        XCTAssertTrue(result.dropFirst(512).contains { $0 != 0 })
    }
    func testLocalesAndLivePrices() throws {
        let pattern = #"[\p{Sc}]\s*\d+[.,]\d{2}|\d+[.,]\d{2}\s*[\p{Sc}]"#
        XCTAssertEqual(Set(languages).count,10)
        var keys = Set<String>()
        for language in languages {
            let url = Bundle.main.bundleURL.appendingPathComponent(language+".lproj/Localizable.strings")
            let list = try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil)
            let strings = try XCTUnwrap(list as? [String:String])
            if keys.isEmpty { keys = Set(strings.keys) }
            XCTAssertFalse(keys.isEmpty)
            XCTAssertEqual(keys,Set(strings.keys))
            for word in strings.values {
                XCTAssertFalse(word.isEmpty)
                XCTAssertNil(word.range(of:pattern,options:.regularExpression))
            }
        }
        let src = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent()
        let ui = try String(contentsOf:src.appendingPathComponent("LoopDeck/Panels.swift"),encoding:.utf8)
        XCTAssertTrue(ui.contains("displayPrice"))
        XCTAssertNil(ui.range(of:pattern,options:.regularExpression))
    }
}
