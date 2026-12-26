import AVFoundation
import Combine
import Foundation
import MediaPlayer

@MainActor final class SystemSpeechEngine: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    let library: LibraryStore
    let studio = KokoroStudioEngine()
    let store = StoreManager()
    let review = ReviewPromptManager()
    private let synth = AVSpeechSynthesizer()
    private var active: AVSpeechUtterance?
    private var studioTask: Task<Void,Never>?
    private var clock: Task<Void,Never>?
    private var start = 0
    private var resume = false
    @Published var playing = false
    @Published var word = NSRange(location:0,length:0)
    @Published var sleepMinutes = 0
    @Published var voiceError = false
    private var deadline: Date?
    var doc: Document {
        get { library.shelf.current }
        set { library.shelf.current = newValue }
    }
    var duration: Double { Double(doc.length)/(14*library.shelf.rate) }
    init(_ library: LibraryStore) {
        self.library = library
        super.init()
        synth.delegate = self
        let commands = MPRemoteCommandCenter.shared()
        commands.skipForwardCommand.preferredIntervals = [15]
        commands.skipBackwardCommand.preferredIntervals = [15]
        command(commands.playCommand) { $0.play() }
        command(commands.pauseCommand) { $0.pause() }
        command(commands.togglePlayPauseCommand) { $0.toggle() }
        command(commands.skipForwardCommand) { $0.skip(15) }
        command(commands.skipBackwardCommand) { $0.skip(-15) }
        NotificationCenter.default.addObserver(self,selector:#selector(interruption(_:)),name:AVAudioSession.interruptionNotification,object:nil)
    }
    private func command(_ cmd: MPRemoteCommand, _ action: @escaping @MainActor @Sendable (SystemSpeechEngine)->Void) {
        cmd.addTarget { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in if let self { action(self) } }
            return .success
        }
    }
    @objc nonisolated private func interruption(_ note: Notification) {
        guard let value = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        let flags = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        Task { @MainActor [weak self] in
            guard let self else { return }
            if value == AVAudioSession.InterruptionType.began.rawValue {
                self.resume = self.playing; self.pause()
            } else if self.resume {
                self.resume = false
                if AVAudioSession.InterruptionOptions(rawValue:flags).contains(.shouldResume) { self.play() }
            }
        }
    }
    static func language(_ document: Document, for _: String) -> String { document.lockedLanguage }
    static func best(_ language: String) -> AVSpeechSynthesisVoice? {
        func rank(_ quality: AVSpeechSynthesisVoiceQuality) -> Int {
            switch quality {
            case .premium: return 3
            case .enhanced: return 2
            default: return 1
            }
        }
        return AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.caseInsensitiveCompare(language) == .orderedSame && !$0.voiceTraits.contains(.isPersonalVoice)
        }.max { rank($0.quality) < rank($1.quality) }
    }
    func timer(_ minutes: Int) {
        sleepMinutes = minutes
        deadline = minutes > 0 ? Date().addingTimeInterval(Double(minutes*60)) : nil
    }
    func pause() {
        playing = false; active = nil
        synth.stopSpeaking(at:.immediate)
        studioTask?.cancel(); studio.stop(); clock?.cancel()
        library.save(); metadata()
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
    }
    func toggle() { if playing { pause() } else { play() } }
    func edit(_ change: (inout Document)->Void) {
        let wasPlaying = playing
        pause(); change(&doc); word.length = 0; library.save()
        if wasPlaying { play() }
    }
    func skip(_ seconds: Double) { seek(doc.progress+seconds/max(1,duration)) }
    func seek(_ fraction: Double) { edit { $0.seek(fraction) } }
    func play() {
        guard !playing else { return }
        if doc.progress >= 1 { doc.position = Position() }
        if !store.pro && !doc.canPreview { doc.apply(.off,reset:true); doc.studio = false }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback,mode:.spokenAudio)
            try session.setActive(true)
        } catch { voiceError = true; return }
        playing = true
        clock = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                self?.tick()
            }
        }
        speak()
    }
    private func tick() {
        guard playing else { return }
        doc.totalListeningSeconds += 1
        if !store.pro && doc.canPreview && (doc.studio || doc.filterSettings != .off) {
            doc.previewSeconds += 1
            if !doc.canPreview { edit { $0.apply(.off,reset:true); $0.studio = false } }
        }
        if let deadline, deadline <= Date() { timer(0); pause() }
        metadata(); library.checkpoint()
    }
    private func metadata() {
        let time = duration
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle:doc.title, MPMediaItemPropertyPlaybackDuration:time,
            MPNowPlayingInfoPropertyElapsedPlaybackTime:doc.progress*time,
            MPNowPlayingInfoPropertyPlaybackRate:playing ? 1.0 : 0.0
        ]
    }
    private func followingSentence() -> String? {
        let position = doc.position
        for i in position.blockIndex..<doc.blocks.count {
            let block = doc.blocks[i]
            if sleepMinutes == -1 && block.page != doc.current.page { return nil }
            if block.isSkipped { continue }
            let index = i == position.blockIndex ? position.sentenceIndex+1 : 0
            if let range = block.sentences.dropFirst(index).first {
                return (block.text as NSString).substring(with:range)
            }
        }
        return nil
    }
    private func speak() {
        guard playing else { return }
        while doc.current.isSkipped || doc.position.sentenceIndex >= doc.current.sentences.count {
            let next = doc.position.blockIndex+1
            guard next < doc.blocks.count else {
                doc.position.charOffset = doc.current.isSkipped ? 0 : doc.current.text.utf16.count
                pause()
                if doc.totalListeningSeconds > 0 { review.milestone() }
                return
            }
            let boundary = doc.blocks[next].page != doc.current.page
            doc.position = Position(blockIndex:next)
            if boundary && sleepMinutes == -1 { timer(0); pause(); return }
        }
        let b = doc.current, range = b.sentences[doc.position.sentenceIndex]
        start = max(range.location,min(doc.position.charOffset,NSMaxRange(range)-1))
        let text = (b.text as NSString).substring(with:NSRange(location:start,length:NSMaxRange(range)-start))
        let speed = Float(library.shelf.rate)
        word = NSRange(location:start,length:0)
        library.checkpoint(); metadata()
        if doc.studio && studio.ready && doc.lockedLanguage.hasPrefix("en") {
            studioTask = Task {
                do {
                    try await studio.play(text,speed:speed,next:followingSentence()) { fraction in
                        let offset = Int(fraction*Double(text.utf16.count))
                        let words = text as NSString
                        let before = words.range(of:" ",options:.backwards,range:NSRange(location:0,length:min(offset,words.length)))
                        let lo = before.location == NSNotFound ? 0 : NSMaxRange(before)
                        let after = words.range(of:" ",options:[],range:NSRange(location:lo,length:words.length-lo))
                        let hi = after.location == NSNotFound ? words.length : after.location
                        self.highlight(NSRange(location:lo,length:hi-lo))
                    }
                    if !Task.isCancelled { advance() }
                } catch {
                    if !Task.isCancelled { doc.studio = false; studio.failed = true; speak() }
                }
            }
        } else {
            let utterance = AVSpeechUtterance(string:text)
            guard let voice = Self.best(Self.language(doc,for:text)) else { voiceError = true; pause(); return }
            utterance.voice = voice
            utterance.prefersAssistiveTechnologySettings = false
            utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate,max(AVSpeechUtteranceMinimumSpeechRate,0.33*speed))
            active = utterance; synth.speak(utterance)
        }
    }
    private func highlight(_ range: NSRange) {
        guard word.location != start+range.location || word.length != range.length else { return }
        word = NSRange(location:start+range.location,length:range.length)
        doc.position.charOffset = word.location
        library.checkpoint()
    }
    private func advance() {
        doc.position.sentenceIndex += 1
        doc.position.charOffset = doc.current.sentences.dropFirst(doc.position.sentenceIndex).first?.location ?? doc.current.text.utf16.count
        speak()
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
                           utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, let active = self.active, ObjectIdentifier(active) == token else { return }
            self.highlight(characterRange)
        }
    }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let token = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, let active = self.active, ObjectIdentifier(active) == token else { return }
            self.active = nil
            self.advance()
        }
    }
}
