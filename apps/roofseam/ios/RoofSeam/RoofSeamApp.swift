import SwiftUI
import StoreKit
import CoreMotion

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16)/255,green: Double((rgb >> 8)&255)/255,blue: Double(rgb&255)/255)
    }
}
let cream = Color(rgb:0xFAF6F0), ink = Color(rgb:0x1C1917), rule = Color(rgb:0xE6DDD0)
let oxide = Color(rgb:0xC2410C), steel = Color(rgb:0x1E40AF), moss = Color(rgb:0x15803D)
let tabs = ["pitch","metal","takeoff","pro"]
let symbols = ["triangle","rectangle.split.3x1","list.clipboard","crown"]
func num(_ n: Double,_ digits: Int = 2) -> String {
    String(format:"%.*f",digits,n).replacingOccurrences(of:"\\.?0+$",with:"",options:.regularExpression)
}
func usd(_ cents: Int) -> String { String(format:"$%.2f",Double(cents)/100) }
func dim(_ inches: Double,_ metric: Bool) -> String {
    if metric { return num(inches*25.4,2)+" mm" }
    let v = (inches*1000).rounded()/1000
    return "\(Int(v/12))′ "+num(v.truncatingRemainder(dividingBy:12),3)+"″"
}
func unitFactor(_ key: String,_ metric: Bool) -> Double {
    if !metric { return 1 }
    if linear.contains(key) { return 0.3048 }
    if bySquare.contains(key) { return 9.290304 }
    return key == "area" ? 0.09290304 : 1
}
func unit(_ key: String,_ metric: Bool) -> String {
    if linear.contains(key) { return metric ? "m" : "ft" }
    if bySquare.contains(key) { return metric ? "m²" : "sq" }
    return key == "area" ? (metric ? "m²" : "ft²") : ""
}
func quantity(_ k: String,_ value: Double,_ metric: Bool) -> String {
    num(value*unitFactor(k,metric))+" "+unit(k,metric)
}
extension Store {
    var p: Plane { get { job.plane } set { job.plane = newValue } }
    func inches(_ n: Int) -> String { metric ? num(Double(n)*25.4)+" mm" : "\(n)″" }
    func label(_ i: Int) -> String {
        let plane = job.planes[i]
        return "\(t("building")) \(plane.building) · \(i+1)  "+t(plane.kind)
    }
}
@main struct RoofSeamApp: App {
    @StateObject var s = Store()
    var body: some Scene {
        WindowGroup {
            Bench().environmentObject(s).preferredColorScheme(.light).tint(oxide)
                .task { await s.listen() }
                .task { await s.refresh(); await s.loadProduct() }
        }
    }
}
struct RoofStatusPill: View {
    let text: String
    var body: some View {
        Text(text).font(.subheadline.bold()).foregroundColor(oxide).padding(7)
            .background(oxide.opacity(0.09),in:RoundedRectangle(cornerRadius:7))
    }
}
struct SheetCard<Content:View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment:.leading,spacing:13,content:content)
            .frame(maxWidth:.infinity,alignment:.leading).padding(15)
            .background(.white,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(rule))
            .shadow(color:ink.opacity(0.035),radius:4,y:3)
    }
}
struct PairRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack { Text(label); Spacer(); Text(value).bold().monospacedDigit().multilineTextAlignment(.trailing) }
    }
}
struct Stat: View {
    let label,value: String
    var color: Color = ink
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            Text(label).font(.caption).foregroundColor(.secondary)
            Text(value).font(.title3.bold()).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.48)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
struct Pick: View {
    let title: String
    let options: [String]
    let index: Int
    let select: (Int) -> Void
    var body: some View {
        HStack {
            if !title.isEmpty { Text(title); Spacer() }
            Menu {
                ForEach(options.indices,id:\.self) { i in Button(options[i]) { select(i) } }
            } label: { HStack { Text(options[index]); Image(systemName:"chevron.down") }.font(.subheadline.bold()) }
        }
    }
}
struct NumberField: View {
    @EnvironmentObject var s: Store
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let update: (Double) -> Void
    @State var open = false
    @State var raw = ""
    var parsed: Double? { Double(raw.replacingOccurrences(of:",",with:".")) }
    var body: some View {
        Button { raw = num(value,6); open = true } label: {
            PairRow(label:title,value:num(value,4))
        }.alert(title,isPresented:$open) {
            TextField(title,text:$raw).keyboardType(.decimalPad)
            Button(s.t("cancel"),role:.cancel) {}
            Button(s.t("save")) { if let v = parsed, range.contains(v), raw != num(value,6) { update(v) } }
                .disabled(!(parsed.map { range.contains($0) } ?? false))
        } message: { Text(num(range.lowerBound,5)+" – "+num(range.upperBound,4)) }
    }
}
struct Bench: View {
    @EnvironmentObject var s: Store
    @State var settings = false
    @State var edit = false
    @State var share: Output?
    var body: some View {
        VStack(spacing:0) {
            HStack(spacing:19) {
                HStack(spacing:9) {
                    Image("roofseam_brand").resizable().frame(width:44,height:44).clipShape(RoundedRectangle(cornerRadius:10))
                    Text("RoofSeam").font(.custom("Inter-Bold",size:24))
                }
                Spacer()
                Button { share = Output.card(s) } label: { Image(systemName:"square.and.arrow.up") }.accessibilityLabel(s.t("share"))
                Button { settings = true } label: { Image(systemName:"gearshape") }.accessibilityLabel(s.t("settings"))
            }.font(.title2).tint(ink).padding(.horizontal,18).padding(.vertical,10)
            Divider()
            ScrollView {
                LazyVStack(alignment:.leading,spacing:15) {
                    HStack {
                        Text(s.t(tabs[s.page])).font(.largeTitle.bold()).minimumScaleFactor(0.65)
                        Spacer()
                        if s.page < 2 {
                            Button { edit = true } label: { Label(s.t("edit"),systemImage:"pencil") }.buttonStyle(.borderedProminent)
                        }
                    }
                    switch s.page {
                    case 0: PitchScreen()
                    case 1: MetalScreen(share:$share)
                    case 2: Takeoff(share:$share)
                    default: ProScreen()
                    }
                }.padding(16).frame(maxWidth:720)
            }.id(s.page).scrollDismissesKeyboard(.interactively)
            Divider()
            HStack(spacing:0) {
                ForEach(tabs.indices,id:\.self) { i in
                    Button { s.page = i } label: {
                        VStack(spacing:5) {
                            Image(systemName:symbols[i]).font(.title2)
                            Text(s.t(tabs[i])).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.6)
                        }.frame(maxWidth:.infinity).padding(.vertical,10)
                    }.tint(i == s.page ? oxide : .secondary)
                }
            }.background(.white)
        }.background(cream.ignoresSafeArea()).foregroundColor(ink).font(.custom("Inter-Medium",size:15))
        .sheet(isPresented:$settings) { Settings() }
        .sheet(isPresented:$edit) { Inputs() }
        .sheet(item:$share) { ActivityView(url:$0.url) }
        .alert("RoofSeam",isPresented:Binding(get:{ s.notice != nil },set:{ if !$0 { s.notice = nil } })) {
            Button("OK") { s.notice = nil }
        } message: { Text(s.t(s.notice ?? "")) }
    }
}
final class Tilt: ObservableObject {
    let manager = CMMotionManager()
    @Published var value: Double?
    @Published var active = false
    @Published var failed = false
    func start() {
        guard manager.isAccelerometerAvailable else { failed = true; return }
        active = true
        manager.accelerometerUpdateInterval = 0.1
        manager.startAccelerometerUpdates(to:.main) { [weak self] sample,_ in
            guard let self, self.active else { return }
            guard let a = sample?.acceleration else { self.failed = true; self.stop(); return }
            let norm = sqrt(a.x*a.x+a.y*a.y+a.z*a.z)
            guard norm > 0.2 else { return }
            let v = Pitch.sensor(a.z/norm)
            self.value = (self.value ?? v)*0.8+v*0.2
        }
    }
    func stop() { manager.stopAccelerometerUpdates(); active = false; value = nil }
    deinit { manager.stopAccelerometerUpdates() }
}
