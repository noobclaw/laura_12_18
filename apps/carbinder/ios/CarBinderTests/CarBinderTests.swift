import XCTest
import PDFKit
@testable import CarBinder

final class CarBinderTests: XCTestCase {
    // TC-CB-01
    func testImmutableDatesAndPortableArchive() throws {
        let url = try XCTUnwrap(Bundle(for:Self.self).url(forResource:"portable",withExtension:"cbbackup"))
        var data = try Data(contentsOf:url)
        let original = NSTimeZone.default
        defer { NSTimeZone.default = original }
        for zone in ["Pacific/Kiritimati","Pacific/Honolulu","America/Los_Angeles"] {
            NSTimeZone.default = try XCTUnwrap(TimeZone(identifier:zone))
            let book = try Archive.decode(data)
            XCTAssertEqual(book.cars[0].entries[0].date,"2024-02-29")
            XCTAssertEqual(try Archive.decode(Archive.encode(book)),book)
        }
        data[70] ^= 1
        XCTAssertThrowsError(try Archive.decode(data))
        var vehicle = Vehicle("Café 🚗",10)
        vehicle.log(Entry(date:"2024-02-29",title:"整備",shop:"A, B",meter:20,cost:6.75,fuel:0,photo:"YWJj"))
        let withPhoto = Book(cars:[vehicle])
        XCTAssertEqual(try Archive.decode(Archive.encode(withPhoto)),withPhoto)
        XCTAssertNotNil(ISO.parse("1950-01-01"))
        for value in ["1949-12-31","2021-02-29","2024-04-31","2025-13-01","2024-2-01"] {
            XCTAssertNil(ISO.parse(value))
        }
        var batch = try CSV.read("Date,Cost\n1900-01-01,12\n0001-01-01,8",nil)
        XCTAssertTrue(batch.rows.allSatisfy(\.broken))
        batch.repair("2025-01-01")
        XCTAssertTrue(batch.rows.allSatisfy { $0.item.valid })
    }
    // TC-CB-02
    func testIndependentUnits() {
        XCTAssertEqual(economy(300,30,0,2,1),45.4609,accuracy:1e-8)
        XCTAssertEqual(economy(300,10,0,0,0),30,accuracy:1e-8)
        XCTAssertEqual(economy(400,30,1,2,2),7.5,accuracy:1e-8)
        XCTAssertEqual(economy(200,20,1,2,3),10,accuracy:1e-8)
        XCTAssertEqual(economy(10,25,2,2,0),2.5,accuracy:1e-8)
        let demo = Vehicle.example()
        XCTAssertEqual(demo.average.fmt(),"41.4")
        XCTAssertEqual(demo.rules[0].due-demo.meter,450)
        XCTAssertEqual(demo.rules[0].days(),18)
    }
    // TC-CB-03
    func testDualTriggers() {
        let r = Rule(kind:0,due:100,date:"2025-02-01",span:50,months:1)
        XCTAssertEqual(r.state(101,"2024-10-01"),2)
        XCTAssertEqual(r.state(9,"2025-02-02"),2)
        XCTAssertEqual(r.state(96,"2024-10-01"),1)
        var v = Vehicle("Boat",90,d:2)
        v.rules[0] = r
        v.log(Entry(date:"2025-01-31",title:"Oil",shop:"Auto",meter:102,cost:60,fuel:0),completion:0)
        XCTAssertEqual(v.rules[0].due,152)
        XCTAssertEqual(v.rules[0].date,"2025-02-28")
        XCTAssertEqual(v.total,60)
    }
    // TC-CB-04
    func testReceiptAndPdf() throws {
        let receipt = Receipt(sample)
        XCTAssertEqual(receipt.shop,"Summit Auto")
        XCTAssertEqual(receipt.date,"2025-04-27")
        XCTAssertEqual(receipt.cost,"86.50")
        XCTAssertEqual(receipt.meter,"47182")
        var v = Vehicle("Test",10)
        for _ in 1...70 {
            v.log(Entry(date:"2024-02-29",title:"Oil",shop:"Summit",meter:110,cost:25,fuel:0,photo:"YWJj"))
        }
        XCTAssertEqual(v.per,17.5,accuracy:1e-10)
        let art = Artwork(t:Strings(0))
        let data = art.pdf(v)
        XCTAssertFalse(data.isEmpty)
        XCTAssertTrue(data.starts(with:Data("%PDF-1.4".utf8)))
        XCTAssertGreaterThan(try XCTUnwrap(PDFDocument(data:data)).pageCount,3)
        XCTAssertTrue(art.layout(v).flatMap { $0 }.contains { $0.contains("#70") })
        XCTAssertEqual(art.card(v,true).cgImage?.width,1080)
        XCTAssertEqual(art.card(v,true).cgImage?.height,1350)
    }
    // TC-CB-05
    func testMigrationAndQuota() throws {
        let f = try CSV.read("Fuelup Date,Odometer,Gallons,Price per Gallon\n05/01/2024,900,10,3.5",nil)
        XCTAssertEqual(f.source,"Fuelly")
        XCTAssertEqual(f.rows[0].item.cost,35)
        var v = try CSV.read("Vehicle,Service Date,Service Type,Shop,Cost\nA,1-1-1900,Oil,\"A, B\",55",nil)
        XCTAssertEqual(v.source,"Vehicle Maintenance Tracker")
        XCTAssertTrue(v.rows[0].broken)
        v.repair("2024-01-01")
        let book = try v.merge(Book(cars:[]))
        XCTAssertEqual(try CSV.read(CSV.export(book),nil).rows[0].item.shop,"A, B")
        XCTAssertTrue(allowed(false,1,rows:20))
        XCTAssertFalse(allowed(false,2))
        XCTAssertFalse(allowed(false,1,rows:21))
        XCTAssertFalse(allowed(false,1,rows:2,imports:2))
        XCTAssertTrue(allowed(true,5,rows:200,imports:4))
        let bulk = Book(cars:(1...3).map { i in var car = Vehicle.example(); car.name = String(i); return car })
        XCTAssertEqual(try CSV.read(CSV.export(bulk),nil).rows.count,27)
    }
}
