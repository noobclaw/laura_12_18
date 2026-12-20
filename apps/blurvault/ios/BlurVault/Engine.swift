import UIKit
import PDFKit
import Vision
import ImageIO
import CoreImage
import UniformTypeIdentifiers

struct Area: Equatable {
    var rect: CGRect
    var active = true
    init(_ rect: CGRect) {
        self.rect = rect.standardized.intersection(CGRect(x: 0,y: 0,width: 1,height: 1))
    }
    static let invoice = [Area(CGRect(x:0.062,y:0.31,width:0.358,height:0.057)),
                          Area(CGRect(x:0.062,y:0.437,width:0.473,height:0.061))]
    static let photo = [Area(CGRect(x:0.335,y:0.435,width:0.33,height:0.135)),
                        Area(CGRect(x:0.08,y:0.80,width:0.48,height:0.065)),
                        Area(CGRect(x:0.08,y:0.87,width:0.33,height:0.062))]
    func pixels(_ size: CGSize) -> CGRect {
        rect.applying(CGAffineTransform(scaleX:size.width,y:size.height)).integral
            .intersection(CGRect(origin:.zero,size:size))
    }
}

enum Engine {
    enum Failure: Error { case invalid, verification }
    static let ci = CIContext(options:[.cacheIntermediates:false])
    static func renderer(_ size: CGSize) throws -> UIGraphicsImageRenderer {
        guard size.width >= 1, size.height >= 1, size.width*size.height <= 48_000_000,
              max(size.width,size.height) < 32768 else { throw Failure.invalid }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size:size,format:format)
    }

    static func metadata(_ data: Data) throws -> [String:String] {
        guard let src = CGImageSourceCreateWithData(data as CFData,nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any] else { throw Failure.invalid }
        var result = [String:String]()
        for group in ["{GPS}","{TIFF}","{Exif}","{ExifAux}","{IPTC}","{MakerApple}","{DNG}","{8BIM}"] {
            guard let fields = props[group] as? [String:Any] else { continue }
            for (key,value) in fields {
                result[group + " " + key] = String(String(describing:value).prefix(240))
            }
        }
        return result
    }

    static func photo(_ data:Data,limit:Int?) throws -> UIImage {
        guard let src = CGImageSourceCreateWithData(data as CFData,nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [String:Any],
              let w = props[kCGImagePropertyPixelWidth as String] as? Int,
              let h = props[kCGImagePropertyPixelHeight as String] as? Int,
              w>0, h>0, limit != nil || Double(w)*Double(h)<=48_000_000 else { throw Failure.invalid }
        let options:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,
            kCGImageSourceThumbnailMaxPixelSize:min(limit ?? max(w,h),max(w,h))]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src,0,options as CFDictionary) else { throw Failure.invalid }
        return UIImage(cgImage:cg)
    }

    // Start with a new opaque surface so no alpha, source properties or auxiliary images survive.
    static func burn(_ input:UIImage,boxes:[Area],style:Int,power:CGFloat) throws -> UIImage {
        let size = input.size
        let full = CGRect(origin:.zero,size:size)
        let surface = try renderer(size)
        let masks = boxes.filter(\.active).map { $0.pixels(size) }
        guard masks.allSatisfy({ !$0.isEmpty }) else { throw Failure.invalid }
        var bitmap = surface.image { ctx in
            UIColor.white.setFill()
            ctx.fill(full)
            input.draw(in:full)
            if style == 0 {
                UIColor.black.setFill()
                for rect in masks { ctx.fill(rect) }
            }
        }
        if style == 0 { return bitmap }
        for rect in masks {
            var patch:CGImage?
            if style != 0 {
                guard let crop = bitmap.cgImage?.cropping(to:rect) else { throw Failure.invalid }
                let source = CIImage(cgImage:crop)
                let unit = max(2,max(size.width,size.height)*(0.01+0.06*power))
                let filtered = style == 1
                    ? source.clampedToExtent().applyingFilter("CIPixellate",parameters:[kCIInputScaleKey:unit])
                    : source.clampedToExtent().applyingFilter("CIGaussianBlur",parameters:[kCIInputRadiusKey:unit/2])
                patch = ci.createCGImage(filtered,from:source.extent)
                guard patch != nil else { throw Failure.invalid }
            }
            bitmap = autoreleasepool {
                surface.image { ctx in
                    bitmap.draw(in:full)
                    UIColor.black.setFill()
                    ctx.fill(rect)
                    if let patch { UIImage(cgImage:patch).draw(in:rect) }
                    if style == 3 {
                        UIColor(white:0.96,alpha:0.6).setFill()
                        ctx.cgContext.fill(rect)
                    }
                }
            }
        }
        return bitmap
    }

    static func encode(_ bitmap:UIImage,png:Bool = false) throws -> Data {
        let out = NSMutableData()
        let type = png ? UTType.png : .jpeg
        guard let cg = bitmap.cgImage,
              let dest = CGImageDestinationCreateWithData(out,type.identifier as CFString,1,nil) else { throw Failure.invalid }
        CGImageDestinationAddImage(dest,cg,[kCGImageDestinationLossyCompressionQuality:0.95] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw Failure.invalid }
        var data = out as Data
        // ImageIO may synthesize an APP1 Exif block even for a fresh bitmap.
        if !png {
            var i = 2
            while i+4 <= data.count && data[i]==255 && data[i+1] != 0xda {
                let end = i+2+Int(data[i+2])*256+Int(data[i+3])
                guard end >= i+4, end <= data.count else { throw Failure.invalid }
                if [0xe1,0xed,0xfe].contains(data[i+1]) { data.removeSubrange(i..<end) }
                else { i = end }
            }
        }
        guard try metadata(data).isEmpty else { throw Failure.verification }
        return data
    }

    static func pageSize(_ page:PDFPage) throws -> CGSize {
        guard let ref = page.pageRef else { throw Failure.invalid }
        let s = ref.getBoxRect(.mediaBox).size
        guard s.width>0,s.height>0,s.width<16000,s.height<16000 else { throw Failure.invalid }
        return ref.rotationAngle % 180 == 0 ? s : CGSize(width:s.height,height:s.width)
    }
    static func raster(_ page:PDFPage,dpi:CGFloat) throws -> UIImage {
        let size = try pageSize(page)
        let pixels = CGSize(width:ceil(size.width*dpi/72),height:ceil(size.height*dpi/72))
        let bounds = CGRect(origin:.zero,size:pixels)
        guard let ref = page.pageRef else { throw Failure.invalid }
        return try renderer(pixels).image { ctx in
            UIColor.white.setFill()
            ctx.fill(bounds)
            let g = ctx.cgContext
            g.translateBy(x:0,y:pixels.height)
            g.scaleBy(x:1,y:-1)
            g.concatenate(ref.getDrawingTransform(.mediaBox,rect:bounds,rotate:0,preserveAspectRatio:false))
            g.drawPDFPage(ref)
        }
    }
    static func flatten(_ data:Data,boxes:[Int:[Area]],style:Int,power:CGFloat,dpi:Int) throws -> Data {
        guard [150,200].contains(dpi), [0,1].contains(style),
              let pdf = PDFDocument(data:data), !pdf.isLocked, pdf.pageCount>0 else { throw Failure.invalid }
        let writer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792))
        var failure:Error?
        let result = writer.pdfData { context in
            for index in 0..<pdf.pageCount {
                do {
                    try autoreleasepool {
                        guard let page = pdf.page(at:index) else { throw Failure.invalid }
                        let bounds = CGRect(origin:.zero,size:try pageSize(page))
                        let image = try raster(page,dpi:CGFloat(dpi))
                        let final = try burn(image,boxes:boxes[index] ?? [],style:style,power:power)
                        context.beginPage(withBounds:bounds,pageInfo:[:])
                        final.draw(in:bounds)
                    }
                } catch { failure = error; break }
            }
        }
        if let failure { throw failure }
        guard let check = PDFDocument(data:result), check.pageCount == pdf.pageCount else { throw Failure.verification }
        for i in 0..<check.pageCount {
            guard let p = check.page(at:i), (p.string ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
            else { throw Failure.verification }
        }
        return result
    }

    static let pii = #"(?i)[\w.+-]+@[\w.-]+\.\w{2,}|\b\d{3}-\d{2}-\d{4}\b|\+?\d[\d ().-]{6,}\d|\b[a-z]{2,4}[- ]?\d{3,5}\b|(?:ID|SSN|Account)\s*#?\s*[\w-]{4,}"#
    static func scan(_ image:UIImage,keyword:String = "") throws -> [Area] {
        guard let cg = image.cgImage else { throw Failure.invalid }
        let faces = VNDetectFaceRectanglesRequest()
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .accurate
        text.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage:cg,options:[:]).perform([faces,text])
        var rects = keyword.isEmpty ? (faces.results ?? []).map(\.boundingBox) : []
        for observation in text.results ?? [] {
            guard let line = observation.topCandidates(1).first?.string else { continue }
            if keyword.isEmpty ? line.range(of:pii,options:.regularExpression) != nil : line.localizedCaseInsensitiveContains(keyword) {
                rects.append(observation.boundingBox)
            }
        }
        return rects.map { Area(CGRect(x:$0.minX,y:1-$0.maxY,width:$0.width,height:$0.height).insetBy(dx:-0.012,dy:-0.012)) }
    }
    static func search(_ data:Data,term:String) throws -> [Int:[Area]] {
        guard let pdf = PDFDocument(data:data) else { throw Failure.invalid }
        var hits = [Int:[Area]]()
        for match in pdf.findString(term,withOptions:.caseInsensitive) {
            for page in match.pages {
                guard let ref = page.pageRef else { throw Failure.invalid }
                let unit = CGRect(x:0,y:0,width:1,height:1)
                let t = ref.getDrawingTransform(.mediaBox,rect:unit,rotate:0,preserveAspectRatio:false)
                let rect = match.bounds(for:page).applying(t)
                hits[pdf.index(for:page),default:[]].append(Area(CGRect(x:rect.minX,y:1-rect.maxY,width:rect.width,height:rect.height).insetBy(dx:-0.01,dy:-0.01)))
            }
        }
        return hits
    }
}
