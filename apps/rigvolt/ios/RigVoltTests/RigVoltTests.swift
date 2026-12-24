import XCTest
import UIKit
import PDFKit
@testable import RigVolt

final class RigVoltTests: XCTestCase {
    func testRoundTrip() throws {
        let cases: [(Double,String,Double)] = [(12,"8",0.33503027594),(24,"10",0.53311851894),(48,"14",1.34817471616)]
        for (v,g,drop) in cases {
            let r = Run(voltage:v,amps:20,feet:10)
            let result = try XCTUnwrap(r.solution)
            XCTAssertEqual(result.cable.awg,g)
            XCTAssertEqual(result.drop,drop,accuracy:1e-8)
            XCTAssertEqual(result.percent,100 * drop / v,accuracy:1e-8)
            XCTAssertEqual(result.loss,20 * drop,accuracy:1e-8)
            XCTAssertLessThanOrEqual(result.percent,3)
        }
        XCTAssertEqual(Run(amps:20,feet:10,critical:false).solution?.cable.awg,"12")
    }
    func testInsulationMarginAndFuses() throws {
        var r = Run(amps:20,feet:1)
        XCTAssertEqual(r.solution?.cable.awg,"16")
        XCTAssertEqual(r.solution?.limit,25)
        r.extra = true
        XCTAssertEqual(r.solution?.cable.awg,"14")
        r.extra = false; r.marine = false
        XCTAssertEqual(r.solution?.cable.awg,"14")
        r.bundled = true
        XCTAssertEqual(r.factor,0.525,accuracy:1e-9)
        XCTAssertEqual(r.solution?.cable.awg,"8")
        let cases: [(Double,Int,String)] = [(20,25,"Blade"),(30,40,"MRBF"),(110,150,"ANL"),(180,225,"Class-T")]
        for (amps,fuse,kind) in cases {
            let x = try XCTUnwrap(Run(amps:amps,feet:1).solution)
            XCTAssertEqual(x.fuse,fuse)
            XCTAssertEqual(x.type,kind)
            XCTAssertGreaterThanOrEqual(Double(x.fuse),amps * 1.25)
            XCTAssertLessThanOrEqual(Double(x.fuse),x.limit)
        }
        XCTAssertNil(Run(amps:321).solution)
        XCTAssertNil(Run(amps:310,feet:1,extra:true).solution)
        XCTAssertNil(Run(amps:0).solution)
        XCTAssertNil(Run(amps:30,feet:10000).solution)
    }
    func testWinterAndSolar() {
        var rig = Rig(loads:[Load(name:"AC",watts:88,hours:2,ac:true),Load(name:"DC",watts:100,hours:10)])
        XCTAssertEqual(rig.wh,1200,accuracy:1e-8)
        XCTAssertEqual(rig.ah,100,accuracy:1e-8)
        XCTAssertEqual(rig.solar,375)
        XCTAssertEqual(rig.mppt,40)
        XCTAssertEqual(rig.pvMin,36)
        XCTAssertEqual(rig.inverter,200)
        for (i,temp) in [20,0,-10,-20].enumerated() {
            rig.temp = temp
            XCTAssertEqual(rig.capacity,[1,0.9,0.8,0.6][i])
            XCTAssertEqual(rig.bank,[236,262,295,393][i])
            XCTAssertEqual(rig.blocked,temp < 0)
        }
        rig.temp = -1
        XCTAssertEqual(rig.capacity,0.89,accuracy:1e-8)
        XCTAssertTrue(rig.blocked)
        rig.temp = -20
        rig.lithium = false
        XCTAssertFalse(rig.blocked)
        XCTAssertEqual(rig.bank,800)
        rig.charger = 50
        XCTAssertEqual(rig.offset,600)
        XCTAssertEqual(rig.solar,200)
        rig.drive = 3
        XCTAssertEqual(rig.solar,0)
        XCTAssertEqual(rig.runs.count,5)
        XCTAssertNil(rig.runs[0].solution)
        rig.schedule = Array(repeating:Run(),count:3)
        XCTAssertFalse(rig.canSave(false))
        XCTAssertTrue(rig.canSave(true))
    }
    func testSavedCircuitsAreSnapshots() throws {
        var r = Rig()
        let initial = r.runs
        r.schedule = initial
        r.voltage = 48
        XCTAssertEqual(r.runs[0].voltage,96)
        XCTAssertEqual(r.runs[3].amps,initial[3].amps / 4,accuracy:1e-9)
        let restored = try JSONDecoder().decode(Rig.self,from:JSONEncoder().encode(r))
        XCTAssertEqual(restored.schedule[3].voltage,12)
        XCTAssertEqual(restored.schedule[3].amps,initial[3].amps)
        XCTAssertTrue(restored.schedule.allSatisfy { $0.solution != nil })
    }
    @MainActor func testGraphicsAndPDF() async throws {
        XCTAssertNotNil(UIImage(named: "rigvolt_brand"))
        let s = Store()
        let plan = Rig(schedule:Array(repeating:Run(),count:50))
        let image = try XCTUnwrap(specCard(s).cgImage)
        XCTAssertEqual(image.width,1080)
        XCTAssertEqual(image.height,1350)
        let pdf = try XCTUnwrap(PDFDocument(data:wiringPDF(s,plan:plan)))
        XCTAssertGreaterThan(pdf.pageCount,3)
        XCTAssertTrue(pdf.string?.contains("RigVolt") == true)
        XCTAssertTrue(s.report(plan).contains { $0.contains("× 50") })
    }
    func testEveryLocale() throws {
        XCTAssertEqual(Set(languages).count,10)
        var baseline = Set<String>()
        for language in languages {
            let path = try XCTUnwrap(Bundle.main.path(forResource:language,ofType:"lproj"))
            for table in ["Localizable","InfoPlist"] {
                let file = URL(fileURLWithPath:path).appendingPathComponent(table+".strings")
                let data = try Data(contentsOf:file)
                let strings = try XCTUnwrap(PropertyListSerialization.propertyList(from:data,format:nil) as? [String:String])
                XCTAssertTrue(strings.values.allSatisfy { !$0.isEmpty })
                if table == "InfoPlist" {
                    XCTAssertEqual(strings["CFBundleDisplayName"],"RigVolt")
                } else {
                    if language == "en" { baseline = Set(strings.keys); XCTAssertEqual(baseline.count,80) }
                    XCTAssertEqual(Set(strings.keys),baseline,language)
                }
            }
        }
    }
}
