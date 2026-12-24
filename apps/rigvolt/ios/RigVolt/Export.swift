import SwiftUI
import UIKit

struct ActivitySheet: UIViewControllerRepresentable {
    let item: Any
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[item],applicationActivities:nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController,context: Context) {}
}

extension Store {
    func summary(_ run: Run) -> String {
        let lead = num(run.voltage) + " V · " + num(run.amps) + " A · 2 × " + distance(run.feet)
        guard let x = run.solution else { return lead + " · " + (run.amps == 0 ? "—" : t("unsafe_run")) }
        let wire = x.cable.awg + " AWG · " + num(x.cable.area) + " mm²"
        return lead + " · " + wire + " · \(x.fuse) A " + x.type + " · " + num(x.percent) + "%"
    }
    func report(_ rig: Rig) -> [String] {
        var lines = [t("daily") + "   " + num(rig.wh) + " Wh · " + num(rig.ah) + " Ah",
                     t("bank") + "   " + num(rig.bank) + " Ah · " + (rig.lithium ? "LiFePO₄" : "AGM") + " · " + temperature(rig.temp),
                     t("solar") + "   " + num(rig.solar) + " W · MPPT " + num(rig.mppt) + " A / ≥ " + num(rig.pvMin) + " V",
                     t("inverter") + "   " + num(rig.inverter) + " W"]
        if rig.blocked { lines.append(t("blocked") + " · " + t("cold")) }
        lines += [t("protect"),t("verify")]
        func section(_ heading:String, _ runs:[Run]) {
            lines.append("▸ " + heading)
            var wire = [String:Double](), fuses = [String:Int]()
            for (i,run) in runs.enumerated() {
                let rating = t(run.marine ? "marine" : "auto_wire")
                lines.append("\(i+1). " + title(run) + "   /   " + rating + " · ×" + num(run.factor,3))
                lines.append("     " + summary(run))
                guard let x = run.solution else { continue }
                wire[x.cable.awg + " AWG · " + rating,default:0] += 2 * run.feet
                fuses["\(x.fuse) A " + x.type + " · \(num(run.voltage)) V DC",default:0] += 1
            }
            lines.append("▸ " + heading + " / " + t("parts") + " · " + t("round_trip"))
            for key in wire.keys.sorted() { lines.append("□  \(key)   ·   " + distance(wire[key] ?? 0)) }
            for key in fuses.keys.sorted() { lines.append("□  \(key)   × \(fuses[key] ?? 0)") }
        }
        section(t("system"),rig.runs)
        if !rig.schedule.isEmpty { section(t("schedule"),rig.schedule) }
        return lines
    }
}

@MainActor func wiringPDF(_ s: Store, plan: Rig? = nil) -> Data {
    let rig = plan ?? s.rig
    let lines = s.report(rig)
    return UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:595,height:842)).pdfData { doc in
        for (i,line) in lines.enumerated() {
            let row = i % 32
            if row == 0 {
                doc.beginPage()
                let header = "RigVolt   /   " + num(rig.voltage) + " V DC                              #\(i/32+1)"
                (header as NSString).draw(at:CGPoint(x:30,y:25),withAttributes:[.font:UIFont.boldSystemFont(ofSize:20),.foregroundColor:UIColor.black])
            }
            let title = line.hasPrefix("▸")
            let attrs: [NSAttributedString.Key:Any] = [
                .font:title ? UIFont.boldSystemFont(ofSize:13) : UIFont.systemFont(ofSize:11),
                .foregroundColor:title ? UIColor(red:0.05,green:0.35,blue:0.18,alpha:1) : UIColor.black
            ]
            let width = (line as NSString).size(withAttributes:attrs).width
            let cg = doc.cgContext
            cg.saveGState()
            cg.translateBy(x:30,y:CGFloat(66+row*23))
            cg.scaleBy(x:min(1,535/max(1,width)),y:1)
            (line as NSString).draw(at:.zero,withAttributes:attrs)
            cg.restoreGState()
        }
    }
}
@MainActor func specCard(_ s: Store) -> UIImage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1; format.opaque = true
    return UIGraphicsImageRenderer(size:CGSize(width:1080,height:1350),format:format).image { output in
        let cg = output.cgContext
        cg.setFillColor(UIColor(pine).cgColor)
        cg.fill(CGRect(x:0,y:0,width:1080,height:1350))
        cg.translateBy(x:44,y:0); cg.scaleBy(x:2,y:2)
        let r = s.rig
        func line(_ text:String, _ y:Int, _ size:CGFloat, _ color:Color) {
            let attrs:[NSAttributedString.Key:Any] = [.font:UIFont.boldSystemFont(ofSize:size),.foregroundColor:UIColor(color)]
            let w = (text as NSString).size(withAttributes:attrs).width
            cg.saveGState()
            cg.scaleBy(x:min(1,496/max(1,w)),y:1)
            (text as NSString).draw(at:CGPoint(x:0,y:y),withAttributes:attrs)
            cg.restoreGState()
        }
        line("RigVolt   /   " + num(r.voltage) + "V DC",18,32,gold)
        cg.saveGState()
        cg.translateBy(x:0,y:75)
        cg.setFillColor(UIColor(panel).cgColor)
        cg.fill(CGRect(x:0,y:0,width:496,height:460))
        drawFlow(cg,s,r,-1)
        cg.restoreGState()
        line(s.t("daily") + "   " + num(r.wh) + " Wh  ·  " + num(r.ah) + " Ah",555,21,.white)
        line(s.temperature(r.temp) + "   " + s.t(r.blocked ? "blocked" : "protect"),595,17,r.blocked ? orange : green)
        line(s.t("verify"),632,12,dim)
    }
}
