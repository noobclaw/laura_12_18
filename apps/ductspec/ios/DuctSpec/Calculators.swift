import SwiftUI

struct ChargeDial:View {
    @EnvironmentObject var s:Store
    let deviation:Double?
    var body:some View {
        Canvas { ctx,size in
            let r = min(size.width/2.38,size.height/1.55)
            let center = CGPoint(x:size.width/2,y:r*1.22)
            func point(_ degrees:Double,_ radius:Double) -> CGPoint {
                let angle = CGFloat(degrees)*CGFloat.pi/180
                return CGPoint(x:center.x+cos(angle)*r*radius,y:center.y+sin(angle)*r*radius)
            }
            for i in 0...60 {
                let a = 168+3.4*Double(i)
                var p = Path()
                p.move(to:point(a,1.16)); p.addLine(to:point(a,i%5 == 0 ? 1.07 : 1.12))
                ctx.stroke(p,with:.color(.soft.opacity(i%5 == 0 ? 1 : 0.42)),lineWidth:1.5)
            }
            let arcs:[(Double,Double,Color)] = [(168,245,.ice),(252,288,.mintZone),(295,372,.copper)]
            for (start,end,color) in arcs {
                var p = Path()
                p.addArc(center:center,radius:r,startAngle:.degrees(start),endAngle:.degrees(end),clockwise:false)
                ctx.stroke(p,with:.color(color),style:StrokeStyle(lineWidth:r*0.085,lineCap:.round))
            }
            if let deviation {
                let a = 270+min(102,max(-102,deviation*6))
                let pt = point(a,1)
                let marker = Path(ellipseIn:CGRect(x:pt.x-7,y:pt.y-7,width:14,height:14))
                ctx.fill(marker,with:.color(abs(deviation)<=3 ? .mintZone : deviation<0 ? .ice : .copper))
                ctx.stroke(marker,with:.color(.white),lineWidth:3)
                var pointer = Path()
                pointer.move(to:point(a-3,1.17)); pointer.addLine(to:point(a+3,1.17)); pointer.addLine(to:point(a,1.06))
                ctx.fill(pointer,with:.color(.white))
            }
        }.aspectRatio(1.54,contentMode:.fit)
        .overlay {
            GeometryReader { geo in
                ForEach(["under","over"],id:\.self) { key in
                    let left = key == "under"
                    Text(s.t(key).uppercased()).font(.system(size:9,weight:.bold))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundColor(left ? .light : .copper)
                        .frame(width:geo.size.width*0.2)
                        .rotationEffect(.degrees(left ? -48 : 48))
                        .position(x:geo.size.width*(left ? 0.235 : 0.765),y:geo.size.height*0.45)
                }
            }
        }.allowsHitTesting(false)
    }
}

struct ChargeScreen:View {
    @EnvironmentObject var s:Store
    @Binding var modal:Modal?
    @State private var reverse = "bubble"
    @State private var enteringTemperature = false
    @State private var temp = ""
    func step(_ sign:Double) {
        let unit = scale("pressure",s.system)
        let value = s.v["pressure"] ?? .nan
        let step = [1.0,5.0,0.1][s.system]/unit.factor
        s.set("pressure",(value.isFinite ? value : 118)+sign*step)
    }
    var gauge:some View {
        let c = s.charge
        let u = scale("pressure",s.system)
        return ZStack(alignment:.bottom) {
            ChargeDial(deviation:c?.deviation)
            VStack(spacing:3) {
                Text(s.t("pressure").uppercased()+" · "+u.unit).font(.caption2.bold()).tracking(1)
                    .lineLimit(1).minimumScaleFactor(0.6).foregroundColor(.soft)
                Button { modal = .edit } label: {
                    Text(u.display(s.v["pressure"] ?? .nan).components(separatedBy:" ").first ?? "—").digits(48)
                }
                DuctStatusPill(text:s.t(c?.zone ?? "check"),good:c?.zone == "optimal")
            }.frame(maxWidth:195).padding(.horizontal,50).padding(.bottom,8)
            HStack {
                Button { step(-1) } label: { Image(systemName:"minus").frame(width:20,height:25).chip() }
                Spacer()
                Button { step(1) } label: { Image(systemName:"plus").frame(width:20,height:25).chip() }
            }.padding(.bottom,4)
        }
    }
    func point(_ key:String,_ value:Double?,_ liquid:Bool) -> some View {
        Button {
            temp = ""; reverse = key; enteringTemperature = true
        } label: {
            VStack(spacing:5) {
                Label(s.t(key),systemImage:liquid ? "drop" : "wind").foregroundColor(liquid ? .light : .copper)
                Text(value.map { s.show(key,$0) } ?? "—").digits(26)
                Text(s.t(liquid ? "fluid" : "vapor")+" · "+s.t(liquid ? "sc" : "sh")).font(.caption).foregroundColor(.soft)
            }.frame(maxWidth:.infinity).multilineTextAlignment(.center)
        }
    }
    func diagnostic(_ key:String,_ actual:Double?,_ target:Double?) -> some View {
        let good = actual != nil && abs((actual ?? 0)-(target ?? 0)) <= 3
        return VStack(alignment:.leading,spacing:6) {
            Text(s.t(key)).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.6)
            Text(actual.map { s.show(key,$0) } ?? "—").digits(27).foregroundColor(key == "sh" ? .copper : .light)
            Text(s.t("target")+" "+(target.map { s.show(key,$0) } ?? "—")+"  ›").font(.caption).foregroundColor(.soft)
            DuctStatusPill(text:s.t(good ? "good" : "check"),good:good)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    var body:some View {
        let sat = s.sat, c = s.charge
        VStack(spacing:13) {
            HStack { Text(s.t("charge")).font(.headline); Spacer(); UnitsMenu() }
            gauge
            Divider().overlay {
                Text("ΔT  "+s.t("glide")+"  "+(sat.map { s.show("glide",$0.glide) } ?? "—"))
                    .font(.caption.bold()).padding(.horizontal,12).padding(.vertical,5).background(Color.rule,in:Capsule())
            }.padding(.vertical,7)
            HStack {
                point("bubble",sat?.bubble,true)
                Divider()
                point("dew",sat?.dew,false)
            }.fixedSize(horizontal:false,vertical:true)
            if sat == nil { Text(s.t("invalid")).foregroundColor(.copper) }
        }.panel()
        .alert(s.t(reverse)+" · "+scale("bubble",s.system).unit,isPresented:$enteringTemperature) {
            TextField("°",text:$temp).keyboardType(.numbersAndPunctuation)
            Button(s.t("done")) {
                let f = scale("bubble",s.system).base(Double(temp.replacingOccurrences(of:",",with:".")) ?? .nan)
                if let p = PT.shared.pressure(s.fluid,f,dew:reverse == "dew",ft:s.ft) { s.set("pressure",p) }
                else { s.notice = "invalid" }
            }
            Button(s.t("cancel"),role:.cancel) {}
        }
        HStack {
            Text(s.t("diagnosis")).font(.headline)
            Spacer()
            Button(s.t(s.fixed ? "fixed" : "txv")+" ﹀") { s.fixed.toggle() }.chip()
        }
        Button { modal = .edit } label: {
            HStack {
                diagnostic("sh",c?.sh,c?.shTarget)
                Divider()
                diagnostic("sc",c?.sc,c?.scTarget)
            }.fixedSize(horizontal:false,vertical:true).panel()
        }
        Button { modal = .air } label: {
            HStack {
                Image(systemName:"wind").foregroundColor(.light)
                Text(s.t("air"))
                Spacer()
                Text(s.air.map { s.show("air",$0.delta) } ?? "—").digits(18)
                DuctStatusPill(text:s.t(s.air?.passes == true ? "good" : "check"),good:s.air?.passes == true)
                Image(systemName:"chevron.right")
            }.panel()
        }
        Button(s.t("edit")) { modal = .edit }.foregroundColor(.light)
        Text(s.t("guide")).font(.caption).foregroundColor(.soft)
    }
}
struct ChargeFields:View {
    @EnvironmentObject var s:Store
    var body:some View {
        VStack(spacing:12) {
            Field("pressure"); Field("suction"); Field("liquidp"); Field("liquid")
            if s.fixed { Field("outdoor"); Field("wet") } else { Field("sht") }
            Field("sct")
            if let c = s.charge {
                Text("SH "+s.show("sh",c.sh)+"   ·   SC "+s.show("sc",c.sc)).digits()
                Text(s.t("sht")+" "+s.show("sh",c.shTarget))
            } else { Text(s.t("invalid")).foregroundColor(.copper) }
        }.panel()
    }
}
struct AirFields:View {
    @EnvironmentObject var s:Store
    var body:some View {
        VStack(spacing:12) {
            Field("returnair"); Field("supply"); Field("tons"); Field("flow")
            if let a = s.air {
                Text("ΔT "+s.show("air",a.delta)+"   ·   "+s.t("target")+" "+s.show("flow",a.expected))
                DuctStatusPill(text:s.t(a.passes ? "good" : "check"),good:a.passes)
            } else { Text(s.t("invalid")).foregroundColor(.copper) }
        }.panel()
    }
}

struct DuctScreen:View {
    @EnvironmentObject var s:Store
    func blueprint(_ d:Duct) -> some View {
        Canvas { ctx,z in
            for i in stride(from:CGFloat.zero,to:max(z.width,z.height),by:16) {
                var grid = Path()
                grid.move(to:CGPoint(x:i,y:0)); grid.addLine(to:CGPoint(x:i,y:z.height))
                grid.move(to:CGPoint(x:0,y:i)); grid.addLine(to:CGPoint(x:z.width,y:i))
                ctx.stroke(grid,with:.color(.rule),lineWidth:1)
            }
            let factor = min(Double(z.width)*0.84/(d.diameter+d.width),Double(z.height)*0.84/max(d.height,d.diameter))
            let dia = CGFloat(d.diameter*factor), w = CGFloat(d.width*factor), h = CGFloat(d.height*factor)
            let circle = Path(ellipseIn:CGRect(x:z.width*0.04,y:(z.height-dia)/2,width:dia,height:dia))
            let rect = Path(CGRect(x:z.width*0.96-w,y:(z.height-h)/2,width:w,height:h))
            ctx.fill(circle,with:.color(.ice.opacity(0.14))); ctx.stroke(circle,with:.color(.ice),lineWidth:3)
            ctx.fill(rect,with:.color(.copper.opacity(0.12))); ctx.stroke(rect,with:.color(.copper),lineWidth:3)
        }.frame(height:150).background(Color.slate)
    }
    var body:some View {
        HStack { Text(s.t("duct")).font(.title2.bold()); Spacer(); UnitsMenu() }
        VStack(spacing:12) {
            HStack {
                Menu(s.t(s.mode)+" ﹀") {
                    ForEach(["size","round","rect"],id:\.self) { m in Button(s.t(m)) { s.mode = m } }
                }.chip(true)
                Spacer()
                Button(s.t(s.branch ? "branch" : "trunk")+" ﹀") { s.branch.toggle() }.chip()
            }
            Button(s.t(s.flex ? "flex" : "metal")+" ﹀") { s.flex.toggle() }.foregroundColor(.light)
            Field("flow")
            if s.mode == "size" { Field("friction") }
            if s.mode == "round" { Field("diameter") }
            if s.mode == "rect" { Field("width"); Field("height") } else { Field("ratio") }
        }.panel()
        if let d = s.duct {
            VStack(spacing:12) {
                blueprint(d)
                HStack {
                    Text("Ø "+s.show("diameter",d.diameter)).digits().foregroundColor(.light)
                    Spacer()
                    Text(s.show("width",d.width)+" × "+s.show("height",d.height)).digits().foregroundColor(.copper)
                }
                Divider()
                result("speed",d.speed); result("friction",d.friction); result("vp",d.vp)
                DuctStatusPill(text:s.t(d.noisy ? "noise" : "good")+" · "+s.show("speed",s.branch ? 600 : 900),good:!d.noisy)
            }.panel()
        } else { Text(s.t("invalid")).foregroundColor(.copper) }
    }
    func result(_ key:String,_ value:Double) -> some View {
        HStack { Text(s.t(key)); Spacer(); Text(s.show(key,value)).digits(18) }
    }
}
