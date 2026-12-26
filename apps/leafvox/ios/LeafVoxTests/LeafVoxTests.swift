import XCTest
import UIKit
import AVFoundation
@testable import LeafVox

final class LeafVoxTests: XCTestCase {
    private func fixture() throws -> [Block] {
        let url = try XCTUnwrap(Bundle(for:Self.self).url(forResource:"sample_layout_fixture",withExtension:"json"))
        let lines = try JSONDecoder().decode([Line].self,from:Data(contentsOf:url))
        return DocumentLayoutParser.parse(lines)
    }
    func testTC01ColdShelf() {
        let shelf = Shelf.initial()
        XCTAssertEqual(shelf.docs.count,2)
        XCTAssertTrue(shelf.docs.allSatisfy { $0.sample && $0.length > 0 })
        XCTAssertTrue(shelf.current.twoColumns)
    }
    func testTC02ReadingOrder() throws {
        let list = try fixture()
        for page in 1...4 {
            let blocks = list.filter { $0.page == page && !$0.isSkipped }
            XCTAssertEqual(blocks.map(\.column),[1,1,2,2,2])
            XCTAssertEqual(blocks.map(\.text).joined(),"Left algorithm  continues.Right \(page).Second .")
        }
        let lines = [Line(1,"R2",0.55,0.7,0.4),Line(1,"L2",0.05,0.6,0.4),
                     Line(1,"R1",0.55,0.2,0.4),Line(1,"L1",0.05,0.3,0.4)]
        XCTAssertEqual(DocumentLayoutParser.parse(lines).map(\.text),["L1","L2","R1","R2"])
        XCTAssertNil(DocumentLayoutParser.gutter([Line(1,"one column")]))
    }
    func testTC03Reversible() throws {
        var doc = Document(title:"Fixture",format:"PDF",blocks:try fixture())
        let raw = doc.blocks.map(\.original)
        for reason in [SkipReason.header,.footer,.pageNumber] {
            XCTAssertEqual(doc.blocks.filter { $0.isSkipped && $0.skipReason == reason }.count,4)
        }
        doc.apply(.off)
        XCTAssertFalse(doc.blocks.contains(where:\.isSkipped))
        XCTAssertEqual(doc.blocks.map(\.original),raw)
        doc.blocks[0].overrideSkip = true
        doc.apply(.off)
        XCTAssertEqual(doc.current.skipReason,.manual)
        doc.apply(.off,reset:true)
        XCTAssertFalse(doc.current.isSkipped)
        let lines = (1...5).map { Line($0,$0 <= 2 ? "repeat" : "unique\($0)",0,0.05,1) }
        XCTAssertEqual(DocumentLayoutParser.parse(lines).filter(\.isSkipped).count,2)
    }
    func testTC04InlineNoise() throws {
        let list = try fixture()
        XCTAssertEqual(list.filter { $0.skipReason == .citation }.count,8)
        XCTAssertTrue(list.contains { $0.original.contains("algo-\nrithm") && $0.text.contains("algorithm") })
        XCTAssertEqual(DocumentLayoutParser.parse([Line(1,"Page 42")]).first?.skipReason,.pageNumber)
    }
    @MainActor func testTC05LanguageLock() async {
        var doc = Shelf.initial().current
        doc.lockedLanguage = "de-DE"
        for s in ["42","USA","1.5"] { XCTAssertEqual(SystemSpeechEngine.language(doc,for:s),"de-DE") }
    }
    @MainActor func testTC06OfflineDefault() async {
        XCTAssertFalse(Shelf.initial().current.studio)
        let studio = KokoroStudioEngine()
        XCTAssertFalse(studio.loading)
        #if targetEnvironment(simulator)
        studio.download()
        while studio.loading { await Task.yield() }
        XCTAssertTrue(studio.failed)
        await studio.clear()
        XCTAssertFalse(studio.ready)
        #endif
        if let local = SystemSpeechEngine.best("en-US") { XCTAssertEqual(local.language,"en-US") }
    }
    @MainActor func testTC07AtomicResume() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:url) }
        let lib = LibraryStore(url:url)
        let pos = Position(blockIndex:1,sentenceIndex:1,charOffset:70)
        lib.shelf.current.position = pos
        lib.shelf.current.bookmarks = [pos]
        lib.shelf.current.totalListeningSeconds = 53
        lib.shelf.current.lockedLanguage = "fr-FR"
        lib.shelf.current.apply(.off)
        lib.save()
        let reopened = LibraryStore(url:url).shelf.current
        XCTAssertEqual(reopened.id,lib.shelf.current.id)
        XCTAssertEqual(reopened.position,pos)
        XCTAssertEqual(reopened.bookmarks,[pos])
        XCTAssertEqual(reopened.totalListeningSeconds,53)
        XCTAssertEqual(reopened.lockedLanguage,"fr-FR")
        XCTAssertEqual(reopened.filterSettings,.off)
        lib.shelf.current.position.charOffset = 75
        lib.checkpoint()
        XCTAssertEqual(LibraryStore(url:url).shelf.current.position.charOffset,75)
        lib.save()
    }
    @MainActor func testTC08FreePreview() async throws {
        var shelf = Shelf.initial()
        var own = try DocumentImporter.make("Custom","PDF", [Line(1,"Listen to my work.")])
        for _ in 0..<3 {
            XCTAssertTrue(shelf.canImportFree)
            own.documentId = UUID()
            shelf.docs.append(own)
        }
        XCTAssertFalse(shelf.canImportFree)
        own.previewSeconds = 299
        XCTAssertTrue(own.canPreview)
        own.previewSeconds += 1
        XCTAssertFalse(own.canPreview)
        XCTAssertEqual(StoreManager.productID,"com.lauraco.leafvox.pro")
    }
    @MainActor func testTC09PNG() async throws {
        var doc = Shelf.initial().current
        let hidden = try XCTUnwrap(ShareCardRenderer.png(doc,hidden:true))
        let image = try XCTUnwrap(UIImage(data:hidden)?.cgImage)
        XCTAssertEqual(image.width,1080); XCTAssertEqual(image.height,1350)
        XCTAssertEqual(Array(hidden.prefix(4)),[137,80,78,71])
        XCTAssertNotEqual(hidden,ShareCardRenderer.png(doc,hidden:false))
        doc.title = "Secret"
        XCTAssertEqual(hidden,ShareCardRenderer.png(doc,hidden:true))
    }
    @MainActor func testTC10Localizations() async throws {
        XCTAssertEqual(languages.count,10)
        let lib = LibraryStore(url:FileManager.default.temporaryDirectory.appendingPathComponent("language-test.json"))
        for name in ["Localizable","InfoPlist"] {
            var keys: Set<String>?
            for language in languages {
                let dir = Bundle.main.bundleURL.appendingPathComponent(language+".lproj")
                let file = dir.appendingPathComponent(name+".strings")
                let values = try XCTUnwrap(try PropertyListSerialization.propertyList(from:Data(contentsOf:file),format:nil) as? [String:String])
                XCTAssertFalse(values.isEmpty)
                if let keys { XCTAssertEqual(keys,Set(values.keys)) }
                keys = Set(values.keys)
                if name == "Localizable" {
                    lib.shelf.language = language
                    XCTAssertEqual(lib.t("library"),values["library"])
                }
            }
        }
    }
}
