import SwiftUI
import UIKit

struct ActivityView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[url],applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}

struct Output: Identifiable {
    let url: URL
    var id: URL { url }
    @MainActor static func save(_ data:Data?,_ name:String,_ s:Store) -> Output? {
        do {
            guard let data else { throw CocoaError(.fileWriteUnknown) }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            let url = dir.appendingPathComponent(name)
            try data.write(to:url,options:.atomic)
            return Output(url:url)
        } catch { s.notice = "fileerror"; return nil }
    }
    @MainActor static func card(_ s:Store) -> Output? {
        save(render(s.job.quote(),s.metric,s.t,false).pngData(),"RoofSeam.png",s)
    }
    @MainActor static func csv(_ s:Store) -> Output? {
        let f = s.metric ? 25.4 : 1
        var csv = "Panel,Width,Left,Right,Blank,Unit,Gauge\n"
        for c in s.p.cuts {
            let lengths = [c.right-c.left,c.start,c.end,c.length].map { num($0*f,6) }.joined(separator:",")
            csv += "\(c.number),\(lengths),"+(s.metric ? "mm" : "in")+","+s.t(s.p.gauge)+"\n"
        }
        return save(Data(csv.utf8),"RoofSeam.csv",s)
    }
    @MainActor static func pdf(_ s:Store,_ q:Revision) -> Output? {
        guard s.pro, s.job.revisions.contains(where:{ $0.number == q.number }) else { return nil }
        let prior = s.job.revisions.first { $0.number == q.number-1 }
        return save(document(q,s.metric,s.t,prior),"RoofSeam-Rev\(q.number).pdf",s)
    }
    // Embed a flattened page from the saved revision. No live fields or editable price catalog.
    static func document(_ q:Revision,_ metric:Bool,_ t:(String)->String,_ prior:Revision? = nil) -> Data {
        let image = render(q,metric,t,true)
        let bounds = CGRect(x:0,y:0,width:540,height:675)
        return UIGraphicsPDFRenderer(bounds:bounds).pdfData { page in
            page.beginPage()
            image.draw(in:bounds)
            if let prior {
                page.beginPage()
                render(q,metric,t,true,prior).draw(in:bounds)
            }
        }
    }
    static func render(_ q:Revision,_ metric:Bool,_ t:(String)->String,_ full:Bool,_ prior:Revision? = nil) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size:CGSize(width:1080,height:1350),format:format).image { context in
            let c = context.cgContext
            func rect(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ color:Color) {
                c.setFillColor(UIColor(color).cgColor)
                c.fill(CGRect(x:x,y:y,width:w,height:h))
            }
            func label(_ text:String,_ x:CGFloat,_ y:CGFloat,_ size:CGFloat,_ color:Color,_ width:CGFloat) {
                let style = NSMutableParagraphStyle()
                style.lineBreakMode = .byTruncatingTail
                (text as NSString).draw(in:CGRect(x:x,y:y,width:width,height:size*1.4),
                    withAttributes:[.font:UIFont.boldSystemFont(ofSize:size),.foregroundColor:UIColor(color),.paragraphStyle:style])
            }
            rect(0,0,1080,1350,cream)
            rect(0,0,1080,16,oxide)
            UIImage(named:"roofseam_brand")?.draw(in:CGRect(x:50,y:25,width:150,height:150))
            label("RoofSeam",205,65,55,ink,500)
            let heading = prior.map { "Rev \($0.number) -> Rev \(q.number)" } ?? (full ? "Rev \(q.number)" : t("total"))
            label(heading,695,75,30,oxide,359)
            label(q.name,66,182,46,ink,951)
            label(t(q.metal ? "metal" : "shingles")+"   ·   "+t("waste")+" "+num(q.waste)+"%",66,260,33,steel,960)
            rect(46,344,988,756,.white)
            let keys = prior.map { old in
                (["area","panels","bundles"]+catalog).filter { abs(q.delta(old,$0))>1e-8 || q.cents($0) != old.cents($0) }
            } ?? (full ? q.keys : Array(q.keys.prefix(6)))
            let step:CGFloat = full ? min(40,720/CGFloat(max(1,keys.count))) : 116
            let font:CGFloat = full ? 25 : 38
            for (i,k) in keys.enumerated() {
                let y = 364+CGFloat(i)*step
                rect(72,y+step-5,936,1,rule)
                label(t(k),78,y,font,ink,full ? 436 : 530)
                let value = prior.map { q.delta($0,k) } ?? (q.quantities[k] ?? 0)
                label(quantity(k,value,metric),full ? 523 : 618,y,font,steel,full ? 251 : 390)
                if full && catalog.contains(k) { label(usd(q.cents(k)-(prior?.cents(k) ?? 0)),781,y,font,ink,232) }
            }
            label(t(prior == nil ? "total" : "diff")+" · USD",66,1140,36,ink,450)
            label(usd(q.total-(prior?.total ?? 0)),535,1128,54,moss,530)
            label(t("check"),66,1260,25,steel,960)
        }
    }
}
