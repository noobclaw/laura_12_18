import SwiftUI
import UIKit

func receiptImage(_ text: String) -> Data {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size:CGSize(width:900,height:600),format:format).image { ctx in
        UIColor.white.setFill()
        ctx.fill(CGRect(x:0,y:0,width:900,height:600))
        for (i,line) in text.components(separatedBy:"\n").enumerated() {
            let point = CGPoint(x:50,y:CGFloat(45+88*i))
            (line as NSString).draw(at:point,withAttributes:[.font:UIFont.monospacedSystemFont(ofSize:44,weight:.medium),.foregroundColor:UIColor.black])
        }
    }
    return image.jpegData(compressionQuality:0.92) ?? Data()
}

func demoWithReceipt() -> Vehicle {
    var v = Vehicle.example()
    if let a = v.entries.last {
        let text = "\(a.shop)\n\(a.date)\nOdometer: \(a.meter.reading) mi\n\(a.fuel.fmt(2)) L\nTotal: \(a.cost.fmt(2))"
        let index = v.entries.count-1
        v.entries[index].photo = receiptImage(text).base64EncodedString()
    }
    return v
}

struct Strings {
    let bundle: Bundle
    init(_ lang: Int) {
        bundle = Bundle.main.path(forResource:locales[lang],ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
    }
    func callAsFunction(_ key: String) -> String { bundle.localizedString(forKey:key,value:nil,table:nil) }
}
extension UIColor {
    convenience init(rgb: Int) {
        self.init(red:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
    }
}
let asphalt = UIColor(rgb:0x14171A), signalRed = UIColor(rgb:0xD93226), steel = UIColor(rgb:0x5D6570)
let statusColors = [UIColor(rgb:0x0E8A78),UIColor(rgb:0xD97706),signalRed]
struct Artwork {
    let t: Strings
    func layout(_ v: Vehicle) -> [[String]] {
        let d = distances[v.d], c = currencies[v.c]
        var summary = [t("binder"),v.name,t("v\(v.kind)")+"   VIN "+v.vin,v.meter.reading+" "+d]
        summary.append(t("total")+"   "+v.total.fmt(2)+" "+c)
        summary.append(t("cost")+" / "+d+"   "+v.per.fmt(3)+" "+c)
        summary += ["",t("health")]
        for r in v.rules {
            summary.append([t("s\(r.kind)"),t("st\(r.state(v.meter))"),r.due.reading+" "+d,r.date].joined(separator:"   |   "))
        }
        var ledger = [t("ledger")], index = [t("index_receipts")]
        for a in v.entries.sorted(by:{ $0.date < $1.date }) {
            let amount = a.fuel > 0 ? "   "+a.fuel.fmt(2)+" "+volumes[v.u] : ""
            let number = a.photo.isEmpty ? "" : "#\(index.count)"
            ledger.append([a.date,a.title,a.shop,number].joined(separator:"    "))
            ledger.append("    \(a.meter.reading) \(d)\(amount)    \(a.cost.fmt(2)) \(c)")
            if !number.isEmpty { index.append([number,a.date,a.shop,a.title].joined(separator:"    ")) }
        }
        func pages(_ rows: [String]) -> [[String]] {
            var lines: [String] = []
            for row in rows {
                var text = row.replacingOccurrences(of:"\n",with:" ")[...]
                repeat { lines.append(String(text.prefix(45))); text = text.dropFirst(45) } while !text.isEmpty
            }
            return stride(from:0,to:lines.count,by:27).map { Array(lines.dropFirst($0).prefix(27)) }
        }
        return pages(summary)+pages(ledger+[""]+index)
    }
    private func line(_ text: String,_ x: CGFloat,_ y: CGFloat,_ size: CGFloat,_ color: UIColor,_ width: CGFloat,_ bold: Bool = false) {
        let font = UIFont(name:bold ? "Inter-Bold" : "Inter-Medium",size:size) ?? .systemFont(ofSize:size)
        let length = (text as NSString).size(withAttributes:[.font:font]).width
        let actual = font.withSize(size*min(1,width/max(1,length)))
        (text as NSString).draw(at:CGPoint(x:x,y:y-actual.ascender),withAttributes:[.font:actual,.foregroundColor:color])
    }
    private func header(_ w: CGFloat,_ h: CGFloat) {
        asphalt.setFill()
        UIRectFill(CGRect(x:0,y:0,width:w,height:h))
        UIImage(named:"carbinder_brand")?.draw(in:CGRect(x:h/4,y:h/4,width:h/2,height:h/2))
        line("CarBinder",h,h*0.625,h/3,.white,w/2,true)
        signalRed.setFill()
        UIRectFill(CGRect(x:0,y:h-6,width:w,height:6))
    }
    func pdf(_ v: Vehicle) -> Data {
        let pages = layout(v)
        var data = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792)).pdfData { ctx in
            for (i,rows) in pages.enumerated() {
                ctx.beginPage()
                header(612,80)
                line("\(i+1) / \(pages.count)",512,49,16,.white,80)
                for (j,s) in rows.enumerated() {
                    let title = j == 0 || s == t("health") || s == t("index_receipts")
                    line(s,32,CGFloat(120+24*j),title ? 17 : 12,title ? signalRed : asphalt,550,title)
                }
            }
        }
        // PDF 1.4 includes the complete 1.3 feature set. Keep xref offsets unchanged.
        if data.starts(with:Data("%PDF-1.3".utf8)) { data[7] = 52 }
        return data
    }
    func card(_ v: Vehicle,_ hide: Bool) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        let size = CGSize(width:1080,height:1350)
        return UIGraphicsImageRenderer(size:size,format:f).image { ctx in
            UIColor(rgb:0xF5F6F8).setFill()
            ctx.fill(CGRect(origin:.zero,size:size))
            header(1080,184)
            line(v.name,62,304,72,asphalt,955,true)
            let d = distances[v.d]
            line("\(v.meter.reading) \(d)    •    \(ISO.today)",62,382,43,steel,960)
            if !hide { line("VIN \(v.vin)   •   \(t("total")) \(v.total.fmt(2)) \(currencies[v.c])",62,459,38,asphalt,955) }
            line(t("health"),62,580,52,signalRed,955,true)
            for (i,r) in v.rules.enumerated() {
                let state = r.state(v.meter), y = CGFloat(675+i*108)
                line(t("s\(r.kind)"),62,y,38,asphalt,460,true)
                line(t("st\(state)"),550,y,34,statusColors[state],190,true)
                line(r.date,768,y,34,steel,250)
                line("\((r.due-v.meter).reading) \(d) \(t("left"))    /    \(r.days()) \(t("days"))",62,y+42,29,steel,930)
            }
        }
    }
}
