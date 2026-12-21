import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

enum Reports {
    static func qr(_ code: String) -> UIImage {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(code.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage?.transformed(by:.init(scaleX:12,y:12)),
              let cg = CIContext().createCGImage(image,from:image.extent) else { return UIImage() }
        return UIImage(cgImage:cg)
    }

    private static func line(_ value: String, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat,
                             _ size: CGFloat = 12, _ bold: Bool = false, _ color: UIColor = .black) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let font = bold ? UIFont.boldSystemFont(ofSize:size) : UIFont.systemFont(ofSize:size)
        (value.replacingOccurrences(of:"\n",with:" ") as NSString).draw(
            in:CGRect(x:x,y:y,width:width,height:size*1.45),
            withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:style])
    }
    static func pdf(_ home: Home, labels: Bool, _ t: (String)->String) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792))
        return renderer.pdfData { ctx in
            var page = 0
            func start(_ title: String) {
                ctx.beginPage()
                page += 1
                line("VaultHome   /   " + title,32,30,510,20,true)
                line(String(page),550,32,45)
                line(home.currency + "    ·    " + Date().formatted(date:.numeric,time:.omitted),32,752,540,10)
            }
            if labels {
                for (i,box) in home.boxes.enumerated() {
                    if i % 6 == 0 { start(t("labels")) }
                    let x = CGFloat(32 + i%2*276), y = CGFloat(76 + (i%6)/2*220)
                    UIColor.lightGray.setStroke()
                    UIBezierPath(rect:CGRect(x:x,y:y,width:270,height:214)).stroke()
                    ctx.cgContext.interpolationQuality = .none
                    qr(box.code).draw(in:CGRect(x:x+63,y:y+12,width:144,height:144))
                    line(box.name,x+14,y+166,242,15,true)
                    line(home.rooms.first { $0.id == box.room }?.name ?? "",x+14,y+188,242)
                }
                return
            }
            start(t("binder"))
            line(t("replacement"),32,90,540,16)
            line(home.money(home.total),32,119,540,32,true)
            line("\(home.items.count) " + t("items"),32,176,540)
            var y: CGFloat = 224
            for room in home.rooms {
                if y > 704 { start(t("rooms")); y = 84 }
                line(room.name,32,y,344,15,true)
                line(home.money(home.subtotal(room.id)),390,y,194,15,true)
                y += 30
            }
            func table() {
                start(t("items"))
                for (key,x,w) in [("name",32,156),("serial",192,118),("purchase",314,94),("replacement",414,174)] {
                    line(t(key),CGFloat(x),74,CGFloat(w),10,true)
                }
                y = 102
            }
            table()
            for box in home.boxes {
                let room = home.rooms.first { $0.id == box.room }?.name ?? ""
                for item in home.items where item.box == box.id {
                    if y > 700 { table() }
                    line(item.name + " ×\(item.qty)",32,y,156,11,true)
                    line(item.serial,192,y,118,10)
                    line(item.purchase,314,y,94,10)
                    line(home.money(item.value),414,y,174,11,true)
                    line(room + "  /  " + box.name,32,y+16,540,10,false,.darkGray)
                    y += 38
                }
            }
        }
    }
    static func card(_ home: Home, hidden: Bool, _ t: (String)->String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let bounds = CGRect(x:0,y:0,width:1080,height:1350)
        return UIGraphicsImageRenderer(bounds:bounds,format:format).image { ctx in
            UIColor(red:250/255,green:247/255,blue:242/255,alpha:1).setFill()
            ctx.fill(bounds)
            line("VaultHome",74,76,940,78,true)
            UIImage(named:"crest")?.draw(in:CGRect(x:260,y:210,width:560,height:352))
            line(hidden ? t("inventory") : t("replacement"),74,610,940,42)
            line(hidden ? "\(home.items.count) " + t("items") : home.money(home.total),74,685,940,76,true)
            UIColor(red:0.72,green:0.49,blue:0.17,alpha:1).setFill()
            ctx.fill(CGRect(x:74,y:828,width:932,height:8))
            line("\(home.rooms.count) " + t("rooms") + "   ·   \(home.boxes.count) " + t("bins"),74,882,940,42)
            for (i,r) in home.rooms.prefix(4).enumerated() {
                let y = CGFloat(990 + i*68)
                line(r.name,74,y,530,38,true)
                if !hidden { line(home.money(home.subtotal(r.id)),620,y,410,36) }
            }
        }
    }
}
