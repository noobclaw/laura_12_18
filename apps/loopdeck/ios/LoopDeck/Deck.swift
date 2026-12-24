import SwiftUI
import AVFoundation
import MediaPlayer
import PhotosUI
import CoreTransferable

func stamp(_ sec:Double) -> String {
    let n = Int((sec*10).rounded())
    return String(format:"%02d:%02d.%d",n/600,n/10%60,n%10)
}
struct MovieCopy:Transferable {
    let file:URL
    static var transferRepresentation:some TransferRepresentation {
        FileRepresentation(importedContentType:.movie) { received in
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            let url = dir.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at:received.file,to:url)
            return MovieCopy(file:url)
        }
    }
}

@MainActor final class Deck:ObservableObject {
    let transport = Transport()
    private let defaults = UserDefaults.standard
    private var root:URL { FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("Practice",isDirectory:true) }
    @Published var tracks:[Song] = []
    @Published var song = demos[0]
    @Published var prepared:Prepared?
    @Published var busy = false
    @Published var failed = false
    @Published var panel = ""
    @Published var stage = Stage()
    @Published var collapsed = false
    @Published var full = false
    @Published var region = Region(a:3.2,b:12.8)
    var length:Double { prepared?.length ?? 16 }
    @Published var position = 3.2
    @Published var loop = true
    @Published var playing = false
    @Published var tempo = 75
    @Published var st = -2
    @Published var cents = 0
    @Published var gains = [0,0,0]
    @Published var marks:[SectionMark] = []
    @Published var removed:(Int,SectionMark)?
    @Published var ramp = Ramp()
    @Published var training = false
    @Published var wraps = 0
    @Published var attachment:URL?
    private var clock:Timer?
    private var interruption:NSObjectProtocol?
    private var initialized = false

    func setup() {
        guard !initialized else { return }
        initialized = true
        if let bytes = defaults.data(forKey:"tracks") {
            do { tracks = try JSONDecoder().decode([Song].self,from:bytes) }
            catch { failed = true }
        }
        if !defaults.bool(forKey:"welcome") { panel = "library" }
        transport.onTick = { [weak self] pos,n,end in
            guard let self,self.playing else { return }
            self.position = pos
            if end { self.pause() }
            else if n>0 {
                self.wraps += n
                if self.training { self.tempo = self.ramp.rate(self.wraps); self.tune() }
                self.publish()
            }
        }
        let remote = MPRemoteCommandCenter.shared()
        remote.playCommand.addTarget { [weak self] _ in Task { @MainActor in self?.play() }; return .success }
        remote.pauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.pause() }; return .success }
        remote.togglePlayPauseCommand.addTarget { [weak self] _ in Task { @MainActor in self?.toggle() }; return .success }
        remote.skipForwardCommand.preferredIntervals = [5]
        remote.skipBackwardCommand.preferredIntervals = [5]
        remote.skipForwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.skip(5) }; return .success }
        remote.skipBackwardCommand.addTarget { [weak self] _ in Task { @MainActor in self?.skip(-5) }; return .success }
        interruption = NotificationCenter.default.addObserver(forName:AVAudioSession.interruptionNotification,
            object:nil,queue:.main) { [weak self] note in
                if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                    Task { @MainActor in self?.pause() }
                }
            }
        load(demos[0])
    }
    func dismiss() { defaults.set(true,forKey:"welcome"); panel = "" }
    private func publish() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle:song.title, MPMediaItemPropertyPlaybackDuration:length,
            MPNowPlayingInfoPropertyElapsedPlaybackTime:position,
            MPNowPlayingInfoPropertyPlaybackRate:playing ? Double(tempo)/100 : 0.0]
    }
    func pause() {
        clock?.invalidate(); transport.stop(); playing = false; publish()
    }
    func play() {
        guard prepared != nil,!busy else { return }
        if position>=length || (loop && (position<region.a || position>=region.b)) { position = loop ? region.a : 0 }
        do {
            tune()
            try transport.start(position,region,loop,length)
            playing = true
            clock?.invalidate()
            let timer = Timer(timeInterval:1.0/40,repeats:true) { [weak self] _ in
                Task { @MainActor in self?.transport.poll() }
            }
            clock = timer
            RunLoop.main.add(timer,forMode:.common)
            publish()
        } catch { pause(); failed = true }
    }
    func toggle() { if playing { pause() } else { play() } }
    func tune() { transport.tune(tempo,st,cents,gains); publish() }
    func skip(_ delta:Double) { seek(position+delta) }
    func seek(_ to:Double) {
        position = loop ? max(region.a,min(region.b-0.001,to)) : max(0,min(length,to))
        if playing { play() } else { transport.preview(position); publish() }
    }
    func trim(_ first:Bool,_ to:Double) { region.move(first,to,length); seek(position) }

    func remove(_ track:Song) {
        guard !track.demo,!busy else { return }
        if song == track { load(demos[0]) }
        tracks.removeAll { $0 == track }
        defaults.set(try? JSONEncoder().encode(tracks),forKey:"tracks")
        defaults.removeObject(forKey:track.id)
        try? FileManager.default.removeItem(at:root.appendingPathComponent(track.id))
    }
    func pick(_ source:URL,pro:Bool,temporary:Bool = false) {
        guard allowed(tracks.count,pro) else { panel = "pro"; return }
        let track = Song(id:UUID().uuidString+"."+source.pathExtension,title:source.deletingPathExtension().lastPathComponent)
        load(track,source:source,temporary:temporary)
    }
    func load(_ track:Song,source:URL? = nil,temporary:Bool = false) {
        guard !busy else { return }
        busy = true
        pause()
        let destination = root.appendingPathComponent(track.id)
        Task {
            defer { busy = false }
            do {
                let next = try await Task.detached(priority:.userInitiated) {
                    var dir = destination.deletingLastPathComponent()
                    let fm = FileManager.default
                    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
                    var values = URLResourceValues()
                    values.isExcludedFromBackup = true
                    try dir.setResourceValues(values)
                    if let source {
                        let scope = source.startAccessingSecurityScopedResource()
                        defer {
                            if scope { source.stopAccessingSecurityScopedResource() }
                            if temporary { try? fm.removeItem(at:source) }
                        }
                        try fm.copyItem(at:source,to:destination)
                    } else if let i = demos.firstIndex(of:track), !fm.fileExists(atPath:destination.path) {
                        try Demo.wav(i).write(to:destination,options:.atomic)
                    }
                    return try await Prepared.load(destination)
                }.value
                try transport.open(next)
                if let old = prepared,old.video != nil,let scratch = old.audio {
                    try? FileManager.default.removeItem(at:scratch)
                }
                prepared = next; song = track
                if source != nil {
                    tracks.append(track)
                    defaults.set(try JSONEncoder().encode(tracks),forKey:"tracks")
                }
                stage = Stage(); collapsed = false; full = false
                removed = nil; training = false; wraps = 0
                loop = track.demo; tempo = track.demo ? 75 : 100; st = track.demo ? -2 : 0
                gains = [0,0,0]; cents = 0
                region = track.demo ? Region(a:length*0.2,b:length*0.8) : Region(a:0,b:length)
                position = region.a
                marks = track.demo ? [
                    SectionMark(title:"intro",startSec:0,endSec:length/4,tempoPct:100,pitchSemitones:0,eqPreset:"0,0,0",cents:0),
                    snapshot("riff"),
                    SectionMark(title:"solo",startSec:length*0.7,endSec:length,tempoPct:85,pitchSemitones:0,eqPreset:"0,0,0",cents:0)
                ] : []
                if let data = defaults.data(forKey:track.id) {
                    marks = try JSONDecoder().decode([SectionMark].self,from:data)
                }
                transport.preview(position); publish()
                if source != nil { dismiss() }
            } catch {
                if source != nil && !tracks.contains(track) { try? FileManager.default.removeItem(at:destination) }
                failed = true
            }
        }
    }
    func snapshot(_ title:String) -> SectionMark {
        SectionMark(title:title,startSec:region.a,endSec:region.b,tempoPct:tempo,pitchSemitones:st,
                    eqPreset:gains.map(String.init).joined(separator:","),cents:cents)
    }
    func write(_ next:[SectionMark]) {
        do { defaults.set(try JSONEncoder().encode(next),forKey:song.id); marks = next }
        catch { failed = true }
    }
    func apply(_ mark:SectionMark,pro:Bool) {
        training = false; wraps = 0; loop = true
        region = Region(a:mark.startSec,b:min(length,mark.endSec))
        tempo = mark.tempoPct; st = mark.pitchSemitones; cents = mark.cents ?? 0
        gains = pro ? mark.gains : [0,0,0]
        tune(); seek(region.a)
    }
    func merge(_ url:URL) {
        guard !busy else { return }
        busy = true
        let previous = marks, duration = length
        Task {
            defer { busy = false }
            do {
                let result = try await Task.detached {
                    let scope = url.startAccessingSecurityScopedResource()
                    defer { if scope { url.stopAccessingSecurityScopedResource() } }
                    let f = try FileHandle(forReadingFrom:url)
                    defer { try? f.close() }
                    return try Pack.merge(f.read(upToCount:4194305) ?? Data(),duration,previous)
                }.value
                write(result); dismiss()
            } catch { failed = true }
        }
    }
    func share(_ type:String,_ store:Store) {
        guard !busy,let prepared else { return }
        guard type == "png" || store.pro else { panel = "pro"; return }
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("LoopDeck."+type)
        let bounds = loop ? region : Region(a:0,b:length)
        let mark = snapshot(song.title), levels = gains
        let pack = Pack(trackName:song.title,sections:marks.isEmpty ? [snapshot(store.t("loop"))] : marks)
        busy = true
        Task {
            defer { busy = false }
            do {
                switch type {
                case "wav":
                    guard let audio = prepared.audio else { throw PracticeError.invalid }
                    try await Task.detached {
                        try SignalPath.render(audio,out,bounds,mark.tempoPct,mark.pitchSemitones,mark.cents ?? 0,levels)
                    }.value
                case "loopdeck": try pack.bytes().write(to:out,options:.atomic)
                default:
                    let renderer = ImageRenderer(content:PracticeCard(d:self,s:store).frame(width:1080,height:1350))
                    renderer.scale = 1
                    guard let data = renderer.uiImage?.pngData() else { throw PracticeError.invalid }
                    try data.write(to:out,options:.atomic)
                }
                attachment = out
            } catch { failed = true }
        }
    }
}
