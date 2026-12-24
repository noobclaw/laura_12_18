import XCTest
import UIKit
@testable import VoicePure

final class VoicePureTests: XCTestCase {
    func testRealNoiseReduction() {
        let rate = 44100.0, n = 256*320
        let params = Mix(strength:100,natural:4,wind:40,presence:0,hum:60)
        let engine = Engine(rate:rate,mix:params)
        var seed = 43
        func random() -> Double {
            seed = seed*16807%2147483647
            return Double(seed)/1073741823.5-1
        }
        var voice = [Double](), noisy = [Double](), cleaned = [Double]()
        var pink = [Double](repeating:0,count:8)
        for i in 0..<n {
            let t = 2*Double.pi*Double(i)/rate
            let x = 0.18*sin(440*t)+0.12*sin(1200*t)
            // Voss-style octave bands refreshed at successive powers of two.
            pink[min(7,(i+1).trailingZeroBitCount)] = random()
            let noise = 0.24*random()+0.025*pink.reduce(0,+)+0.18*sin(60*t)
            voice.append(x)
            noisy.append(x+noise)
        }
        var out = [Double](repeating:0,count:256)
        let padded = noisy + [Double](repeating:0,count:3*256)
        for start in stride(from:0,to:padded.count,by:256) {
            if engine.process(Array(padded[start..<start+256]),&out) { cleaned += out }
        }
        XCTAssertEqual(cleaned.count,n)
        guard cleaned.count == n else { return }
        let signal = voice.reduce(0.0) { $0+$1*$1 }
        func snr(_ pcm: [Double]) -> Double {
            var error = 0.0
            for i in 0..<n { let e = pcm[i]-voice[i]; error += e*e }
            return 10*log10(signal/error)
        }
        XCTAssertGreaterThanOrEqual(snr(cleaned)-snr(noisy),8.0)
        for freq in [440.0,1200.0] {
            var dot = 0.0
            for i in 0..<n { dot += cleaned[i]*sin(2*Double.pi*freq*Double(i)/rate) }
            XCTAssertGreaterThan(2*dot/Double(n),(freq == 440 ? 0.18 : 0.12)*0.8)
        }
    }

    func testWAV() throws {
        for bits in [16,24] {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString+".wav")
            defer { try? FileManager.default.removeItem(at:file) }
            let writer = try WaveWriter(file,bits:bits)
            var demo = Demo(kind:1)
            for i in 0..<1024 { try writer.write(demo.sample(i)) }
            try writer.finish()
            let data = try Data(contentsOf:file)
            XCTAssertEqual(data.count,44+1024*bits/8)
            XCTAssertEqual(data.prefix(4),Data("RIFF".utf8))
            XCTAssertEqual(data[8..<16],Data("WAVEfmt ".utf8))
            XCTAssertEqual(data[36..<40],Data("data".utf8))
            XCTAssertEqual(Int(data[34]),bits)
            XCTAssertEqual(data[20],1)
        }
    }

    func testPartialHopAndDemoRendering() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:dir) }
        let raw = dir.appendingPathComponent("sample.wav")
        for kind in 0..<3 {
            let writer = try WaveWriter(raw)
            var demo = Demo(kind:kind)
            var copy = Demo(kind:kind)
            for i in 0..<4097 {
                let sample = demo.sample(i)
                XCTAssertEqual(sample,copy.sample(i))
                try writer.write(sample)
            }
            try writer.finish()
            let result = try Media.render(Source(raw:raw,samples:4097),to:dir.appendingPathComponent("clean.wav"),mix:presets[kind])
            XCTAssertTrue(result.reduction.isFinite)
            XCTAssertNotEqual(result.before,result.after)
            let clean = try Data(contentsOf:result.clean)
            XCTAssertEqual(clean.count,44+4097*2)
            XCTAssertEqual(clean.prefix(4),Data("RIFF".utf8))
        }
    }

    func testResources() throws {
        XCTAssertNotNil(UIImage(named: "voicepure_brand"))
        XCTAssertEqual(Set(languages).count,10)
        for table in ["Localizable","InfoPlist"] {
            var baseline: Set<String>?
            for lang in languages {
                let root = try XCTUnwrap(Bundle.main.resourceURL)
                let url = root.appendingPathComponent(lang+".lproj").appendingPathComponent(table+".strings")
                let plist = try PropertyListSerialization.propertyList(from:Data(contentsOf:url),options:[],format:nil)
                let words = try XCTUnwrap(plist as? [String:String])
                XCTAssertFalse(words.isEmpty)
                XCTAssertTrue(words.values.allSatisfy { !$0.isEmpty })
                if let baseline { XCTAssertEqual(Set(words.keys),baseline,lang) }
                else { baseline = Set(words.keys) }
            }
        }
    }
}
