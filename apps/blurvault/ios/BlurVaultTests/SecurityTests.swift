import XCTest
import UIKit
import PDFKit
import ImageIO
@testable import BlurVault

final class SecurityTests:XCTestCase {
    func testAssets() {
        XCTAssertNotNil(UIImage(named: "blurvault_brand"))
        XCTAssertNotNil(UIImage(named: "blurvault_sample"))
        XCTAssertNotNil(Bundle.main.url(forResource:"Invoice_0482",withExtension:"pdf"))
    }

    func testIrreversibleMultiPageRedaction() throws {
        let size = CGRect(x:0,y:0,width:320,height:420)
        let source = UIGraphicsPDFRenderer(bounds:size).pdfData { ctx in
            for i in 1...3 {
                ctx.beginPage()
                ("Private 000-12-3456 page \(i)" as NSString).draw(at:CGPoint(x:30,y:65),withAttributes:[.font:UIFont.systemFont(ofSize:15)])
            }
        }
        let original = try XCTUnwrap(PDFDocument(data:source))
        XCTAssertEqual(original.pageCount,3)
        let mask = Area(CGRect(x:0.04,y:0.11,width:0.9,height:0.15))
        for i in 0..<3 {
            XCTAssertTrue(original.page(at:i)?.string?.contains("Private") == true)
        }
        let output = try Engine.flatten(source,boxes:[0:[mask],1:[mask],2:[mask]],style:0,power:0.5,dpi:150)
        let pdf = try XCTUnwrap(PDFKit.PDFDocument(data:output))
        XCTAssertEqual(pdf.pageCount,3)
        for i in 0..<3 {
            let page = try XCTUnwrap(pdf.page(at:i))
            let extractedText = page.string ?? ""
            XCTAssertTrue(extractedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            let pageImage = try Engine.raster(page,dpi:72)
            let crop = try XCTUnwrap(pageImage.cgImage?.cropping(to:CGRect(x:100,y:74,width:1,height:1)))
            var pixel = [UInt8](repeating:255,count:4)
            pixel.withUnsafeMutableBytes { buffer in
                let ctx = CGContext(data:buffer.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,
                                    space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)
                ctx?.draw(crop,in:CGRect(x:0,y:0,width:1,height:1))
            }
            XCTAssertTrue(pixel.prefix(3).allSatisfy { $0 < 10 })
        }
    }

    func testScrubbedJPEGHasNoGPSOrExif() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource:"Demo",withExtension:"jpg"))
        let original = try Data(contentsOf:url)
        let before = try Engine.metadata(original)
        XCTAssertNotNil(before["{GPS} Latitude"])
        XCTAssertNotNil(before["{TIFF} Model"])
        XCTAssertNotNil(before["{Exif} DateTimeOriginal"])
        let image = try Engine.photo(original,limit:nil)
        let pixels = try Engine.burn(image,boxes:[],style:0,power:0.5)
        for png in [false,true] {
            let clean = try Engine.encode(pixels,png:png)
            let source = try XCTUnwrap(CGImageSourceCreateWithData(clean as CFData,nil))
            let properties = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [String:Any])
            for group in [kCGImagePropertyGPSDictionary,kCGImagePropertyExifDictionary,kCGImagePropertyTIFFDictionary,kCGImagePropertyIPTCDictionary] {
                XCTAssertNil(properties[group as String])
            }
            XCTAssertTrue(try Engine.metadata(clean).isEmpty)
        }
    }
}
