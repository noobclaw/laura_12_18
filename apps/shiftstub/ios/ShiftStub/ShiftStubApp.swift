import SwiftUI
import StoreKit

extension Color {
    init(hex:Int) {
        self.init(red:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)
    }
}
let blue = Color(hex:0x1D4ED8), ink = Color(hex:0x0F172A), muted = Color(hex:0x566780)
let paper = Color(hex:0xF6F8FC), rule = Color(hex:0xDCE3EF), pale = Color(hex:0xEBF1FF)
let orange = Color(hex:0xEA580C), teal = Color(hex:0x089BB3), green = Color(hex:0x059669)
extension View {
    func panel() -> some View {
        self.background(.white,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(rule))
            .shadow(color:ink.opacity(0.035),radius:5,y:2)
    }
    func fit() -> some View { self.lineLimit(1).minimumScaleFactor(0.55) }
}
struct PunchStyle:ButtonStyle {
    var primary = true
    func makeBody(configuration:Configuration) -> some View {
        configuration.label.font(.system(size:16,weight:.bold)).fit()
            .frame(maxWidth:.infinity,minHeight:51).padding(.horizontal,6)
            .background(primary ? blue : pale,in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(primary ? blue : Color(hex:0xCDDBFF)))
            .foregroundColor(primary ? .white : blue).opacity(configuration.isPressed ? 0.7 : 1)
    }
}

@main struct ShiftStubApp:App {
    @StateObject var store = Store()
    @Environment(\.scenePhase) private var phase
    var body:some Scene {
        WindowGroup {
            Console(s:store)
                .preferredColorScheme(.light).tint(blue)
                .environment(\.locale,Locale(identifier:store.lang))
                .task { await store.listen() }
                .task { await store.refresh(); await store.loadProduct() }
                .onChange(of:phase) { if $0 == .active { Task { await store.refresh() } } }
        }
    }
}
@MainActor final class UIState:ObservableObject {
    @Published var tab = 0
    @Published var focus = Date()
    @Published var forecast = false
    @Published var modal = ""
    @Published var hide = true
    var editJob = Job()
    var editShift:Shift?
    func job(_ s:Store,_ job:Job = Job()) {
        editJob = job
        modal = s.book.jobs.contains(job) || s.book.canAdd(s.pro) ? "job" : "pro"
    }
    func shift(_ s:Store,_ x:Shift? = nil) {
        editShift = x
        if s.book.jobs.isEmpty { job(s) } else { modal = "shift" }
    }
    func save(_ s:Store,_ next:Ledger,_ date:Date? = nil,_ planned:Bool = false) {
        if s.save(next) {
            if let date { focus = date; forecast = planned; tab = 0 }
            modal = ""
        }
    }
    func out(_ s:Store) {
        var b = s.book
        let date = b.punchStartEpochSeconds.date
        b.punchOut()
        save(s,b,date)
    }
}
struct Console:View {
    @ObservedObject var s:Store
    @StateObject var ui = UIState()
    @State private var all = [Entry]()
    @State private var live:Entry?
    var b:Ledger { s.book }
    var d:Display { Display(book:b,lang:s.lang,t:s.t) }
    var period:Range<Date> { b.period(ui.focus) }
    var rows:[Entry] {
        let window = period
        return all.filter { window.contains($0.shift.start.date) }.reversed()
    }
    var feature:Entry? {
        if let live { return live }
        if rows.first?.shift.demo == true,let night = rows.first(where:{ !b.cal.isDate($0.shift.start.date,inSameDayAs:$0.shift.end.date) }) {
            return night
        }
        return rows.first
    }
    func refreshLive() {
        guard !b.punchJob.isEmpty else { live = nil; return }
        var copy = b
        copy.shifts.append(b.live())
        live = copy.entries().first { $0.id == "active" }
    }
    func refresh() { all = b.entries(ui.forecast); refreshLive() }
    var body:some View {
        VStack(spacing:0) {
            header.padding(.horizontal,17)
            ScrollView {
                LazyVStack(spacing:16) {
                    if ui.tab != 2 { Ticket(ui:ui,d:d,p:period,v:rows.total) }
                    if ui.tab == 0 { shifts } else if ui.tab == 1 { paycheck } else { jobs }
                    if b.shifts.contains(where:{ $0.demo }) {
                        Button(s.t("clear")) { var next = b; next.clearDemo(); s.save(next) }
                            .foregroundColor(blue).font(.subheadline)
                    }
                }.padding(17)
            }.id(ui.tab)
            actions
        }.background(paper.ignoresSafeArea()).foregroundColor(ink)
            .onAppear { refresh() }
            .onChange(of:b) { _ in refresh() }
            .onChange(of:ui.forecast) { _ in refresh() }
            .onReceive(Timer.publish(every:60,on:.main,in:.common).autoconnect()) { _ in refreshLive() }
            .sheet(isPresented:Binding(get:{ !ui.modal.isEmpty },set:{ if !$0 { ui.modal = "" } })) {
                Sheets(s:s,ui:ui,rows:rows,period:period)
            }
            .alert(s.t(s.notice ?? ""),isPresented:Binding(get:{ s.notice != nil && ui.modal.isEmpty },set:{ if !$0 { s.notice = nil } })) {
                Button(s.t("done")) { s.notice = nil }
            }
    }
    var header:some View {
        VStack(spacing:12) {
            HStack(spacing:15) {
                Text("ShiftStub").font(.system(size:30,weight:.bold)).tracking(-1).fit()
                Spacer()
                ForEach(["share","settings","pro"],id:\.self) { k in
                    Button { ui.modal = k } label:{
                        Image(systemName:k == "share" ? "square.and.arrow.up" : k == "pro" ? "crown" : "gearshape")
                            .font(.system(size:20,weight:.medium)).foregroundColor(k == "pro" ? blue : ink)
                            .frame(width:24,height:36)
                    }.accessibilityLabel(s.t(k))
                }
            }.padding(.top,5)
            HStack(spacing:0) {
                ForEach(0..<3) { i in
                    let chosen = ui.tab == i
                    Button { ui.tab = i } label:{
                        Text(s.t(["shifts","paycheck","jobs"][i])).font(.system(size:14,weight:chosen ? .bold : .medium))
                            .foregroundColor(chosen ? blue : muted).fit().frame(maxWidth:.infinity,minHeight:32)
                            .background(chosen ? Color.white : Color.clear,in:RoundedRectangle(cornerRadius:9))
                            .shadow(color:chosen ? ink.opacity(0.11) : .clear,radius:2,y:1)
                    }
                }
            }.padding(3).background(Color(hex:0xE5EAF3),in:RoundedRectangle(cornerRadius:11))
        }
    }
    var actions:some View {
        HStack(spacing:10) {
            Button {
                if !b.punchJob.isEmpty { ui.out(s) }
                else if b.jobs.isEmpty { ui.job(s) }
                else { ui.modal = "punchin" }
            } label:{
                if b.punchJob.isEmpty { Label(s.t("punchin"),systemImage:"clock") }
                else {
                    TimelineView(.periodic(from:.now,by:1)) { ctx in
                        let n = b.elapsed(ctx.date.epoch)
                        VStack(spacing:0) {
                            Text(s.t("punchout"))
                            Text(String(format:"%02d:%02d:%02d",n/3600,n/60%60,n%60)).font(.caption.monospacedDigit())
                        }
                    }
                }
            }.buttonStyle(PunchStyle()).frame(maxWidth:150)
            Button { ui.shift(s) } label:{ Label(s.t("overnight"),systemImage:"plus") }
                .buttonStyle(PunchStyle(primary:false))
        }.padding(.horizontal,17).padding(.vertical,13).background(.white).overlay(alignment:.top) { Divider() }
    }
    @ViewBuilder var shifts:some View {
        if let e = feature {
            Button { if live != nil { ui.out(s) } else { ui.shift(s,e.shift) } } label:{ Feature(d:d,e:e) }
                .buttonStyle(.plain)
        }
        HStack {
            Text(s.t("recent")).font(.system(size:20,weight:.bold)).fit()
            Spacer()
            if let last = rows.first {
                Button {
                    var next = b
                    let x = b.duplicate(last.shift)
                    next.shifts.append(x)
                    ui.save(s,next,x.start.date,x.planned)
                } label:{
                    Label(s.t("duplicate"),systemImage:"square.on.square").font(.system(size:14,weight:.medium)).fit().foregroundColor(blue)
                }
            }
        }
        let featuredID = feature?.id
        let recent = rows.filter { $0.id != featuredID }
        if !recent.isEmpty {
            VStack(spacing:0) {
                ForEach(recent) { e in
                    if e.id != recent.first?.id { Divider().padding(.leading,69) }
                    Button { ui.shift(s,e.shift) } label:{ Recent(d:d,e:e) }.buttonStyle(.plain)
                }
            }.panel()
        }
        if rows.isEmpty { Text(s.t("empty")).foregroundColor(muted) }
        forecast
    }
    var forecast:some View {
        VStack(alignment:.leading) {
            Toggle(s.t("forecast"),isOn:$ui.forecast)
            if ui.forecast {
                let start = b.cal.startOfDay(for:Date())
                let end = b.cal.plus(start,28)
                let f = all.filter { (start..<end).contains($0.shift.start.date) }.total
                Text(s.t("fourweeks")+" · "+d.cash(f.gross)+" / "+d.cash(f.net)).font(.subheadline.bold()).foregroundColor(green).fit()
            }
        }.padding(14).panel()
    }
    @ViewBuilder var paycheck:some View {
        let p = rows.total
        let keys = ["regular","ot","night","weekend","tips","withheld","net"]
        let vals = [d.duration(p.regular),d.duration(p.overtime),d.duration(p.night),d.duration(p.weekend),
                    d.cash(p.tips),d.cash(p.gross-p.net),d.cash(p.net)]
        VStack(spacing:14) {
            ForEach(keys.indices,id:\.self) { i in
                HStack { Text(s.t(keys[i])); Spacer(); Text(vals[i]).bold().foregroundColor(i == 6 ? green : ink) }
            }
        }.padding().panel()
        forecast
        Button(s.t("taxes")) { ui.modal = s.pro ? "taxes" : "pro" }.buttonStyle(PunchStyle(primary:false))
        Button(s.t("share")) { ui.modal = "share" }.buttonStyle(PunchStyle())
    }
    @ViewBuilder var jobs:some View {
        ForEach(b.jobs) { j in
            Button { ui.job(s,j) } label:{
                VStack(alignment:.leading,spacing:6) {
                    Text(j.name).font(.headline)
                    Text(d.cash(j.rate)+" / "+s.t("hrs")+"   ·   "+s.t("pause")+" "+String(j.pause)).foregroundColor(muted)
                    if j.night>0 {
                        Text(s.t("night")+" +"+d.cash(j.night)+"   "+clock(j.nightFrom)+"–"+clock(j.nightTo)).foregroundColor(teal)
                    }
                }.font(.subheadline).frame(maxWidth:.infinity,alignment:.leading).padding().panel()
            }.buttonStyle(.plain)
        }
        Button("+ "+s.t("job")) { ui.job(s) }.buttonStyle(PunchStyle())
        Button(s.t("importcsv")) { ui.modal = s.pro ? "share" : "pro" }.buttonStyle(PunchStyle(primary:false))
    }
}
struct Ticket:View {
    @ObservedObject var ui:UIState
    let d:Display,p:Range<Date>,v:Pay
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Button { ui.focus = p.lowerBound.addingTimeInterval(-1) } label:{ Image(systemName:"chevron.left").frame(width:44,height:48) }
                Spacer()
                Button { ui.focus = Date() } label:{ Label(d.range(p),systemImage:"calendar").fit() }
                Spacer()
                Button { ui.focus = p.upperBound } label:{ Image(systemName:"chevron.right").frame(width:44,height:48) }
            }.font(.system(size:15,weight:.semibold))
            GeometryReader { g in
                Path { path in
                    path.move(to:CGPoint(x:12,y:0))
                    path.addLine(to:CGPoint(x:g.size.width-12,y:0))
                }.stroke(.white.opacity(0.65),style:StrokeStyle(lineWidth:1,dash:[4,3]))
                ForEach([CGFloat.zero,g.size.width],id:\.self) { x in Circle().fill(paper).frame(width:12,height:12).position(x:x,y:0) }
            }.frame(height:1)
            HStack(spacing:12) {
                let vals = [String(format:"%.1f",locale:d.locale,v.hours),d.cash(v.gross,true),d.cash(v.net)]
                ForEach(0..<3) { i in
                    if i != 0 { Rectangle().fill(.white.opacity(0.35)).frame(width:1,height:50) }
                    VStack(alignment:.leading,spacing:6) {
                        Text(d.t(["hours","gross","net"][i]).uppercased(with:d.locale)).font(.system(size:11,weight:.heavy)).tracking(0.9).opacity(0.85).fit()
                        Text(vals[i]).font(.system(size:26,weight:.heavy)).fit()
                    }.frame(maxWidth:i == 0 ? 69 : .infinity,alignment:.leading)
                }
            }.padding(17)
        }.foregroundColor(.white).background(blue,in:RoundedRectangle(cornerRadius:17))
    }
}
