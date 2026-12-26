import Foundation

enum StudioError: Error { case invalid, unavailable, exportFailed }
struct TimedWord: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var text: String
    let startMs: Int
    let endMs: Int
    var isEmphasized = false
    var breakBefore = false
}

struct CaptionCue: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var words: [TimedWord]
    var startMs: Int { words.first?.startMs ?? 0 }
    var endMs: Int { words.last?.endMs ?? 0 }
    var text: String {
        words.enumerated().map { i, w in
            (i == 0 ? "" : w.breakBefore ? "\n" : " ") + w.text
        }.joined()
    }
}

enum StudioPreset: String, Codable, CaseIterable {
    case gold, box, cinema, third, coral, minimal
}
struct CaptionStyle: Codable, Equatable {
    var preset = StudioPreset.gold
    var size = 42.0
    var y = 72.0
}

struct CaptionProject: Codable, Identifiable {
    var id = UUID().uuidString
    var title: String
    var file: String
    var durationMs: Int
    var fps: Double
    var resolution: Int
    var timeline: WordLockedTimelineEngine
    var style = CaptionStyle()
    var exported = false
    var modified = Date()
    var wave: [Float] = []
    var demo: Bool { file == "demo.mp4" }
    var lastExport: URL { Self.folder.appendingPathComponent(id+"-captioned.mp4") }
    var url: URL { demo ? Bundle.main.bundleURL.appendingPathComponent(file) : Self.folder.appendingPathComponent(file) }
    static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    static func demoProject() throws -> Self {
        let data = try Data(contentsOf: Bundle.main.bundleURL.appendingPathComponent("sample_captions_fixture.json"))
        let track = try JSONDecoder().decode(WordLockedTimelineEngine.self, from: data)
        return Self(title: "Edit like a pro", file: "demo.mp4", durationMs: 45000, fps: 60, resolution: 1080, timeline: track)
    }
    func allowsVideo(pro: Bool, used: Bool) -> Bool { pro || (!used && durationMs <= 60000) }
}

struct WordLockedTimelineEngine: Codable, Equatable {
    var cues: [CaptionCue]
    var words: [TimedWord] { cues.flatMap(\.words) }

    static func distribute(_ text: String, from a: Int, to b: Int) throws -> [TimedWord] {
        var parts: [(String, Bool)] = []
        for line in text.components(separatedBy: .newlines) {
            for (i, token) in line.split(whereSeparator: \.isWhitespace).enumerated() {
                parts.append((String(token), i == 0 && !parts.isEmpty))
            }
        }
        guard !parts.isEmpty, a >= 0, b - a >= parts.count else { throw StudioError.invalid }
        let weight = parts.reduce(0) { $0 + $1.0.count }
        var cursor = a, count = 0
        return parts.enumerated().map { i, pair in
            count += pair.0.count
            let next = a + i + 1 + (b - a - parts.count) * count / weight
            defer { cursor = next }
            return TimedWord(text: pair.0, startMs: cursor, endMs: next, breakBefore: pair.1)
        }
    }

    mutating func editWordText(cueId: String, wordId: String, newText: String) throws {
        guard let i = cues.firstIndex(where: { $0.id == cueId }),
              let j = cues[i].words.firstIndex(where: { $0.id == wordId }) else { throw StudioError.invalid }
        let old = cues[i].words[j]
        var pieces = try Self.distribute(newText, from: old.startMs, to: old.endMs)
        pieces[0].id = old.id
        pieces[0].breakBefore = old.breakBefore
        for k in pieces.indices { pieces[k].isEmphasized = old.isEmphasized }
        cues[i].words.replaceSubrange(j...j, with: pieces)
    }

    mutating func splitCue(cueId: String, atWordIndex index: Int) {
        guard let i = cues.firstIndex(where: { $0.id == cueId }),
              index > 0, index < cues[i].words.count else { return }
        let tail = Array(cues[i].words[index...])
        cues[i].words.removeSubrange(index...)
        cues.insert(CaptionCue(words: tail), at: i+1)
    }

    mutating func mergeCues(firstCueId: String, secondCueId: String) {
        guard let i = cues.firstIndex(where: { $0.id == firstCueId }), i+1 < cues.count,
              cues[i+1].id == secondCueId, cues[i].endMs <= cues[i+1].startMs else { return }
        let tail = cues.remove(at: i+1)
        cues[i].words.append(contentsOf: tail.words)
    }

    mutating func shiftCue(cueId: String, deltaMs: Int) {
        guard let i = cues.firstIndex(where: { $0.id == cueId }) else { return }
        let low = (i == 0 ? 0 : cues[i-1].endMs) - cues[i].startMs
        let high = (i+1 < cues.count ? cues[i+1].startMs : Int.max) - cues[i].endMs
        let d = max(low, min(deltaMs, high))
        cues[i].words = cues[i].words.map {
            TimedWord(id: $0.id, text: $0.text, startMs: $0.startMs+d, endMs: $0.endMs+d,
                      isEmphasized: $0.isEmphasized, breakBefore: $0.breakBefore)
        }
    }

    mutating func autoRewrap(maxCharsPerLine: Int = 24, maxLines: Int = 2) {
        var groups = [CaptionCue](), line = 0, length = 0
        for var w in words {
            let previous = groups.last?.words.last
            let wrap = length + w.text.count + 1 > maxCharsPerLine
            if previous == nil || w.startMs - (previous?.endMs ?? 0) >= 650 || (wrap && line + 1 >= maxLines) {
                groups.append(CaptionCue(words: []))
                line = 0
                length = 0
            }
            w.breakBefore = wrap && length > 0
            if w.breakBefore { line += 1; length = 0 }
            length += (length == 0 ? 0 : 1) + w.text.count
            groups[groups.count-1].words.append(w)
        }
        cues = groups
    }
}
