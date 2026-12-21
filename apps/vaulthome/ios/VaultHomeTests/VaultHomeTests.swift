import XCTest
import PDFKit
import UIKit
@testable import VaultHome

final class VaultHomeTests: XCTestCase {
    func testTC_VH_01_FreeGate() throws {
        var h = Home.demo()
        h.items = (0..<30).map { Item(box:"bin1",name:"Tool \($0)") }
        XCTAssertNoThrow(try h.permitted(from:0,pro:false))
        XCTAssertTrue(h.items.allSatisfy { $0.photo.isEmpty })
        h.items.append(Item(box:"bin1",name:"Tool 31"))
        XCTAssertThrowsError(try h.permitted(from:30,pro:false))
        XCTAssertNoThrow(try h.permitted(from:30,pro:true))
        XCTAssertEqual(try Backup.restore(Backup.export(h)),h)
        XCTAssertNoThrow(try h.permitted(from:31,pro:false))
    }
    func testTC_VH_02_ReceiptOCRParser() throws {
        let r = ReceiptOCRParser.parse(ReceiptOCRParser.sample)
        XCTAssertEqual(r.merchant,"Northstar Camera")
        XCTAssertEqual(try parsePrice(r.amount),124995)
        XCTAssertEqual(r.date,"2026-03-17")
        XCTAssertEqual(r.serial,"XQ-3481-BC")
        let b = ReceiptOCRParser.parse("Receipt\nStore: Oak Tools\n04/23/2025\nTotal: €89,50\nSerial Number: DR-008")
        XCTAssertEqual(b.merchant,"Oak Tools")
        XCTAssertEqual(b.serial,"DR-008")
        XCTAssertEqual(try parsePrice(b.amount),8950)
        XCTAssertEqual(b.date,"04/23/2025")
        XCTAssertEqual(ReceiptOCRParser.parse("Subtotal 55.28").amount,"")
    }
    func testTC_VH_03_MoveAndCurrency() {
        var h = Home.demo()
        let items = h.items
        XCTAssertEqual(h.total,624000)
        XCTAssertEqual(h.subtotal("room1"),399000)
        XCTAssertEqual(h.subtotal("room2"),225000)
        h.move("bin1",to:"room2")
        XCTAssertEqual(items,h.items)
        XCTAssertEqual(h.subtotal("room1"),0)
        XCTAssertEqual(h.subtotal("room2"),624000)
        let usd = h.money(h.total)
        h.currency = "EUR"
        XCTAssertTrue(h.money(h.total).contains("€"))
        XCTAssertNotEqual(usd,h.money(h.total))
        XCTAssertNotNil(Reports.qr(h.boxes[0].code).cgImage)
        h.items.append(Item(box:"bin1",name:"Personal"))
        h.clearDemo()
        XCTAssertEqual(h.items.count,1)
        XCTAssertNoThrow(try h.checked())
    }
    func testTC_VH_04_Backup() throws {
        let fixture = URL(fileURLWithPath:#filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("portable.vhbackup")
        let shared = try PortableZIP.restore(Data(contentsOf:fixture))
        XCTAssertEqual(shared.total,86420)
        XCTAssertEqual(shared.currency,"CAD")
        XCTAssertEqual(shared.items.first?.notes,"備品")
        let h = Home.demo { Data($0.utf8).base64EncodedString() }
        let bytes = try Backup.export(h)
        var wiped = Home()
        wiped = try PortableZIP.restore(bytes)
        XCTAssertEqual(wiped,h)
        XCTAssertEqual(try PortableZIP.restore(PortableZIP.export(h)),h)
        let archive = try JSONDecoder().decode(Backup.self,from:bytes)
        let bad = Backup(manifest:archive.manifest,inventory:archive.inventory+" ")
        XCTAssertThrowsError(try Backup.restore(JSONEncoder().encode(bad)))
    }
    func testTC_VH_05_SortlyAndBinder() throws {
        let input = "Name,Folder/Room,Box/Bin,Qty,Price/Value,Serial,Warranty,Notes\r\n\"Drill, XL\",Garage,Tools,2,\"1,000.25\",DE-45,2029,\"One \"\"kit\"\"\r\nblue\""
        let csv = try CSV(input)
        XCTAssertEqual(Array(csv.mapping.prefix(8)),Array(0..<8))
        let home = try csv.applying(to:Home(),room:"R",box:"B")
        XCTAssertEqual(home.total,200050)
        XCTAssertEqual(home.subtotal(home.rooms[0].id),200050)
        XCTAssertEqual(home.items[0].notes,"One \"kit\"\r\nblue")
        let back = try CSV(String(decoding:CSV.export(home),as:UTF8.self)).applying(to:Home(),room:"R",box:"B")
        XCTAssertEqual(back.total,home.total)
        XCTAssertEqual(back.items[0].serial,"DE-45")
        XCTAssertThrowsError(try CSV("Name\n\"unfinished"))
        var many = home
        many.items += (1...40).map { Item(box:home.boxes[0].id,name:"Part \($0)") }
        let bytes = Reports.pdf(many,labels:false) { $0 }
        XCTAssertTrue(bytes.starts(with:Data("%PDF".utf8)))
        let pdf = try XCTUnwrap(PDFDocument(data:bytes))
        XCTAssertGreaterThanOrEqual(pdf.pageCount,4)
        XCTAssertTrue(pdf.string?.contains("DE-45") == true)
        XCTAssertTrue(pdf.string?.contains("2,000.50") == true)
        XCTAssertEqual(PDFDocument(data:Reports.pdf(home,labels:true) { $0 })?.pageCount,1)
        let card = Reports.card(home,hidden:true) { $0 }
        XCTAssertEqual(card.cgImage?.width,1080)
        XCTAssertEqual(card.cgImage?.height,1350)
    }
    func testTenLocalesAndNoPriceLiterals() throws {
        XCTAssertEqual(Set(languages).count,10)
        let root = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("VaultHome")
        let pattern = #"\p{Sc}\s*(?:\d{2,}|\d+[.,]\d+)"#
        for table in ["Localizable","InfoPlist"] {
            var expected: Set<String>?
            for language in languages {
                let file = root.appendingPathComponent(language+".lproj/"+table+".strings")
                let text = try String(contentsOf:file,encoding:.utf8)
                let plist = try PropertyListSerialization.propertyList(from:Data(text.utf8),options:[],format:nil)
                let dict = try XCTUnwrap(plist as? [String:String])
                let keys = Set(dict.keys)
                XCTAssertFalse(keys.isEmpty)
                XCTAssertTrue(dict.values.allSatisfy { !$0.isEmpty })
                XCTAssertNil(text.range(of:#"\p{Sc}\s*\d+"#,options:.regularExpression))
                if let expected { XCTAssertEqual(keys,expected) } else { expected = keys }
            }
        }
        for path in ["Catalog.swift","Editor.swift","Purchases.swift"] {
            let source = try String(contentsOf:root.appendingPathComponent(path),encoding:.utf8)
            XCTAssertNil(source.range(of:pattern,options:.regularExpression))
            if path == "Editor.swift" { XCTAssertTrue(source.contains(".displayPrice")) }
        }
    }
}
