import XCTest
import PDFKit
@testable import RentLedger

final class RentLedgerTests:XCTestCase {
    let sample = Book.sample("2026-12-20")
    let csv = "Property Name,Unit Number,Tenant Name,Opening Balance,As Of,Monthly Rent\r\n\"Maple, West\",A,Riley,85.00,2026-10-02,2100\r\nOak,B,Sam,-250,2026-11-01,1000"
    func test_TC_RL_01_FreeGateAndCSV() {
        XCTAssertTrue(Book().canAdd(2,pro:false))
        XCTAssertFalse(sample.canAdd(1,pro:false))
        XCTAssertTrue(sample.canAdd(100,pro:true))
        XCTAssertTrue(sample.csv().contains("allocation"))
        XCTAssertTrue(sample.csv().contains("expense"))
        XCTAssertTrue(sample.csv().contains("250.00"))
    }
    func test_TC_RL_02_AllocationAndRecurring() {
        XCTAssertEqual(sample.units.map(\.balance),[-25000,8500])
        XCTAssertEqual(sample.units.map{$0.status("2026-12-20")},["prepaid","partial"])
        XCTAssertEqual(sample.totals("2026-12").flow,324000)
        XCTAssertEqual(sample.totals("2026-12").noi,468000)
        XCTAssertEqual(sample.totals("2026-11").noi,434000)
        var r = Rental(property:"A",unit:"1",tenant:"B")
        let c = Charge(date:"2026-12-01",kind:"rent",amountCents:200)
        let d = Charge(date:"2026-12-05",kind:"water",amountCents:125)
        r.charge(c)
        XCTAssertEqual(r.status("2026-12-02"),"overdue")
        r.charge(d)
        r.pay(40,d.date,"cash",priority:d.id)
        XCTAssertEqual(r.open(c),200)
        XCTAssertEqual(r.open(d),85)
        r.pay(335,d.date,"bank")
        XCTAssertEqual(r.credit,50)
        r.charge(Charge(date:"2027-01-01",kind:"rent",amountCents:50))
        XCTAssertEqual(r.balance,0)
        XCTAssertEqual(r.credit,0)
        XCTAssertEqual(r.through("2027-01-01").credit,50)
        XCTAssertEqual(nextRent("2024-02-20","fortnightly"),"2024-03-05")
        XCTAssertEqual(nextRent("2024-01-31","monthly"),"2024-02-29")
        XCTAssertEqual(split(101,60),61)
        XCTAssertEqual(split(-101,50),-51)
        var b = sample
        b.post("2027-01-01")
        b.post("2027-01-01")
        XCTAssertEqual(b.expenses.count,32)
        XCTAssertTrue(b.annual("2026",{$0},owners:true).contains(["Maple Duplex","total","60%","40%"]))
    }
    func test_TC_RL_03_Offline() throws {
        let path = try XCTUnwrap(Bundle.main.path(forResource:"en",ofType:"lproj"))
        let en = try XCTUnwrap(Bundle(path:path))
        XCTAssertEqual(en.localizedString(forKey:"offline",value:nil,table:nil),"100% Offline")
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey:"NSAppTransportSecurity"))
        let dir = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("RentLedger")
        for url in try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) where url.pathExtension=="swift" {
            let code = try String(contentsOf:url,encoding:.utf8)
            XCTAssertFalse(code.contains("URLSession") || code.contains("NWConnection"))
        }
    }
    func test_TC_RL_04_RestoreAndOpening() throws {
        let fixture = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("example.rlbackup")
        let shared = try Book.restore(Data(contentsOf:fixture))
        XCTAssertEqual(shared.units.first?.balance,8500)
        XCTAssertEqual(shared.currency,"AUD")
        let bytes = try sample.backup()
        let restored = try Book.restore(bytes)
        XCTAssertEqual(restored.csv(),sample.csv())
        let a = try JSONDecoder().decode(Book.Archive.self,from:bytes)
        let bad = Book.Archive(version:1,payload:a.payload,sha256:"0")
        XCTAssertThrowsError(try Book.restore(JSONEncoder().encode(bad)))
        let rows = try LegacyCSV.read(csv,Book())
        XCTAssertEqual(rows[0].property,"Maple, West")
        XCTAssertEqual(rows[0].charges.first?.date,"2026-10-02")
        XCTAssertEqual(rows[0].balance,8500)
        XCTAssertEqual(rows[1].credit,25000)
        XCTAssertEqual(Book(units:rows).totals("2026").income,0)
        let mapped = try LegacyCSV.read("Flat,Building,Debt,Day\n12,Pine,85,1/2/2026",Book(),mapping:[1,0,-1,2,3,-1])
        XCTAssertEqual(mapped[0].charges.first?.date,"2026-01-02")
        XCTAssertThrowsError(try LegacyCSV.read("property,unit,balance\nA,B,20",Book()))
    }
    func test_TC_RL_05_ManualFormatsOCRAndPDF() throws {
        var b = sample
        b.format = "DD/MM/YYYY"
        b.currency = "GBP"
        XCTAssertEqual(b.date("2026-12-20"),"20/12/2026")
        XCTAssertEqual(b.money(234567),"£2,345.67")
        XCTAssertEqual(ExpenseReceiptParser.parse("Tax 9.50\nTOTAL $1,234.50"),123450)
        XCTAssertEqual(ExpenseReceiptParser.parse("Gesamt 32,15"),3215)
        XCTAssertNil(ExpenseReceiptParser.parse("Subtotal 12.50"))
        let annual = b.annual("2026",{$0},owners:true)
        var tenant = b.units[0]
        for _ in 0..<24 { tenant.postRent() }
        for rows in [annual,b.statement(tenant,{$0})] {
            let bytes = pdf(rows)
            XCTAssertGreaterThan(bytes.count,500)
            XCTAssertTrue(bytes.starts(with:Data("%PDF".utf8)))
            XCTAssertGreaterThan(try XCTUnwrap(PDFDocument(data:bytes)).pageCount,1)
        }
    }
    func testLocaleParityAndLivePrice() throws {
        XCTAssertEqual(languages.count,10)
        var keys = Set<String>()
        for lang in languages {
            let dir = try XCTUnwrap(Bundle.main.url(forResource:lang,withExtension:"lproj"))
            let bytes = try Data(contentsOf:dir.appendingPathComponent("Localizable.strings"))
            let dict = try XCTUnwrap(PropertyListSerialization.propertyList(from:bytes,format:nil) as? [String:String])
            if keys.isEmpty { keys = Set(dict.keys) }
            XCTAssertEqual(Set(dict.keys),keys)
            XCTAssertTrue(dict.count>=100)
            for v in dict.values {
                XCTAssertFalse(v.isEmpty)
                XCTAssertNil(v.range(of:#"[$€£¥]\s*\d+[.,]\d{2}"#,options:.regularExpression))
            }
            let info = try Data(contentsOf:dir.appendingPathComponent("InfoPlist.strings"))
            let names = try XCTUnwrap(PropertyListSerialization.propertyList(from:info,format:nil) as? [String:String])
            XCTAssertEqual(names["NSFaceIDUsageDescription"],dict["face"])
        }
        let file = URL(fileURLWithPath:#filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("RentLedger/Pages.swift")
        let code = try String(contentsOf:file,encoding:.utf8)
        XCTAssertTrue(code.contains("displayPrice"))
        XCTAssertNil(code.range(of:#"[$€£¥]\s*\d+[.,]\d{2}"#,options:.regularExpression))
    }
}
