import SwiftUI
import UIKit

struct ReportsScreen:View {
    @EnvironmentObject var s:Store
    @Binding var modal:Modal?
    let share:(Job?,String)->Void
    @State private var remove:Job?
    func field(_ key:String,_ value:Binding<String>,_ limit:Int = 80) -> some View {
        TextField(s.t(key),text:value,axis:.vertical).lineLimit(1...5)
            .onChange(of:value.wrappedValue) { value.wrappedValue = String($0.prefix(limit)) }
            .padding(11).background(Color.slate,in:RoundedRectangle(cornerRadius:9))
    }
    var body:some View {
        HStack { Text(s.t("reports")).font(.title2.bold()); Spacer(); UnitsMenu() }
        VStack(spacing:12) {
            field("job",$s.name); field("model",$s.model); field("address",$s.address)
            Field("staticp"); field("notes",$s.notes,600)
            if let j = s.snapshot() {
                Text(j.fluid+" · SH "+s.show("sh",j.readings["sh"] ?? .nan)+" · SC "+s.show("sc",j.readings["sc"] ?? .nan))
                Text("ΔT "+s.show("air",j.readings["air"] ?? .nan)+" · Ø "+s.show("diameter",j.readings["diameter"] ?? .nan))
            } else { Text(s.t("invalid")).foregroundColor(.copper) }
            Picker("",selection:$s.verdict) {
                Text(s.t("pass")).tag("pass"); Text(s.t("fail")).tag("fail")
            }.pickerStyle(.segmented)
            Button(s.t("save")) {
                guard s.pro || s.jobs.count < 2 else { modal = .pro; return }
                guard let j = s.snapshot(), !j.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
                    s.notice = "invalid"; return
                }
                s.write([j]+s.jobs)
            }.chip(true)
        }.panel()
        Toggle(s.t("include"),isOn:$s.include)
        HStack {
            Text(s.t("saved")).font(.headline)
            Spacer()
            Text(String(s.jobs.count)+(s.pro ? "" : " / 2")).foregroundColor(.soft)
        }
        ForEach(s.jobs) { j in
            VStack(alignment:.leading,spacing:12) {
                DisclosureGroup {
                    Text(j.lines(s.system,true,s.t).joined(separator:"\n")).frame(maxWidth:.infinity,alignment:.leading)
                        .textSelection(.enabled)
                } label: {
                    Text(j.name+" · "+j.fluid).font(.headline)
                }
                HStack {
                    Button { share(j,"png") } label: { Label(s.t("share"),systemImage:"square.and.arrow.up") }
                    Spacer()
                    Button("PDF") { share(j,"pdf") }
                    Button("CSV") { share(j,"csv") }
                    Button { remove = j } label: { Image(systemName:"trash").foregroundColor(.copper) }
                        .accessibilityLabel(s.t("deletejob"))
                }.foregroundColor(.light)
            }.panel()
        }
        .confirmationDialog(s.t("deletejob"),isPresented:Binding(get:{remove != nil},set:{if !$0 { remove = nil }}),presenting:remove) { j in
            Button(s.t("deletejob"),role:.destructive) { s.write(s.jobs.filter { $0.id != j.id }) }
        }
    }
}

enum Export {
    static func draw(_ text:String,_ rect:CGRect,_ size:CGFloat,_ color:UIColor = .white,_ mono:Bool = false) {
        let font = mono ? UIFont.monospacedDigitSystemFont(ofSize:size,weight:.bold) : UIFont.systemFont(ofSize:size,weight:.semibold)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(in:rect,withAttributes:[.font:font,.foregroundColor:color,.paragraphStyle:style])
    }
    static func card(_ job:Job,_ system:Int,_ include:Bool,_ t:(String)->String) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let cyan = UIColor(Color.light), orange = UIColor(Color.copper)
        return UIGraphicsImageRenderer(size:CGSize(width:1080,height:1350),format:format).image { ctx in
            UIColor(Color.slate).setFill()
            ctx.fill(CGRect(x:0,y:0,width:1080,height:1350))
            UIImage(named:"ductspec_brand")?.draw(in:CGRect(x:65,y:55,width:102,height:102))
            draw("DuctSpec",CGRect(x:192,y:66,width:550,height:90),67,cyan)
            draw(job.fluid,CGRect(x:765,y:86,width:285,height:74),48,orange)
            draw(job.name.isEmpty ? t("charge") : job.name,CGRect(x:65,y:204,width:950,height:80),56)
            if include { draw(job.address,CGRect(x:65,y:296,width:950,height:54),37,.lightGray) }
            for (i,k) in ["sh","sc","air","flow","diameter","speed"].enumerated() {
                let x = CGFloat(62+i%2*490), y = CGFloat(375+i/2*267)
                UIColor(Color.panel).setFill()
                UIBezierPath(roundedRect:CGRect(x:x,y:y,width:460,height:235),cornerRadius:30).fill()
                draw(t(k),CGRect(x:x+25,y:y+31,width:410,height:56),34,i == 0 ? orange : cyan)
                draw(scale(k,system).display(job.readings[k] ?? .nan),CGRect(x:x+25,y:y+107,width:410,height:94),57,.white,true)
            }
            draw(job.date.formatted(),CGRect(x:65,y:1220,width:940,height:67),35,.lightGray)
        }
    }
    static func pdf(_ lines:[String]) -> Data {
        let page = CGRect(x:0,y:0,width:612,height:792)
        return UIGraphicsPDFRenderer(bounds:page).pdfData { ctx in
            func start() {
                ctx.beginPage()
                UIColor(Color.slate).setFill(); ctx.fill(CGRect(x:0,y:0,width:612,height:86))
                UIImage(named:"ductspec_brand")?.draw(in:CGRect(x:32,y:15,width:56,height:56))
                draw("DuctSpec",CGRect(x:106,y:22,width:460,height:46),31,UIColor(Color.light))
            }
            start()
            var y:CGFloat = 104
            let attrs:[NSAttributedString.Key:Any] = [.font:UIFont.systemFont(ofSize:14),.foregroundColor:UIColor.black]
            for line in lines where !line.isEmpty {
                for part in line.components(separatedBy:.newlines) {
                    let height = ceil((part as NSString).boundingRect(with:CGSize(width:540,height:1000),
                        options:.usesLineFragmentOrigin,attributes:attrs,context:nil).height)+4
                    if y+height>756 { start(); y = 104 }
                    (part as NSString).draw(in:CGRect(x:36,y:y,width:540,height:height),withAttributes:attrs)
                    y += height+6
                }
            }
        }
    }
    static func csv(_ j:Job,_ system:Int,_ include:Bool,_ t:(String)->String) -> String {
        func quote(_ value:String) -> String {
            let trimmed = value.trimmingCharacters(in:.whitespacesAndNewlines)
            let guardPrefix = trimmed.first.map { "=+-@".contains($0) } == true ? "'" : ""
            return "\""+guardPrefix+value.replacingOccurrences(of:"\"",with:"\"\"")+"\""
        }
        var rows = [[t("job"),j.name],[t("model"),j.model],["PT",j.fluid],["ISO 8601",j.date.ISO8601Format()],
                    [t("duct"),t(j.material)],[t("reports"),t(j.verdict)],[t("notes"),j.notes]]
        if include { rows.append([t("address"),j.address]) }
        for k in reportKeys {
            if let x = j.readings[k] {
                let u = scale(k,system)
                rows.append([t(k)+" ("+u.unit+")",u.number(x,4)])
            }
        }
        return rows.map { $0.map(quote).joined(separator:",") }.joined(separator:"\r\n")
    }
    static func file(_ job:Job,_ kind:String,_ system:Int,_ include:Bool,_ t:(String)->String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("DuctSpec-\(UUID().uuidString).\(kind)")
        let data:Data
        switch kind {
        case "pdf": data = pdf(job.lines(system,include,t))
        case "csv": data = Data(csv(job,system,include,t).utf8)
        default:
            guard let png = card(job,system,include,t).pngData() else { throw CocoaError(.fileWriteUnknown) }
            data = png
        }
        try data.write(to:url,options:.atomic)
        return url
    }
}
