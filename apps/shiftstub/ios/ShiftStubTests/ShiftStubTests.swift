import XCTest
import PDFKit
import UIKit
@testable import ShiftStub

final class ShiftStubTests:XCTestCase {
    let la = TimeZone(identifier:"America/Los_Angeles")!
    var sample:Ledger { Ledger.sample(Date(timeIntervalSince1970:1797796800),zone:la) }

    // TC-SS-01
    func testFreeBoundaryAndHistory() {
        var b = sample
        XCTAssertFalse(b.canAdd(false))
        XCTAssertTrue(b.canAdd(true))
        XCTAssertEqual(b.entries().total.hours,40)
        XCTAssertEqual(b.entries().total.gross,1128,accuracy:0.01)
        XCTAssertEqual(b.entries().total.net,924.96,accuracy:0.01)
        let j = Job(name:"Third")
        b.jobs.append(j)
        b.punchIn(j.id,1700000000)
        b.clearDemo()
        b.punchOut(1700003600)
        XCTAssertEqual(b.shifts.count,1)
        XCTAssertTrue(b.canAdd(false))
    }
    // TC-SS-02
    func testWallClockAndVerifiedBackup() throws {
        var b = sample
        b.punchIn(b.jobs[0].id,1700000000)
        let bytes = try b.backup()
        var restored = try Ledger.restore(bytes)
        XCTAssertEqual(restored,b)
        XCTAssertEqual(restored.elapsed(1700030600)/60,510)
        XCTAssertEqual(restored.elapsed(1699999999),0)
        restored.punchOut(1700030600)
        XCTAssertEqual(restored.shifts.last?.start,1700000000)
        var archive = try XCTUnwrap(JSONSerialization.jsonObject(with:bytes) as? [String:Any])
        archive["sha256"] = "bad"
        let corrupt = try JSONSerialization.data(withJSONObject:archive)
        XCTAssertThrowsError(try Ledger.restore(corrupt))
    }
    // TC-SS-03
    func testAllJobsAndPDF() throws {
        let jobs = (0..<40).map { Job(name:"Store, \"#\($0)\"",rate:20) }
        let b = Ledger(jobs:jobs,shifts:jobs.map { Shift(job:$0.id,start:1700000000,end:1700003600,tips:2) })
        let csv = b.csv()
        let data = try parseCSV(csv)
        XCTAssertEqual(data.count,42)
        XCTAssertTrue(data.allSatisfy { $0.count == 20 })
        XCTAssertEqual(data[40][0],jobs[39].name)
        XCTAssertEqual(data[41][7],"40.00")
        XCTAssertEqual(data[41][6],"80.00")
        XCTAssertEqual(data[41][12],"880.00")
        XCTAssertEqual(data[41][14],"721.60")
        let imp = try Importer(csv)
        XCTAssertEqual(try imp.merge(Ledger(),imp.suggested).jobs.count,40)
        let d = Display(book:b,lang:"en",t:{ $0 })
        let bytes = d.pdf(b.entries(),"2026")
        XCTAssertTrue(bytes.starts(with:Data("%PDF-".utf8)))
        XCTAssertEqual(PDFDocument(data:bytes)?.pageCount,3)
        let image = try XCTUnwrap(UIImage(data:d.card(b.entries().total,"2026",true)))
        XCTAssertEqual(image.cgImage?.width,1080)
        XCTAssertEqual(image.cgImage?.height,1350)
    }
    // TC-SS-04
    func testOvernightFlatOTWeekendAndCustomWeek() {
        let j = Job(name:"Night",threshold:7,flat:40,night:2.5,weekend:4)
        var b = Ledger(jobs:[j],zoneName:la.identifier,first:6)
        let c = b.cal
        let friday = c.date(from:DateComponents(year:2026,month:12,day:18))!
        let sat = c.plus(friday,1)
        b.shifts = [Shift(job:j.id,start:c.at(friday,1140),end:c.at(sat,210),pause:j.pause,tips:10)]
        let e = b.entries()[0]
        XCTAssertEqual(e.pay.regular,7)
        XCTAssertEqual(e.pay.overtime,1)
        XCTAssertEqual(e.pay.night,5)
        XCTAssertEqual(e.pay.weekend,3.5)
        XCTAssertEqual(e.pay.gross,244.5,accuracy:0.01)
        XCTAssertEqual(e.pay.net,200.49,accuracy:0.01)
        XCTAssertTrue(e.blocks.contains { $0.start == sat.epoch })
        XCTAssertEqual(b.period(friday),c.plus(friday,-6)..<sat)
        b.cycle = 1
        let bi = b.period(friday)
        XCTAssertEqual(c.plus(bi.lowerBound,14),bi.upperBound)
        b.cycle = 2
        XCTAssertEqual(b.period(friday).lowerBound,c.plus(friday,-2))
        b.cycle = 3
        XCTAssertEqual(b.period(friday).upperBound,c.plus(friday,14))
        let dst = c.date(from:DateComponents(year:2026,month:3,day:7))!
        b.shifts = [Shift(job:j.id,start:c.at(dst,1020),end:c.at(c.plus(dst,1),360))]
        XCTAssertEqual(b.entries()[0].pay.hours,12)
        let fall = c.date(from:DateComponents(year:2026,month:10,day:31))!
        b.shifts = [Shift(job:j.id,start:c.at(fall,1020),end:c.at(c.plus(fall,1),360))]
        let repeated = b.entries()[0].pay
        XCTAssertEqual(repeated.hours,14)
        XCTAssertEqual(repeated.night,9)
        b.shifts = [Shift(job:j.id,start:c.at(friday,1020),end:c.at(sat,360))]
        XCTAssertEqual(b.entries()[0].pay.hours,13)
        b.shifts = [e.shift,Shift(job:j.id,start:c.at(friday,540),end:c.at(friday,660))]
        XCTAssertEqual(b.entries().total.overtime,3)
    }
    // TC-SS-05
    func testForecastAndLegacyImport() throws {
        let imp = try Importer("Project,Work date,In,Out,Break,Tip,Rate\r\nA,2026-12-18,19:00,03:30,30,5,24")
        var b = try imp.merge(Ledger(zoneName:la.identifier),imp.suggested)
        XCTAssertEqual(try imp.merge(b,imp.suggested).shifts.count,1)
        let original = b.shifts[0]
        var x = b.duplicate(original)
        XCTAssertEqual(original.start+86400,x.start)
        XCTAssertEqual(x.pause,30)
        x.planned = true
        b.shifts.append(x)
        XCTAssertEqual(b.entries().total.gross,197)
        XCTAssertEqual(b.entries(true).total.gross,394)
    }
    func testTenLanguagesAndLivePrice() throws {
        let root = try XCTUnwrap(Bundle.main.resourceURL)
        let price = #"[$€£¥]\s*\d|\d+[.,]\d{2}\s*(USD|EUR|GBP)"#
        XCTAssertNotNil(UIImage(named:"shiftstub_brand"))
        XCTAssertEqual(purchaseCaption("Pro","STORE_VALUE","Fallback"),"Pro · STORE_VALUE")
        XCTAssertEqual(purchaseCaption("Pro",nil,"Fallback"),"Pro · Fallback")
        var keys = Set<String>()
        XCTAssertEqual(languages.count,10)
        for lang in languages {
            let path = root.appending(path:lang+".lproj/Localizable.strings")
            let contents = try Data(contentsOf:path)
            let plist = try PropertyListSerialization.propertyList(from:contents,format:nil)
            let strings = try XCTUnwrap(plist as? [String:String])
            if keys.isEmpty { keys = Set(strings.keys) }
            XCTAssertGreaterThan(keys.count,80)
            XCTAssertEqual(keys,Set(strings.keys))
            let unavailable = purchaseCaption(strings["unlock"]!,nil,strings["price"]!)
            XCTAssertNil(unavailable.range(of:price,options:.regularExpression))
            for value in strings.values {
                XCTAssertFalse(value.isEmpty)
                XCTAssertNil(value.range(of:price,options:.regularExpression))
            }
        }
    }
}
