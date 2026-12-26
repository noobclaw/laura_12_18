import Combine
import Foundation

struct Position: Codable, Equatable {
    var blockIndex = 0, sentenceIndex = 0, charOffset = 0
}
struct Document: Codable, Identifiable {
    var documentId = UUID()
    var id: UUID { documentId }
    var title, format: String
    var blocks: [Block]
    var sample = false
    var position = Position()
    var totalListeningSeconds = 0, previewSeconds = 0
    var bookmarks = [Position]()
    var filterSettings = Filters()
    var lockedLanguage = "en-US"
    var studio = false
    var pages: Int { blocks.last?.page ?? 1 }
    var current: Block { blocks[position.blockIndex] }
    var twoColumns: Bool { blocks.contains { $0.column == 2 } }
    var length: Int { blocks.reduce(0) { $0 + ($1.isSkipped ? 0 : $1.text.utf16.count) } }
    var progress: Double {
        let offset = blocks.prefix(position.blockIndex).reduce(0) { $0 + ($1.isSkipped ? 0 : $1.text.utf16.count) }
        return min(1, Double(offset + position.charOffset)/Double(max(1,length)))
    }
    var canPreview: Bool { previewSeconds < 300 }
    mutating func apply(_ filters: Filters, reset: Bool = false) {
        filterSettings = filters
        for i in blocks.indices {
            if reset { blocks[i].overrideSkip = nil }
            blocks[i].apply(filters)
        }
    }
    mutating func seek(_ fraction: Double) {
        var count = Int(max(0,min(1,fraction)) * Double(max(0,length-1)))
        for (i,b) in blocks.enumerated() where !b.isSkipped {
            let n = b.text.utf16.count
            if count < n {
                let j = b.sentences.lastIndex { $0.location <= count } ?? 0
                position = Position(blockIndex:i,sentenceIndex:j,charOffset:b.sentences[j].location)
                return
            }
            count -= n
        }
    }
}
struct Shelf: Codable {
    var docs: [Document]
    var active = 0
    var defaults = Filters()
    var rate = 1.0
    var language = Locale.preferredLanguages.first ?? "en"
    var current: Document {
        get { docs[active] }
        set { docs[active] = newValue }
    }
    var canImportFree: Bool { docs.filter { !$0.sample }.count < 3 }
    static func initial() -> Shelf {
        let data = Bundle.main.url(forResource:"attention", withExtension:"json").flatMap { try? Data(contentsOf:$0) }
        let lines = data.flatMap { try? JSONDecoder().decode([Line].self, from:$0) } ?? [Line(1,"Attention Is All You Need")]
        let guide = [
            Line(1,"Open a paper, scan a printed page, or paste a passage. Your documents stay on this device."),
            Line(1,"Tap a paragraph to start there. Use Smart Layout to hear a skipped citation or put a running header back."),
            Line(2,"Before a flight, pick a local voice and play a sentence. The voice language stays locked to this document, even when reading numbers."),
            Line(2,"Use the bookmark beside the playback controls to save a passage. Hold the bookmark to return to it.")
        ]
        return Shelf(docs:[
            Document(title:"Attention Is All You Need (Excerpt)",format:"PDF",blocks:DocumentLayoutParser.parse(lines),sample:true),
            Document(title:"Offline Reading Guide",format:"TXT",blocks:DocumentLayoutParser.parse(guide),sample:true)
        ])
    }
}
@MainActor final class LibraryStore: ObservableObject {
    // Keep high-frequency speech checkpoints independent of large book bodies.
    private struct Checkpoint: Codable {
        let id: UUID
        let position: Position
        let seconds, preview: Int
    }
    @Published var shelf: Shelf
    @Published var problem = false
    let url: URL
    private var checkpointURL: URL { url.appendingPathExtension("cursor") }
    init(url: URL = URL.applicationSupportDirectory.appending(path:"shelf.json")) {
        self.url = url
        if let data = try? Data(contentsOf:url), let saved = try? JSONDecoder().decode(Shelf.self,from:data),
           saved.docs.indices.contains(saved.active) {
            shelf = saved
            if let bytes = try? Data(contentsOf:checkpointURL),
               let mark = try? JSONDecoder().decode(Checkpoint.self,from:bytes),
               mark.id == saved.current.id, saved.current.blocks.indices.contains(mark.position.blockIndex),
               mark.seconds >= saved.current.totalListeningSeconds {
                shelf.current.position = mark.position
                shelf.current.totalListeningSeconds = mark.seconds
                shelf.current.previewSeconds = mark.preview
            }
        } else {
            shelf = .initial()
            if FileManager.default.fileExists(atPath:url.path) {
                try? FileManager.default.copyItem(at:url,to:url.appendingPathExtension(UUID().uuidString))
                problem = true
            } else { save() }
        }
    }
    func checkpoint() {
        let d = shelf.current
        let mark = Checkpoint(id:d.id,position:d.position,seconds:d.totalListeningSeconds,preview:d.previewSeconds)
        do { try JSONEncoder().encode(mark).write(to:checkpointURL,options:.atomic) }
        catch { problem = true }
    }
    func save() {
        do {
            try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            try JSONEncoder().encode(shelf).write(to:url,options:.atomic)
            if FileManager.default.fileExists(atPath:checkpointURL.path) {
                try FileManager.default.removeItem(at:checkpointURL)
            }
        } catch { problem = true }
    }
}
