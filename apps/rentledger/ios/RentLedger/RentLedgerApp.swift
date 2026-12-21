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
        let symbol = primary ? "arrow.right":"chevron.right"
        let labelColor:Color = primary ? forest:ink
        let fillColor:Color = primary ? mint:surface
        Button(action:action) {
            HStack {
                Text(title).font(.system(size:15,weight:.semibold)).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName:symbol)
            }.foregroundStyle(labelColor).padding(14)
                .background(fillColor,in:RoundedRectangle(cornerRadius:13))
        }
    }
}
@main struct RentLedgerApp:App {
    @StateObject var s = Store()
    @Environment(\.scenePhase) var phase
    var body:some Scene {
        WindowGroup { appContent }
    }
    private var appContent:some View {
        Root(s:s).preferredColorScheme(.dark).font(.custom("Inter-Medium",size:15))
            .environment(\.locale,Locale(identifier:s.lang))
            .task { await s.listen() }.task { await s.refresh(); await s.loadProduct() }
            .onChange(of:phase) { _,value in
                if value == .background && s.lock { s.locked = true }
            }
            .overlay { if phase != .active && s.lock { forest.ignoresSafeArea() } }
    }
}
struct Root:View {
    @ObservedObject var s:Store
    @State private var policy = false
    var body:some View {
        rootLayout
            .sheet(isPresented:$policy) { Policy() }
            .sheet(item:$s.share) { ShareSheet(url:$0.url) }
            .alert("RentLedger",isPresented:noticePresented) {
                Button("OK"){s.notice = nil}
            } message:{Text(s.t(s.notice ?? ""))}
    }
    private var noticePresented:Binding<Bool> {
        Binding(get:{s.notice != nil},set:{if !$0 {s.notice = nil}})
    }
    private var rootLayout:some View {
        VStack(spacing:0) {
            if s.locked {
                lockedContent
            } else {
                navigationHeader
                pageScrollView
                tabBar
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).foregroundStyle(ink).background(forest.ignoresSafeArea())
            .tint(mint).buttonStyle(.plain)
    }
    @ViewBuilder private var lockedContent:some View {
        Spacer()
        Image(systemName:"lock.shield").font(.largeTitle).foregroundStyle(mint)
        Button(s.t("unlock")) { s.authenticate() }.padding()
        Spacer()
    }
    private var navigationHeader:some View {
        let isTab = tabs.contains(s.page)
        let title:String = isTab ? "RentLedger" : s.t(s.page)
        let crown = s.pro ? "crown.fill" : "crown"
        return HStack(spacing:18) {
            if !isTab {
                Button { s.page = s.tab } label:{ Image(systemName:"chevron.left") }
            }
            Text(title).font(.custom("Inter-Bold",size:27)).compact()
            Spacer()
            Button { s.page = "share" } label:{ Image(systemName:"square.and.arrow.up") }.accessibilityLabel(s.t("share"))
            Button { s.page = "settings" } label:{ Image(systemName:"gearshape") }.accessibilityLabel(s.t("settings"))
            Button { s.page = "pro" } label:{ Image(systemName:crown).foregroundStyle(gold) }.accessibilityLabel("Pro")
        }.font(.title3).padding(.horizontal,18).padding(.vertical,12)
    }
    private var pageScrollView:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:13) {
                if tabs.contains(s.page) { MonthRow(s:s) }
                if s.page=="roll" { Dashboard(s:s) }
                else { Pages(s:s,policy:$policy).id(s.page) }
            }.padding(.horizontal,17).padding(.bottom,24)
        }.id(s.page)
    }
    private var tabBar:some View {
        HStack(spacing:0) {
            ForEach(tabs.indices,id:\.self) { i in
                tabButton(i)
            }
        }.padding(.vertical,11).background(surface).overlay(alignment:.top){ Divider() }
    }
    private func tabButton(_ i:Int) -> some View {
        let color:Color = s.tab == tabs[i] ? tone("paid") : muted
        return Button {
            s.tab = tabs[i]
            s.page = s.tab
        } label:{
            VStack(spacing:4) {
                Image(systemName:icons[i]).font(.title2)
                Text(s.t(tabs[i])).font(.system(size:11,weight:.semibold)).compact()
            }.foregroundStyle(color).frame(maxWidth:.infinity)
        }
    }
}
struct MonthRow:View {
    @ObservedObject var s:Store
    var body:some View {
        HStack {
            monthMenu
            Spacer()
            Button { s.page = "about" } label:{
                Label(s.t("offline"),systemImage:"checkmark.shield").pill(tone("paid")).compact()
                    .overlay(RoundedRectangle(cornerRadius:10).stroke(mint.opacity(0.35)))
            }
        }.padding(.bottom,3)
    }
    private func monthTitle(_ date:String) -> String {
        formatter("MMMM yyyy",s.lang).string(from:parsed(date)!)
    }
    private var monthMenu:some View {
        Menu {
            Button("‹  "+s.t("month")){s.month = shift(s.month,months:-1)}
            Button(s.t("today")){s.month = first(today)}
            Button(s.t("month")+"  ›"){s.month = shift(s.month,months:1)}
            ForEach(-6...6,id:\.self) { i in
                let d = shift(s.month,months:i)
                Button(monthTitle(d)){s.month = d}
            }
        } label:{
            HStack {
                Text(monthTitle(s.month)).font(.headline).compact()
                Image(systemName:"chevron.down").foregroundStyle(muted).font(.caption)
            }
        }
    }
}
struct ChartPanel:View {
    @ObservedObject var s:Store
    var body:some View {
        let dates:[String] = (-5...0).map { shift(s.month,months:$0) }
        let labels:[String] = dates.map { formatter("MMM",s.lang).string(from:parsed($0)!) }
        let values:[Totals] = dates.map { s.book.totals(String($0.prefix(7))) }
        let current = values[5]
        VStack(spacing:11) {
            HStack {
                kpi("flow",current.flow,mint)
                Divider().frame(height:56)
                kpi("noi",current.noi,gold)
            }
            monthlyChart(values,labels:labels)
            Divider()
            noiComparison(current.noi,previous:values[4].noi,month:labels[4])
        }.panel()
    }

    private func noiComparison(_ current:Int,previous:Int,month:String) -> some View {
        let diff = current - previous
        let arrow = diff < 0 ? "↘ " : "↗ "
        let color:Color = diff < 0 ? red : tone("paid")
        let delta = percentageChange(diff,previous:previous)
        let comparison:String = "\(arrow)\(delta) \(s.t("vs")) \(month)"
        return HStack {
            Text(s.t("noi")+" (NOI)").foregroundStyle(muted)
            Spacer(minLength:4)
            Text(comparison).foregroundStyle(color)
        }.font(.system(size:12,weight:.medium)).compact()
    }
    private func percentageChange(_ diff:Int,previous:Int) -> String {
        guard previous != 0 else { return "—" }
        let percent:Double = 100 * Double(diff) / Double(abs(previous))
        return String(format:"%.1f%%",percent)
    }
    private func chartBounds(_ values:[Totals]) -> (top:Int,bottom:Int) {
        let amounts:[Int] = values.flatMap { [$0.noi,$0.flow] }
        let peak = max(100,amounts.map { abs($0) }.max() ?? 0)
        let exponent:Double = floor(log10(Double(peak) / 3))
        let step = Int(pow(10.0,exponent))
        let interval = 3 * step
        let maximum = max(0,amounts.max() ?? 0)
        let intervals = (maximum + interval - 1) / interval
        let top = max(step,intervals * interval)
        let bottom = min(0,amounts.min() ?? 0)
        return (top,bottom)
    }
    private func axisAmount(_ n:Int) -> String {
        if n >= 100000 && n % 100000 == 0 {
            return s.book.money(n/1000,compact:true) + "k"
        }
        return s.book.money(n,compact:true)
    }
    private func monthlyChart(_ values:[Totals],labels:[String]) -> some View {
        let bounds = chartBounds(values)
        return Canvas { ctx,size in
            let h:CGFloat = size.height - 27
            let w:CGFloat = (size.width - 35) / 6
            func y(_ n:Int) -> CGFloat {
                let range = CGFloat(bounds.top - bounds.bottom)
                return h * CGFloat(bounds.top - n) / range + 5
            }
            for j in 0...3 {
                let n = bounds.top * j / 3
                let lineY = y(n)
                let label:Text = Text(axisAmount(n)).font(.system(size:10)).foregroundColor(muted)
                ctx.draw(label,at:CGPoint(x:32,y:lineY),anchor:.trailing)
                var path = Path()
                path.move(to:CGPoint(x:36,y:lineY))
                path.addLine(to:CGPoint(x:size.width,y:lineY))
                ctx.stroke(path,with:.color(strokeLine),style:StrokeStyle(lineWidth:1,dash:[3,3]))
            }
            let baseline = y(0)
            for i in 0..<6 {
                let x:CGFloat = 35 + w * (CGFloat(i) + 0.5)
                let current = i == 5
                if current {
                    let highlight = CGRect(x:x-w*0.46,y:0,width:w*0.92,height:size.height)
                    ctx.fill(Path(roundedRect:highlight,cornerRadius:9),with:.color(ink.opacity(0.045)))
                }
                let amounts = [values[i].flow,values[i].noi]
                for (j,n) in amounts.enumerated() {
                    let color:Color = j == 0 ? mint : gold
                    let shiftX:CGFloat = j == 0 ? -0.28 : 0.03
                    let valueY = y(n)
                    let rect = CGRect(x:x+shiftX*w,y:min(baseline,valueY),
                                      width:w*0.25,height:abs(baseline-valueY))
                    drawMonthlyBar(&ctx,rect:rect,centerX:x,color:color,current:current)
                }
                let weight:Font.Weight = current ? .bold : .regular
                let labelColor:Color = current ? ink : muted
                let label:Text = Text(labels[i]).font(.system(size:11,weight:weight)).foregroundColor(labelColor)
                ctx.draw(label,at:CGPoint(x:x,y:h+17))
            }
        }.frame(height:145)
    }
    private func drawMonthlyBar(_ ctx:inout GraphicsContext,rect:CGRect,centerX:CGFloat,color:Color,current:Bool) {
        let opacity:Double = current ? 1 : 0.85
        let gradient = Gradient(colors:[color.opacity(opacity),color.opacity(0.62)])
        let start = CGPoint(x:centerX,y:rect.minY)
        let end = CGPoint(x:centerX,y:rect.maxY)
        let shading = GraphicsContext.Shading.linearGradient(gradient,startPoint:start,endPoint:end)
        ctx.fill(Path(roundedRect:rect,cornerRadius:3),with:shading)
    }
    func kpi(_ name:String,_ n:Int,_ color:Color) -> some View {
        let amount = s.book.money(n,compact:true)
        let amountColor:Color = color == mint ? ink : gold
        return VStack(alignment:.leading,spacing:6) {
            HStack(spacing:5) {
                RoundedRectangle(cornerRadius:2).fill(color).frame(width:9,height:9)
                Text(s.t(name)).font(.system(size:12,weight:.semibold)).foregroundStyle(muted).compact()
            }
            Text(amount).font(.custom("Inter-Bold",size:29)).foregroundStyle(amountColor).compact()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct Dashboard:View {
    @ObservedObject var s:Store
    var body:some View {
        ChartPanel(s:s)
        rollHeader
        rentalTable
        if s.book.units.isEmpty { Action(title:s.t("add"),primary:true){s.page = "add"} }
        if s.book.units.contains(where:\.demo) { Action(title:s.t("clear")) { s.change{$0.clearDemo()} } }
        Text(s.t("pitch")).font(.footnote).foregroundStyle(muted)
    }
    private var rollHeader:some View {
        HStack {
            Text(s.t("roll")).font(.title2.bold()).compact()
            Text("\(s.book.units.count)").pill(muted)
            Spacer()
            Button("+  "+s.t("payment")) { s.page = s.current==nil ? "add":"payment" }
                .font(.subheadline.bold()).compact().foregroundStyle(forest).padding(.horizontal,13).padding(.vertical,10).background(mint,in:Capsule())
        }
    }
    private var rentalTable:some View {
        VStack(spacing:0) {
            columnHeadings
            ForEach(s.book.units) { item in
                Divider()
                rentalButton(item)
            }
        }
    }
    private var columnHeadings:some View {
        let title = s.t("property") + " / " + s.t("unit")
        return HStack {
            Text(title).frame(maxWidth:.infinity,alignment:.leading)
            Text(s.t("status")).frame(width:74)
            Text(s.t("balance")).frame(width:88,alignment:.trailing)
        }.font(.system(size:11,weight:.bold)).compact().textCase(.uppercase).foregroundStyle(muted).padding(.bottom,8)
    }
    private func rentalButton(_ item:Rental) -> some View {
        let end = shift(s.month,months:1)
        let r = item.through(end)
        let lastDay = shift(end,days:-1)
        let key = r.status(min(today,lastDay))
        return Button { s.selected = r.id; s.page = "ledger" } label:{
            HStack {
                rentalDetails(r)
                Text(s.t(key)).pill(tone(key)).compact().frame(width:74)
                rentalBalance(r.balance,status:key)
            }.padding(.vertical,11)
        }
    }
    @ViewBuilder private func rentalDetails(_ r:Rental) -> some View {
        let symbol = r.unit.hasPrefix("#") ? "building.2" : "house"
        let details = r.unit + " · " + r.tenant
        Image(systemName:symbol).font(.title3).foregroundStyle(muted)
            .frame(width:39,height:39).background(raised,in:RoundedRectangle(cornerRadius:10))
        VStack(alignment:.leading,spacing:3) {
            Text(r.property).font(.system(size:15,weight:.semibold))
            Text(details).font(.caption).foregroundStyle(muted)
        }.frame(maxWidth:.infinity,alignment:.leading).compact()
    }
    private func rentalBalance(_ balance:Int,status:String) -> some View {
        let amount = s.book.money(abs(balance))
        let amountColor:Color = status == "overdue" ? red : ink
        let caption = s.t(balanceKey(balance))
        let captionColor:Color = balance < 0 ? tone(status) : muted
        return VStack(alignment:.trailing,spacing:3) {
            Text(amount).font(.system(size:15,weight:.semibold)).foregroundStyle(amountColor)
            Text(caption).font(.caption).foregroundStyle(captionColor)
        }.frame(width:88,alignment:.trailing).compact()
    }
    private func balanceKey(_ balance:Int) -> String {
        if balance < 0 { return "credit" }
        if balance == 0 { return "settled" }
        return "due"
    }
}
