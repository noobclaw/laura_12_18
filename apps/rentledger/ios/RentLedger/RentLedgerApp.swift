import SwiftUI
import StoreKit

let tabs = ["roll","expenses","properties","tax"]
let icons = ["books.vertical","receipt","building.2","doc.text"]
extension Color {
    init(hex:Int) { self.init(red:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255) }
}
let forest = Color(hex:0x0D1512), surface = Color(hex:0x14211C), raised = Color(hex:0x1B2D26)
let strokeLine = Color(hex:0x273E35), ink = Color(hex:0xF0F6F3), muted = Color(hex:0x8EA89E)
let mint = Color(hex:0x10B981), gold = Color(hex:0xD9A441), red = Color(hex:0xEF4444)
func tone(_ status:String) -> Color {
    switch status {
    case "prepaid": return Color(hex:0x71C7E8)
    case "partial","due": return Color(hex:0xF7C45D)
    case "overdue": return red
    default: return Color(hex:0x30DAA5)
    }
}
extension View {
    func panel() -> some View {
        padding(15).background(surface,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(strokeLine))
    }
    func pill(_ color:Color) -> some View {
        font(.system(size:12,weight:.semibold)).foregroundStyle(color).padding(.horizontal,9).padding(.vertical,6)
            .background(color.opacity(0.14),in:RoundedRectangle(cornerRadius:8))
    }
    func compact() -> some View { lineLimit(1).minimumScaleFactor(0.55) }
}
struct Action:View {
    var title:String, primary = false
    var action:()->Void
    var body:some View {
        Button(action:action) {
            HStack {
                Text(title).font(.system(size:15,weight:.semibold)).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName:primary ? "arrow.right":"chevron.right")
            }.foregroundStyle(primary ? forest:ink).padding(14)
                .background(primary ? mint:surface,in:RoundedRectangle(cornerRadius:13))
        }
    }
}
@main struct RentLedgerApp:App {
    @StateObject var s = Store()
    @Environment(\.scenePhase) var phase
    var body:some Scene {
        WindowGroup {
            Root(s:s).preferredColorScheme(.dark).font(.custom("Inter-Medium",size:15))
                .environment(\.locale,Locale(identifier:s.lang))
                .task { await s.listen() }.task { await s.refresh(); await s.loadProduct() }
                .onChange(of:phase) { _,value in
                    if value == .background && s.lock { s.locked = true }
                }
                .overlay { if phase != .active && s.lock { forest.ignoresSafeArea() } }
        }
    }
}
struct Root:View {
    @ObservedObject var s:Store
    @State private var policy = false
    var body:some View {
        VStack(spacing:0) {
            if s.locked {
                Spacer()
                Image(systemName:"lock.shield").font(.largeTitle).foregroundStyle(mint)
                Button(s.t("unlock")) { s.authenticate() }.padding()
                Spacer()
            } else {
                HStack(spacing:18) {
                    if !tabs.contains(s.page) {
                        Button { s.page = s.tab } label:{ Image(systemName:"chevron.left") }
                    }
                    Text(tabs.contains(s.page) ? "RentLedger":s.t(s.page)).font(.custom("Inter-Bold",size:27)).compact()
                    Spacer()
                    Button { s.page = "share" } label:{ Image(systemName:"square.and.arrow.up") }.accessibilityLabel(s.t("share"))
                    Button { s.page = "settings" } label:{ Image(systemName:"gearshape") }.accessibilityLabel(s.t("settings"))
                    Button { s.page = "pro" } label:{ Image(systemName:s.pro ? "crown.fill":"crown").foregroundStyle(gold) }.accessibilityLabel("Pro")
                }.font(.title3).padding(.horizontal,18).padding(.vertical,12)
                ScrollView {
                    VStack(alignment:.leading,spacing:13) {
                        if tabs.contains(s.page) { MonthRow(s:s) }
                        if s.page=="roll" { Dashboard(s:s) }
                        else { Pages(s:s,policy:$policy).id(s.page) }
                    }.padding(.horizontal,17).padding(.bottom,24)
                }.id(s.page)
                HStack(spacing:0) {
                    ForEach(tabs.indices,id:\.self) { i in
                        Button {
                            s.tab = tabs[i]
                            s.page = s.tab
                        } label:{
                            VStack(spacing:4) {
                                Image(systemName:icons[i]).font(.title2)
                                Text(s.t(tabs[i])).font(.system(size:11,weight:.semibold)).compact()
                            }.foregroundStyle(s.tab==tabs[i] ? tone("paid"):muted).frame(maxWidth:.infinity)
                        }
                    }
                }.padding(.vertical,11).background(surface).overlay(alignment:.top){ Divider() }
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(ink).background(forest.ignoresSafeArea())
            .tint(mint).buttonStyle(.plain)
            .sheet(isPresented:$policy) { Policy() }
            .sheet(item:$s.share) { ShareSheet(url:$0.url) }
            .alert("RentLedger",isPresented:Binding(get:{s.notice != nil},set:{if !$0 {s.notice = nil}})) {
                Button("OK"){s.notice = nil}
            } message:{Text(s.t(s.notice ?? ""))}
    }
}
struct MonthRow:View {
    @ObservedObject var s:Store
    var body:some View {
        HStack {
            Menu {
                Button("‹  "+s.t("month")){s.month = shift(s.month,months:-1)}
                Button(s.t("today")){s.month = first(today)}
                Button(s.t("month")+"  ›"){s.month = shift(s.month,months:1)}
                ForEach(-6...6,id:\.self) { i in
                    let d = shift(s.month,months:i)
                    Button(formatter("MMMM yyyy",s.lang).string(from:parsed(d)!)){s.month = d}
                }
            } label:{
                HStack {
                    Text(formatter("MMMM yyyy",s.lang).string(from:parsed(s.month)!)).font(.headline).compact()
                    Image(systemName:"chevron.down").foregroundStyle(muted).font(.caption)
                }
            }
            Spacer()
            Button { s.page = "about" } label:{
                Label(s.t("offline"),systemImage:"checkmark.shield").pill(tone("paid")).compact()
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(mint.opacity(0.35)))
            }
        }.padding(.bottom,3)
    }
}
struct ChartPanel:View {
    @ObservedObject var s:Store
    var body:some View {
        let dates = (-5...0).map{shift(s.month,months:$0)}
        let labels = dates.map{ formatter("MMM",s.lang).string(from:parsed($0)!) }
        let values = dates.map{s.book.totals(String($0.prefix(7)))}
        let all = values.flatMap{[$0.noi,$0.flow]}
        let peak = max(100,all.map{abs($0)}.max() ?? 0)
        let step = Int(pow(10.0,floor(log10(Double(peak)/3))))
        let top = max(step,((max(0,all.max() ?? 0)+3*step-1)/(3*step))*3*step)
        let bottom = min(0,all.min() ?? 0)
        let previous = values[4].noi
        let diff = values[5].noi-previous
        let delta = previous==0 ? "—":String(format:"%.1f%%",100*Double(diff)/Double(abs(previous)))
        VStack(spacing:11) {
            HStack {
                kpi("flow",values[5].flow,mint)
                Divider().frame(height:56)
                kpi("noi",values[5].noi,gold)
            }
            Canvas { ctx,size in
                let h = size.height-27, w = (size.width-35)/6
                func y(_ n:Int) -> CGFloat { h*CGFloat(top-n)/CGFloat(top-bottom) + 5 }
                for j in 0...3 {
                    let n = top*j/3
                    let label = n>=100000 && n%100000==0 ? s.book.money(n/1000,compact:true)+"k" : s.book.money(n,compact:true)
                    ctx.draw(Text(label).font(.system(size:10)).foregroundColor(muted),at:CGPoint(x:32,y:y(n)),anchor:.trailing)
                    var path = Path()
                    path.move(to:CGPoint(x:36,y:y(n)))
                    path.addLine(to:CGPoint(x:size.width,y:y(n)))
                    ctx.stroke(path,with:.color(strokeLine),style:StrokeStyle(lineWidth:1,dash:[3,3]))
                }
                for i in 0..<6 {
                    let x = 35 + w*(CGFloat(i)+0.5)
                    if i==5 { ctx.fill(Path(roundedRect:CGRect(x:x-w*0.46,y:0,width:w*0.92,height:size.height),cornerRadius:9),with:.color(ink.opacity(0.045))) }
                    for (j,n) in [values[i].flow,values[i].noi].enumerated() {
                        let color = j==0 ? mint:gold
                        let rect = CGRect(x:x+(j==0 ? -0.28:0.03)*w,y:min(y(0),y(n)),width:w*0.25,height:abs(y(0)-y(n)))
                        ctx.fill(Path(roundedRect:rect,cornerRadius:3),with:.linearGradient(Gradient(colors:[color.opacity(i==5 ? 1:0.85),color.opacity(0.62)]),startPoint:CGPoint(x:x,y:rect.minY),endPoint:CGPoint(x:x,y:rect.maxY)))
                    }
                    ctx.draw(Text(labels[i]).font(.system(size:11,weight:i==5 ? .bold:.regular)).foregroundColor(i==5 ? ink:muted),at:CGPoint(x:x,y:h+17))
                }
            }.frame(height:145)
            Divider()
            HStack {
                Text(s.t("noi")+" (NOI)").foregroundStyle(muted)
                Spacer(minLength:4)
                Text((diff<0 ? "↘ ":"↗ ")+delta+" "+s.t("vs")+" "+labels[4]).foregroundStyle(diff<0 ? red:tone("paid"))
            }.font(.system(size:12,weight:.medium)).compact()
        }.panel()
    }
    func kpi(_ name:String,_ n:Int,_ color:Color) -> some View {
        VStack(alignment:.leading,spacing:6) {
            HStack(spacing:5) {
                RoundedRectangle(cornerRadius:2).fill(color).frame(width:9,height:9)
                Text(s.t(name)).font(.system(size:12,weight:.semibold)).foregroundStyle(muted).compact()
            }
            Text(s.book.money(n,compact:true)).font(.custom("Inter-Bold",size:29)).foregroundStyle(color==mint ? ink:gold).compact()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct Dashboard:View {
    @ObservedObject var s:Store
    var body:some View {
        ChartPanel(s:s)
        HStack {
            Text(s.t("roll")).font(.title2.bold()).compact()
            Text("\(s.book.units.count)").pill(muted)
            Spacer()
            Button("+  "+s.t("payment")) { s.page = s.current==nil ? "add":"payment" }
                .font(.subheadline.bold()).compact().foregroundStyle(forest).padding(.horizontal,13).padding(.vertical,10).background(mint,in:Capsule())
        }
        VStack(spacing:0) {
            HStack {
                Text(s.t("property")+" / "+s.t("unit")).frame(maxWidth:.infinity,alignment:.leading)
                Text(s.t("status")).frame(width:74)
                Text(s.t("balance")).frame(width:88,alignment:.trailing)
            }.font(.system(size:11,weight:.bold)).compact().textCase(.uppercase).foregroundStyle(muted).padding(.bottom,8)
            ForEach(s.book.units) { item in
                let end = shift(s.month,months:1)
                let r = item.through(end)
                let key = r.status(min(today,shift(end,days:-1)))
                Divider()
                Button { s.selected = r.id; s.page = "ledger" } label:{
                    HStack {
                        Image(systemName:r.unit.hasPrefix("#") ? "building.2":"house").font(.title3).foregroundStyle(muted).frame(width:39,height:39).background(raised,in:RoundedRectangle(cornerRadius:10))
                        VStack(alignment:.leading,spacing:3) {
                            Text(r.property).font(.system(size:15,weight:.semibold))
                            Text(r.unit+" · "+r.tenant).font(.caption).foregroundStyle(muted)
                        }.frame(maxWidth:.infinity,alignment:.leading).compact()
                        Text(s.t(key)).pill(tone(key)).compact().frame(width:74)
                        VStack(alignment:.trailing,spacing:3) {
                            Text(s.book.money(abs(r.balance))).font(.system(size:15,weight:.semibold)).foregroundStyle(key=="overdue" ? red:ink)
                            Text(s.t(r.balance<0 ? "credit":r.balance==0 ? "settled":"due")).font(.caption).foregroundStyle(r.balance<0 ? tone(key):muted)
                        }.frame(width:88,alignment:.trailing).compact()
                    }.padding(.vertical,11)
                }
            }
        }
        if s.book.units.isEmpty { Action(title:s.t("add"),primary:true){s.page = "add"} }
        if s.book.units.contains(where:\.demo) { Action(title:s.t("clear")) { s.change{$0.clearDemo()} } }
        Text(s.t("pitch")).font(.footnote).foregroundStyle(muted)
    }
}
