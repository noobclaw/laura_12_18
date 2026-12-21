import UIKit

struct Display {
    let book:Ledger
    let lang:String
    let t:(String)->String
    var locale:Locale { Locale(identifier:lang == "en" ? "en_US" : lang) }
    func cash(_ n:Double,_ short:Bool = false) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .currency
        f.currencyCode = book.currency
        f.maximumFractionDigits = book.currency == "JPY" ? 0 : 2
        f.minimumFractionDigits = short && n.rounded() == n ? 0 : f.maximumFractionDigits
        return f.string(from:NSNumber(value:n)) ?? number(n)
    }
    func date(_ d:Date,_ pattern:String = "EEE, MMM d") -> String {
        let f = DateFormatter()
        f.locale = locale
        f.calendar = book.cal
        f.timeZone = book.cal.timeZone
        f.dateFormat = pattern
        return f.string(from:d)
    }
    func range(_ p:Range<Date>) -> String {
        let a = p.lowerBound, b = book.cal.plus(p.upperBound,-1)
        return date(a,book.cal.isDate(a,equalTo:b,toGranularity:.year) ? "MMM d" : "MMM d, yyyy")
            + " – " + date(b,book.cal.isDate(a,equalTo:b,toGranularity:.month) ? "d, yyyy" : "MMM d, yyyy")
    }
    func duration(_ h:Double,_ compact:Bool = false) -> String {
        let m = Int((h*60).rounded())
        if compact && m>0 && m<60 { return String(m)+t("mins") }
        if compact && m%60 == 0 { return String(m/60)+t("hrs") }
        return String(m/60)+t("hrs")+" "+String(format:"%02d",m%60)+t("mins")
    }
    private var ink:UIColor { UIColor(red:15/255,green:23/255,blue:42/255,alpha:1) }
    private var blue:UIColor { UIColor(red:29/255,green:78/255,blue:216/255,alpha:1) }
    private func label(_ str:String,_ x:Int,_ y:Int,_ width:Int,_ size:Int,_ color:UIColor,_ bold:Bool = false) {
        let weight:UIFont.Weight = bold ? .bold : .medium
        let s = str.replacingOccurrences(of:"\n",with:" ") as NSString
        let w = s.size(withAttributes:[.font:UIFont.systemFont(ofSize:CGFloat(size),weight:weight)]).width
        let font = UIFont.systemFont(ofSize:CGFloat(size)*min(1,CGFloat(width)/max(1,w)),weight:weight)
        s.draw(at:CGPoint(x:CGFloat(x),y:CGFloat(y)-font.ascender),withAttributes:[.font:font,.foregroundColor:color])
    }
    private func premiums(_ p:Pay,_ compact:Bool) -> String {
        let pairs = zip(["regular","ot","night","weekend"],[p.regular,p.overtime,p.night,p.weekend])
        return pairs.map { key,h in t(key)+" "+(compact ? duration(h,true) : number(h)) }.joined(separator:"     ")
    }
    func pdf(_ rows:[Entry],_ title:String) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:612,height:792))
        let count = max(1,(rows.count+17)/18), p = rows.total
        return renderer.pdfData { ctx in
            for page in 0..<count {
                ctx.beginPage()
                UIImage(named:"shiftstub_brand")?.draw(in:CGRect(x:30,y:24,width:42,height:42))
                label("ShiftStub",80,48,150,22,blue,true)
                label(t("pdf"),240,48,300,17,ink,true)
                label("\(page+1)/\(count)",545,48,50,12,ink)
                label(title+"  ·  "+book.currency,32,88,540,14,ink)
                let xs = [32,148,226,320,376,431,511,585]
                func line(_ values:[String],_ y:Int,_ color:UIColor) {
                    for (i,v) in values.enumerated() { label(v,xs[i],y,xs[i+1]-xs[i]-4,11,color) }
                }
                line(["job","date","start","pause","hours","gross","net"].map(t),115,blue)
                for (i,e) in rows.dropFirst(page*18).prefix(18).enumerated() {
                    let a = e.shift.start.date, b = e.shift.end.date, y = 139+i*28
                    let span = date(a,"HH:mm")+"–"+date(b,"HH:mm")+(book.cal.isDate(a,inSameDayAs:b) ? "" : t("nextday"))
                    line([e.job.name,date(a,"yyyy-MM-dd"),span,String(e.shift.pause),
                          number(e.pay.hours),number(e.pay.gross),number(e.pay.net)],y,ink)
                    label(premiums(e.pay,false)+"    "+t("tips")+" "+number(e.pay.tips),32,y+11,550,9,.darkGray)
                }
                blue.setFill()
                UIRectFill(CGRect(x:24,y:652,width:564,height:114))
                label(premiums(p,true),38,679,532,12,.white)
                label(t("tips")+" "+cash(p.tips)+"     "+t("withheld")+" "+cash(p.gross-p.net),38,708,532,13,.white)
                let gross = t("gross")+" "+cash(p.gross)
                label(t("hours")+" "+number(p.hours)+"     "+gross+"     "+t("net")+" "+cash(p.net),38,744,532,17,.white,true)
            }
        }
    }
    func card(_ p:Pay,_ title:String,_ hide:Bool) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size:CGSize(width:1080,height:1350),format:format).pngData { _ in
            UIColor(red:246/255,green:248/255,blue:252/255,alpha:1).setFill()
            UIRectFill(CGRect(x:0,y:0,width:1080,height:1350))
            UIImage(named:"shiftstub_brand")?.draw(in:CGRect(x:72,y:90,width:136,height:136))
            label("ShiftStub",240,187,720,85,ink,true)
            blue.setFill()
            UIBezierPath(roundedRect:CGRect(x:64,y:318,width:952,height:912),cornerRadius:48).fill()
            label(title,128,450,822,58,.white,true)
            UIColor.white.setFill()
            for i in 0...30 { UIBezierPath(ovalIn:CGRect(x:85+i*30,y:525,width:10,height:10)).fill() }
            let keys = hide ? ["hours","regular","ot"] : ["hours","gross","net"]
            let vals = hide ? [duration(p.hours),duration(p.regular),duration(p.overtime)]
                            : [duration(p.hours),cash(p.gross),cash(p.net)]
            for i in 0..<3 {
                label(t(keys[i]),126,633+i*200,826,40,.white)
                label(vals[i],126,737+i*200,826,90,.white,true)
            }
        }
    }
}
