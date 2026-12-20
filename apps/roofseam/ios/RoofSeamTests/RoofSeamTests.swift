import XCTest
import UIKit
import PDFKit
@testable import RoofSeam

final class RoofSeamTests: XCTestCase {
    func testPitchAndTilt() {
        XCTAssertEqual(Pitch(0).rise,1)
        XCTAssertEqual(Pitch(25).rise,24)
        XCTAssertEqual(Pitch(12).angle,45,accuracy:1e-10)
        XCTAssertEqual(Pitch(6).slope,sqrt(1.25),accuracy:1e-10)
        XCTAssertEqual(Pitch(6).hip,1.5,accuracy:1e-10)
        XCTAssertEqual(Pitch(24).hip,sqrt(6),accuracy:1e-10)
        XCTAssertEqual(Pitch.sensor(-1/sqrt(1.25)),6,accuracy:1e-8)
    }
    func testSetB() {
        let p = Plane()
        XCTAssertEqual(p.count,12)
        let expected = [18,34,50,66,82,82,82,82,66,50,34,18]
        for (i,c) in p.cuts.enumerated() {
            XCTAssertEqual(c.number,i+1)
            XCTAssertEqual(c.length,Double(expected[i]),accuracy:1e-8)
            XCTAssertEqual(c.tapered,i != 5 && i != 6)
        }
        XCTAssertEqual(p.coil*12,664,accuracy:1e-8)
        XCTAssertEqual(p.clips,46)
        XCTAssertEqual(Job().quote().quantities["screws"],92)
        XCTAssertEqual(p.trim["drip"],16)
        XCTAssertEqual(p.area,112*80.0/144,accuracy:1e-8)
    }
    func testCutsAndTrim() {
        for w in widths {
            for kind in kinds {
                let p = Plane(kind:kind,width:163,coverage:w,hem:false)
                XCTAssertEqual(p.cuts.reduce(0.0) { $0+$1.right-$1.left },163,accuracy:1e-7)
                for (l,r) in zip(p.cuts,p.cuts.reversed()) {
                    XCTAssertEqual(l.length,r.length,accuracy:1e-8)
                    XCTAssertEqual(l.start,r.end,accuracy:1e-8)
                    XCTAssertGreaterThan(l.length,0)
                }
            }
        }
        let v = Plane(kind:"valley",width:160)
        XCTAssertEqual(v.cut(0).length,82,accuracy:1e-8)
        XCTAssertEqual(v.cut(4).length,18,accuracy:1e-8)
        XCTAssertEqual(v.trim["flashing"] ?? 0,160*sqrt(2)/12,accuracy:1e-7)
        XCTAssertEqual(Plane(width:10).clips,0)
        XCTAssertFalse(Plane(width:0).valid)
        let equal = Plane(inset:0)
        XCTAssertEqual(hypot(equal.span,equal.height),equal.run*equal.pitch.hip,accuracy:1e-8)
        XCTAssertEqual(Plane(inset:64).cut(0).length,22,accuracy:1e-8)
    }
    func testShingleWasteAndRevision() throws {
        let p = Plane(kind:"gable",width:360,run:360/Pitch(6).slope)
        var job = Job(planes:[p],metal:false)
        let first = job.quote()
        XCTAssertEqual(first.waste,10)
        XCTAssertEqual(first.quantities["bundles"],30)
        XCTAssertEqual(first.quantities["underlay"],1)
        XCTAssertEqual(first.quantities["shield"],5)
        job.revisions.append(first)
        job.customWaste = 15
        let second = job.quote()
        XCTAssertEqual(second.number,2)
        XCTAssertEqual(second.quantities["bundles"],32)
        XCTAssertEqual(second.quantities["underlay"],2)
        XCTAssertEqual(second.quantities["shield"],6)
        XCTAssertEqual(second.delta(first,"bundles"),2)
        job.rates["labor"] = 160
        XCTAssertEqual(job.quote().total-second.total,9000)
        XCTAssertEqual(first.rates["labor"],150)
        job.metal = true
        job.planes.append(Plane(kind:"shed",building:2,gauge:"aluminum"))
        XCTAssertEqual(job.quote().delta(first,"bundles"),-30)
        XCTAssertGreaterThan(job.quote().delta(first,"aluminum"),0)
        let restored = try JSONDecoder().decode(Job.self,from:JSONEncoder().encode(job)).validated()
        XCTAssertEqual(restored.revisions.first?.total,first.total)
        XCTAssertEqual(restored.quote().total,job.quote().total)
    }
    func testBrandAndExport() throws {
        XCTAssertNotNil(UIImage(named: "roofseam_brand"))
        let q = Job().quote()
        let image = Output.render(q,false,{ $0 },false)
        XCTAssertEqual(image.cgImage?.width,1080)
        XCTAssertEqual(image.cgImage?.height,1350)
        let data = Output.document(q,true,{ $0 })
        let pdf = try XCTUnwrap(PDFDocument(data:data))
        XCTAssertEqual(pdf.pageCount,1)
        let next = Job(metal:false,revisions:[q]).quote()
        let update = Output.document(next,false,{ $0 },q)
        XCTAssertEqual(PDFDocument(data:update)?.pageCount,2)
        XCTAssertEqual(pdf.page(at:0)?.bounds(for:.mediaBox).size,CGSize(width:540,height:675))
    }
    func testAllLanguages() throws {
        func table(_ lang:String,_ name:String) throws -> [String:String] {
            let url = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent(lang+".lproj/"+name+".strings")
            return try XCTUnwrap(NSDictionary(contentsOf:url) as? [String:String])
        }
        XCTAssertEqual(Set(languages).count,10)
        for name in ["Localizable","InfoPlist"] {
            let base = try table("en",name)
            XCTAssertEqual(base.count,name == "Localizable" ? 93 : 2)
            for lang in languages {
                let values = try table(lang,name)
                XCTAssertEqual(Set(values.keys),Set(base.keys),lang)
                XCTAssertTrue(values.values.allSatisfy { !$0.isEmpty })
            }
        }
    }
}
