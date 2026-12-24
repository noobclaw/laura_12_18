import SwiftUI
import StoreKit
import SafariServices

private struct PrivacyBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

private struct PrivacyButton: View {
    @EnvironmentObject var s: Store
    @State private var showingPrivacy = false

    var body: some View {
        Button(s.t("privacy")) { showingPrivacy = true }
            .sheet(isPresented: $showingPrivacy) { PrivacyBrowser(url: s.privacy) }
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double(hex >> 16) / 255, green: Double(hex >> 8 & 255) / 255,
                  blue: Double(hex & 255) / 255)
    }
}
let pine = Color(hex: 0x0B1510), panel = Color(hex: 0x12231A), rule = Color(hex: 0x213D2F)
let gold = Color(hex: 0xEAB308), green = Color(hex: 0x22C55E), orange = Color(hex: 0xF97316)
let dim = Color(hex: 0xB7CBBF)
let tabs = ["load_tab","wire_tab","flow_tab"]
let symbols = ["sun.max","cable.connector","point.3.connected.trianglepath.dotted"]
func num(_ n: Double, _ digits: Int = 2) -> String {
    String(format: "%.*f", locale: Locale(identifier: "en_US_POSIX"), digits, n)
        .replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression)
}

@main struct RigVoltApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            Bench().environmentObject(store).preferredColorScheme(.dark)
                .task { await store.listen() }
                .task { await store.refresh(); await store.loadProduct() }
        }
    }
}

struct Panel<Content: View>: View {
    var fill: Color = panel
    @ViewBuilder var content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .frame(maxWidth: .infinity, alignment: .leading).padding(14)
            .background(fill, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).stroke(rule))
    }
}
struct RigStatusPill: View {
    let labels: [String]
    let index: Int
    let action: (Int) -> Void
    var body: some View {
        HStack(spacing: 1) {
            ForEach(labels.indices, id: \.self) { i in
                Button { action(i) } label: {
                    Text(labels[i]).font(.system(size: 13,weight: .bold))
                        .minimumScaleFactor(0.7).lineLimit(2).padding(.horizontal, 9)
                        .frame(minWidth: 34, minHeight: 33)
                        .foregroundColor(i == index ? pine : dim)
                        .background(i == index ? gold : Color.clear, in: Capsule())
                }
            }
        }.buttonStyle(.plain).padding(3).background(panel, in: Capsule())
            .overlay(Capsule().stroke(rule))
    }
}
struct Row: View {
    let label: String, value: String
    init(_ label: String, _ value: String) { self.label = label; self.value = value }
    var body: some View {
        HStack { Text(label).foregroundColor(dim); Spacer(); Text(value).bold().multilineTextAlignment(.trailing) }
    }
}
struct Freeze: View {
    @EnvironmentObject var s: Store
    var body: some View {
        if s.rig.blocked {
            HStack(spacing: 10) {
                Image(systemName: "snowflake").font(.title2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(s.t("blocked")).bold()
                    Text(s.t("cold")).font(.footnote).foregroundColor(.white)
                }
                Spacer()
                Text(s.temperature(s.rig.temp)).bold()
            }.padding(12).foregroundColor(Color(hex: 0xFF994E))
                .background(Color(hex: 0x2B2016), in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(orange.opacity(0.4)))
        }
    }
}

struct ShareItem: Identifiable {
    let id = UUID()
    let value: Any
}
enum Modal: String, Identifiable {
    case settings, pro, zoom
    var id: String { rawValue }
}
struct Bench: View {
    @EnvironmentObject var s: Store
    @State var page = 2
    @State var modal: Modal?
    @State var selected = 1
    @State var item: ShareItem?
    @Environment(\.requestReview) var review
    var volts: some View {
        RigStatusPill(labels: ["12V","24V","48V"], index: [12.0,24,48].firstIndex(of:s.rig.voltage) ?? 0) { i in
            s.rig.voltage = [12,24,48][i]
        }.fixedSize()
    }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image("rigvolt_brand").resizable().scaledToFill().scaleEffect(1.7)
                    .frame(width: 36,height: 38).clipShape(RoundedRectangle(cornerRadius: 10))
                Text("RigVolt").font(.custom("Inter-Bold",size: 24)).padding(.leading,-10)
                Spacer()
                Button { modal = .pro } label: {
                    Image(systemName: "crown").foregroundColor(gold).padding(9).background(gold.opacity(0.1), in: Circle())
                }.accessibilityLabel("RigVolt Pro")
                Button { item = ShareItem(value:specCard(s)) } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel(s.t("share"))
                Button { modal = .settings } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel(s.t("settings"))
            }.font(.title3).padding(.horizontal,16).padding(.vertical,10).buttonStyle(.plain)
            HStack {
                Text(s.t(page == 2 ? "system" : tabs[page])).font(.custom("Inter-Bold",size:22))
                    .lineLimit(2).minimumScaleFactor(0.74)
                Spacer()
                volts
            }.padding(.horizontal,16).padding(.bottom,12)
            ScrollView {
                VStack(spacing: 14) {
                    if page != 2 { Freeze() }
                    switch page {
                    case 0: LoadScreen()
                    case 1: WireScreen { modal = .pro }
                    default: schematic
                    }
                    if page != 0 {
                        Button { pdf() } label: {
                            Label(s.t("schedule") + " · PDF  /  Pro",systemImage:"doc.richtext")
                                .frame(maxWidth:.infinity).padding(.vertical,6)
                        }.buttonStyle(.borderedProminent).foregroundColor(pine)
                    }
                }.padding(.horizontal,16).padding(.bottom,20).frame(maxWidth:650)
            }.scrollDismissesKeyboard(.immediately).id(page)
            HStack(spacing: 0) {
                ForEach(tabs.indices,id:\.self) { i in
                    Button { page = i } label: {
                        VStack(spacing: 6) {
                            Image(systemName: symbols[i]).font(.title3)
                            Text(s.t(tabs[i])).font(.system(size:12,weight:.semibold)).minimumScaleFactor(0.7).lineLimit(2)
                        }.foregroundColor(page == i ? gold : dim).frame(maxWidth:.infinity,minHeight:58)
                    }
                }
            }.padding(.vertical,4).background(panel).overlay(alignment:.top) { rule.frame(height:1) }
        }.background(pine.ignoresSafeArea()).font(.custom("Inter-Medium",size:15)).tint(gold)
            .sheet(item:$modal) { mode in sheet(mode) }
            .sheet(item:$item) { shared in ActivitySheet(item:shared.value) }
            .alert("RigVolt", isPresented: Binding(get:{ s.notice != nil && modal == nil }, set:{ if !$0 { s.notice = nil } })) {
                Button(s.t("done")) { s.notice = nil }
            } message: { Text(s.t(s.notice ?? "")) }
    }

    @ViewBuilder var schematic: some View {
        Diagram(selected:$selected) { modal = .zoom }
        let run = s.rig.runs[selected]
        HStack {
            Text(s.t("wire_tab")).font(.headline)
            Spacer()
            Menu {
                ForEach(0..<5,id:\.self) { i in Button(s.t(branches[i])) { selected = i } }
            } label: { HStack { Text(s.title(run)); Image(systemName:"chevron.down") }.font(.footnote).foregroundColor(dim) }
        }
        Results(run:run)
        Freeze()
        Panel {
            Stepper(s.t("one_way") + " · " + s.distance(run.feet),value:$s.rig.lengths[selected],
                    in:0.25...500,step: (s.metric ? 0.25 : 1) / s.scale)
            Row(s.t("round_trip") + " 2×", s.distance(run.feet * 2))
            Row(s.t("current"),num(run.amps) + " A · " + num(run.voltage) + " V")
            if let x = run.solution {
                Row(s.t("drop"),num(x.drop,4) + " V · " + num(x.loss,3) + " W")
                Row(s.t(run.marine ? "marine" : "auto_wire"),num(x.limit,3) + " A · ≤ 3%")
            }
            Button(s.t("save")) {
                if s.rig.canSave(s.pro) { s.rig.schedule.append(run); page = 1 } else { modal = .pro }
            }.disabled(run.solution == nil)
            Text(s.t("protect")).foregroundColor(gold)
            Text(s.t("verify")).font(.footnote).foregroundColor(dim)
        }
    }
    func pdf() {
        guard s.pro else { modal = .pro; return }
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("RigVolt.pdf")
            try wiringPDF(s).write(to:url, options:.atomic)
            item = ShareItem(value:url)
        } catch { s.notice = "fileerror" }
    }
    func sheet(_ mode: Modal) -> some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Text(mode == .pro ? "♛ RigVolt Pro" : s.t(mode == .zoom ? "system" : "settings")).font(.title2.bold())
                    Spacer()
                    Button(s.t("done")) { modal = nil }
                }
                switch mode {
                case .zoom:
                    ScrollView([.horizontal,.vertical]) {
                        Diagram(selected:$selected) { modal = nil }.frame(width:730)
                    }
                    Results(run:s.rig.runs[selected])
                    Freeze()
                case .settings: settings
                default:
                    Panel {
                        Text(s.t("benefits"))
                        if s.pro { Text(s.t("forever")).foregroundColor(green) }
                        else {
                            Button(s.t("unlock") + (s.product.map { " · " + $0.displayPrice } ?? "")) {
                                Task { await s.buy() }
                            }.buttonStyle(.borderedProminent).foregroundColor(pine).disabled(s.busy)
                        }
                    }
                }
                if mode != .zoom {
                    Button(s.t("restore")) { Task { await s.restore() } }.disabled(s.busy)
                    if mode == .settings { Button(s.t("rate")) { review() } }
                    if mode == .pro { PrivacyButton() }
                }
                if let key = s.notice { Text(s.t(key)).foregroundColor(gold) }
            }.padding()
        }.background(pine.ignoresSafeArea()).tint(gold).onDisappear { s.notice = nil }
    }
    var settings: some View {
        Panel {
            Menu {
                ForEach(languages.indices,id:\.self) { i in Button(languageNames[i]) { s.lang = languages[i] } }
            } label: { Row(s.t("language"),languageNames[languages.firstIndex(of:s.lang) ?? 0] + " ⌄") }
            PrivacyButton()
            HStack { Text(s.t("length")); Spacer()
                RigStatusPill(labels:["ft","m"], index:s.metric ? 1 : 0) { s.metric = $0 == 1 }
            }
            HStack { Text(s.t("temperature")); Spacer()
                RigStatusPill(labels:["°C","°F"], index:s.rig.fahrenheit ? 1 : 0) { s.rig.fahrenheit = $0 == 1 }
            }
            HStack { Text(s.t("voltage")); Spacer(); volts }
        }
    }
}
