import XCTest
import UIKit
import PDFKit
@testable import DuctSpec

final class DuctSpecTests:XCTestCase {
    let pt = PT.shared
    func testPhaseCurves() throws {
        let b = try XCTUnwrap(pt.at("R-454B",118))
        XCTAssertLessThan(b.bubble,b.dew)
        XCTAssertEqual(b.bubble,42.089,accuracy:0.01)
        XCTAssertEqual(b.dew,44.756,accuracy:0.01)
        XCTAssertEqual(b.glide,2.667,accuracy:0.01)
        let c = try XCTUnwrap(pt.at("R-407C",70))
        XCTAssertEqual(c.glide,10.99,accuracy:0.02)
        XCTAssertNotEqual(b.glide,pt.at("R-454B",50)?.glide ?? 0)
        XCTAssertNil(pt.at("R-454B",600))
        XCTAssertNil(pt.at("R-32",.nan))
        XCTAssertNil(pt.pressure("R-22",300,dew:true))
    }
    func testPTAccuracyAndInversion() throws {
        let anchors = [113.3,120.95,118.79,68.55,35.05,86.90,80.24]
        for (index,f) in fluids.enumerated() {
            let p = try XCTUnwrap(pt.pressure(f,40,dew:false))
            XCTAssertEqual(p,anchors[index],accuracy:0.03)
            for dew in [false,true] {
                for x in [-20.0,12.4,40.0,85.2,130.0] {
                    let sea = try XCTUnwrap(pt.pressure(f,x,dew:dew))
                    let local = try XCTUnwrap(pt.pressure(f,x,dew:dew,ft:5000))
                    XCTAssertEqual(local-sea,2.47,accuracy:0.03)
                    let sat = try XCTUnwrap(pt.at(f,local,ft:5000))
                    XCTAssertEqual(dew ? sat.dew : sat.bubble,x,accuracy:0.0001)
                    XCTAssertGreaterThanOrEqual(sat.glide,0)
                }
            }
        }
        XCTAssertEqual(try XCTUnwrap(pt.at("R-410A",118.36)).dew,40,accuracy:0.02)
        XCTAssertEqual(try XCTUnwrap(pt.at("R-32",120.95)).bubble,40,accuracy:0.02)
    }
    func testChargeAndAir() throws {
        var v = defaults
        let c = try XCTUnwrap(Charge.solve(pt,fluids[0],v,false,0))
        XCTAssertEqual(c.sh,12.2444,accuracy:0.001)
        XCTAssertEqual(c.sc,10,accuracy:0.001)
        XCTAssertEqual(c.zone,"optimal")
        v["liquid"] = 97
        XCTAssertEqual(Charge.solve(pt,fluids[0],v,false,0)?.zone,"under")
        v["suction"] = 49
        let fixed = try XCTUnwrap(Charge.solve(pt,fluids[0],v,true,0))
        XCTAssertEqual(fixed.shTarget,13)
        XCTAssertEqual(fixed.zone,"over")
        XCTAssertTrue(try XCTUnwrap(Air(v)).passes)
        v["flow"] = 800
        XCTAssertFalse(try XCTUnwrap(Air(v)).passes)
        XCTAssertEqual(scale("air",1).base(10),18,accuracy:0.00001)
        XCTAssertEqual(scale("supply",1).base(0),32,accuracy:0.00001)
    }
    func testHuebscherAndReverse() throws {
        XCTAssertEqual(Duct.equivalent(20,10),15.23375,accuracy:0.0001)
        var v = defaults
        let d = try XCTUnwrap(Duct.solve(v,"size",false,false))
        XCTAssertEqual(d.diameter,15.42446,accuracy:0.0001)
        XCTAssertEqual(d.width/d.height,2,accuracy:0.0001)
        XCTAssertGreaterThan(try XCTUnwrap(Duct.solve(v,"size",true,false)).diameter,d.diameter)
        v["diameter"] = d.diameter; v["width"] = d.width; v["height"] = d.height
        for mode in ["round","rect"] {
            let rev = try XCTUnwrap(Duct.solve(v,mode,false,true))
            XCTAssertEqual(rev.friction,0.08,accuracy:0.000001)
            XCTAssertTrue(rev.noisy)
        }
        XCTAssertEqual(try XCTUnwrap(Duct.solve(defaults,"rect",false,false)).speed,864,accuracy:0.01)
        v["flow"] = 0
        XCTAssertNil(Duct.solve(v,"size",false,false))
    }
    func testAssetsAndExport() throws {
        XCTAssertNotNil(UIImage(named: "ductspec_brand"))
        let job = Job(name:"Test",model:"A",address:"PRIVATE",notes:"Note",fluid:"R-32",verdict:"pass",material:"metal",readings:defaults)
        let lines = job.lines(0,false,{ $0 })
        XCTAssertFalse(lines.contains(job.address))
        XCTAssertFalse(Export.csv(job,0,false,{ $0 }).contains(job.address))
        XCTAssertTrue(Export.csv(job,0,true,{ $0 }).contains(job.address))
        let pdf = try XCTUnwrap(PDFDocument(data:Export.pdf(lines+Array(repeating:"test",count:60))))
        XCTAssertGreaterThan(pdf.pageCount,1)
        XCTAssertTrue(pdf.string?.contains("Test") == true)
        let image = try XCTUnwrap(Export.card(job,0,false,{ $0 }).cgImage)
        XCTAssertEqual(image.width,1080)
        XCTAssertEqual(image.height,1350)
    }
    func testAllTranslations() throws {
        XCTAssertEqual(Set(languages).count,10)
        let re = try NSRegularExpression(pattern:#"%(?:\d+\$)?[-+0-9.]*[a-zA-Z@%]"#)
        func formats(_ s:String) -> [String] {
            re.matches(in:s,range:NSRange(s.startIndex...,in:s)).map { (s as NSString).substring(with:$0.range) }.sorted()
        }
        for file in ["Localizable","InfoPlist"] {
            func read(_ lang:String) throws -> [String:String] {
                let url = try XCTUnwrap(Bundle.main.resourceURL).appendingPathComponent(lang+".lproj/"+file+".strings")
                return try XCTUnwrap(try PropertyListSerialization.propertyList(from:Data(contentsOf:url),format:nil) as? [String:String])
            }
            let base = try read("en")
            XCTAssertFalse(base.isEmpty)
            for lang in languages {
                let strings = try read(lang)
                XCTAssertEqual(Set(base.keys),Set(strings.keys),lang)
                for (k,v) in base {
                    let translated = try XCTUnwrap(strings[k])
                    XCTAssertFalse(translated.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,lang+k)
                    XCTAssertEqual(formats(v),formats(translated),lang+k)
                }
            }
        }
    }
}
