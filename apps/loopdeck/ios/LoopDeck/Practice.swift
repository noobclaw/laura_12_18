import Foundation

struct Song: Identifiable, Codable, Equatable {
    let id: String
    let title: String
    var demo = false
}
let demos = ["Midnight Riff","Pocket Groove","Melodic Etude"].enumerated().map {
    Song(id:"demo\($0.offset).wav", title:$0.element, demo:true)
}
let lengths = [16,12,14]
func allowed(_ count:Int, _ pro:Bool) -> Bool { pro || count < 3 }
func ratio(_ st:Int, _ cents:Int) -> Double { pow(2,(Double(st)+Double(cents)/100)/12) }
func frame(_ seconds:Double, _ hz:Double) -> Int64 { Int64((seconds*hz).rounded()) }
func speed(_ percent:Int) -> Int { min(200,max(25,percent)) }
struct Stage {
    var zoom:CGFloat = 1
    var mirror = false
    var scaleX:CGFloat { mirror ? -zoom : zoom }
    mutating func scale(_ z:CGFloat) { zoom = min(3,max(1,z)) }
}
struct Region {
    var a,b:Double
    mutating func move(_ first:Bool,_ time:Double,_ length:Double) {
        let gap = min(0.1,length)
        if first { a = max(0,min(b-gap,time)) }
        else { b = min(length,max(a+gap,time)) }
    }
}
struct Ramp {
    var start = 75, target = 100, step = 5, every = 2
    func rate(_ wraps:Int) -> Int { min(target,start+(wraps/every)*step) }
}
enum PracticeError: Error { case invalid }
struct SectionMark: Codable, Hashable {
    var title:String
    var startSec,endSec:Double
    var tempoPct,pitchSemitones:Int
    var eqPreset:String
    var cents:Int?
    var gains:[Int] { eqPreset.components(separatedBy:",").map { Int($0) ?? 999 } }
    func validate(_ duration:Double) throws {
        guard !title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty, title.utf16.count <= 160,
              startSec >= 0, endSec <= duration+0.001, endSec-startSec >= min(0.09999,duration),
              (25...200).contains(tempoPct), (-12...12).contains(pitchSemitones),
              (-50...50).contains(cents ?? 0), eqPreset.count <= 16, gains.count == 3,
              gains.allSatisfy({ (-12...12).contains($0) }) else { throw PracticeError.invalid }
    }
}
struct Pack: Codable {
    let trackName:String
    let sections:[SectionMark]
    func bytes() throws -> Data { try JSONEncoder().encode(self) }
    static func merge(_ data:Data,_ duration:Double,_ old:[SectionMark]) throws -> [SectionMark] {
        guard data.count <= 4194304 else { throw PracticeError.invalid }
        let pack = try JSONDecoder().decode(Pack.self,from:data)
        guard !pack.trackName.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
            !pack.sections.isEmpty else { throw PracticeError.invalid }
        var seen = Set(old)
        var result = old
        for mark in pack.sections {
            try mark.validate(duration)
            if seen.insert(mark).inserted { result.append(mark) }
        }
        return result
    }
}

enum Demo {
    static let hz = 22050
    static func wav(_ index:Int) -> Data {
        let notes = [[45,52,57,60,64,60,57,52,41,48,53,57,60,57,53,48],
                     [36],[69,72,74,76,79,76,74,72,71,74,72,69,67,69]][index]
        let count = hz*lengths[index]
        var data = Data(capacity:44+2*count)
        func word(_ v:Int) {
            data.append(UInt8(truncatingIfNeeded:v))
            data.append(UInt8(truncatingIfNeeded:v >> 8))
        }
        func int(_ v:Int) { word(v); word(v >> 16) }
        data.append(contentsOf:"RIFF".utf8); int(36+count*2)
        data.append(contentsOf:"WAVEfmt ".utf8); int(16)
        word(1); word(1); int(hz); int(hz*2); word(2); word(16)
        data.append(contentsOf:"data".utf8); int(2*count)
        var seed:Int32 = 19
        for n in 0..<count {
            let beat = n*4/hz
            let t = Double(n*4%hz)/(4*Double(hz))
            let frequency = 440*pow(2,Double(notes[beat%notes.count]-69)/12)
            let phase = 2*Double.pi*t*frequency
            seed = 1664525 &* seed &+ 1013904223
            let noise = Double(seed)/2147483648
            var signal:Double
            switch index {
            case 0:
                let harmonics = 0.38*sin(2*phase)+0.22*sin(3*phase)
                signal = (sin(phase)+harmonics)*exp(-11*t)
            case 1:
                signal = 0.4*noise*exp(-60*t)
                if beat%4 == 0 { signal += sin(2*Double.pi*(52*t+2*(1-exp(-34*t))))*exp(-16*t) }
                if beat%4 == 2 { signal += (noise+0.4*sin(1140*t))*exp(-20*t) }
            default:
                signal = (sin(phase+0.11*sin(34*t))+0.22*sin(2*phase))*exp(-4*t)
            }
            let envelope = min(1,t*500)*min(1,(0.25-t)*80)
            word(Int(Int16(clamping:Int(signal*21000*envelope))))
        }
        return data
    }
}
