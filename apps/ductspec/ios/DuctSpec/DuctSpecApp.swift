import SwiftUI
import StoreKit
import SafariServices

extension Color {
    init(rgb:Int) {
        self.init(red:Double(rgb >> 16)/255,green:Double((rgb >> 8)&255)/255,blue:Double(rgb&255)/255)
    }
    static let slate = Color(rgb:0x0B1220), panel = Color(rgb:0x131E31), rule = Color(rgb:0x1E2D45)
    static let ice = Color(rgb:0x06B6D4), copper = Color(rgb:0xF97316), mintZone = Color(rgb:0x10B981)
    static let light = Color(rgb:0x57E6FF), soft = Color(rgb:0xA2B4CC)
}
extension View {
    func panel() -> some View {
        padding(15).frame(maxWidth:.infinity).background(Color.panel,in:RoundedRectangle(cornerRadius:19))
            .overlay(RoundedRectangle(cornerRadius:19).stroke(Color.rule))
    }
    func digits(_ size:CGFloat = 21) -> some View {
        font(.system(size:size,weight:.bold,design:.monospaced)).lineLimit(1).minimumScaleFactor(0.45)
    }
    func chip(_ on:Bool = false) -> some View {
        padding(.horizontal,11).padding(.vertical,9).foregroundColor(on ? .light : .white)
            .background(on ? Color.ice.opacity(0.16) : Color.rule,in:RoundedRectangle(cornerRadius:10))
            .overlay(RoundedRectangle(cornerRadius:10).stroke(on ? Color.ice : Color.rule))
    }
}
struct DuctStatusPill:View {
    let text:String
    var good = true
    var body:some View {
        Text(text).font(.caption.bold()).foregroundColor(good ? Color(rgb:0x46E5AE) : .copper)
            .padding(.horizontal,9).padding(.vertical,4)
            .background((good ? Color.mintZone : .copper).opacity(0.14),in:Capsule())
    }
}
struct Field:View {
    @EnvironmentObject var s:Store
    let key:String
    init(_ key:String) { self.key = key }
    @State private var draft = ""
    @FocusState private var editing:Bool
    var body:some View {
        let u = scale(key,s.system)
        let x = s.v[key] ?? .nan
        let number = u.number(x,4).replacingOccurrences(of:#"\.?0+$"#,with:"",options:.regularExpression)
        HStack {
            Text(s.t(key)).foregroundColor(.soft)
            Spacer()
            TextField("—",text:Binding(get:{ editing ? draft : number },set:{ value in
                draft = String(value.prefix(14))
                s.set(key,u.base(Double(draft.replacingOccurrences(of:",",with:".")) ?? .nan))
            }))
            .keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing).digits(17)
            .frame(width:94).padding(8).background(Color.slate,in:RoundedRectangle(cornerRadius:9))
            .focused($editing).accessibilityLabel(s.t(key))
            .onChange(of:editing) { if $0 { draft = number } }
            .onChange(of:s.system) { _ in editing = false }
            Text(u.unit).font(.caption).foregroundColor(.soft)
        }
    }
}
struct UnitsMenu:View {
    @EnvironmentObject var s:Store
    var body:some View {
        Menu {
            ForEach(systems.indices,id:\.self) { i in Button(systems[i]) { s.system = i } }
        } label: { Text(systems[s.system]+"  ﹀").font(.caption.bold()).chip() }
    }
}
enum Modal: String,Identifiable {
    case settings, pro, edit, air, share, privacy
    var id:String { rawValue }
}
struct Browser:UIViewControllerRepresentable {
    let url:URL
    func makeUIViewController(context:Context) -> SFSafariViewController { SFSafariViewController(url:url) }
    func updateUIViewController(_ vc:SFSafariViewController,context:Context) {}
}
struct ShareView:UIViewControllerRepresentable {
    let item:Any
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[item],applicationActivities:nil)
    }
    func updateUIViewController(_ vc:UIActivityViewController,context:Context) {}
}
@main struct DuctSpecApp:App {
    @StateObject private var s = Store()
    var body:some Scene {
        WindowGroup {
            Dashboard().environmentObject(s).preferredColorScheme(.dark)
                .task { await s.listen() }
                .task { await s.refresh(); await s.loadProduct() }
        }
    }
}

struct Dashboard:View {
    @EnvironmentObject var s:Store
    @Environment(\.requestReview) private var requestReview
    @State private var review = false
    @State private var modal:Modal?
    @State private var page = 0
    @State private var shared:Any?
    @State private var web = false
    let tabs = ["charge","duct","reports"]
    let icons = ["gauge","shippingbox","doc.text"]
    func share(_ job:Job?,_ kind:String = "png") {
        guard let job else { s.notice = "invalid"; return }
        guard s.pro || kind == "png" else { modal = .pro; return }
        do {
            shared = try Export.file(job,kind,s.system,s.include,s.t)
            modal = .share
        } catch { s.notice = "fileerror" }
    }
    var header:some View {
        HStack(spacing:13) {
            Image("ductspec_brand").resizable().frame(width:36,height:36).cornerRadius(9)
            (Text("Duct")+Text("Spec").foregroundColor(.light)).font(.custom("Inter-Bold",size:24))
                .lineLimit(1).minimumScaleFactor(0.65)
            Spacer(minLength:0)
            Button { modal = .pro } label: { Image(systemName:"crown").foregroundColor(.copper) }.accessibilityLabel("Pro")
            Button { share(s.snapshot()) } label: { Image(systemName:"square.and.arrow.up") }.accessibilityLabel(s.t("share"))
            Button { modal = .settings } label: { Image(systemName:"gearshape") }.accessibilityLabel(s.t("settings"))
        }.font(.title3).padding(.horizontal,16).frame(height:58)
    }
    var chips:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack {
                ForEach(fluids.indices,id:\.self) { i in
                    Button {
                        if s.pro || i == 0 || i == 2 { s.fluid = fluids[i] } else { modal = .pro }
                    } label: {
                        HStack(spacing:5) {
                            Text(fluids[i])
                            if i<2 { Text("A2L").font(.caption2.bold()).foregroundColor(.copper) }
                            if i != 0 && i != 2 && !s.pro { Image(systemName:"lock.fill").font(.caption2) }
                        }.chip(s.fluid == fluids[i])
                    }
                }
            }.padding(.horizontal,15).padding(.vertical,2)
        }
    }
    var body:some View {
        VStack(spacing:0) {
            header
            if page == 0 { chips }
            ScrollView {
                VStack(spacing:14) {
                    switch page {
                    case 0: ChargeScreen(modal:$modal)
                    case 1: DuctScreen()
                    default: ReportsScreen(modal:$modal,share:share)
                    }
                }.padding(14)
            }.id(page).scrollDismissesKeyboard(.interactively)
            HStack(spacing:0) {
                ForEach(tabs.indices,id:\.self) { i in
                    Button { page = i } label: {
                        VStack(spacing:5) {
                            Image(systemName:icons[i]).font(.title3)
                            Text(s.t(tabs[i])).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.7)
                        }.frame(maxWidth:.infinity).foregroundColor(page == i ? .light : .soft)
                    }
                }
            }.padding(.vertical,11).background(Color.panel)
        }
        .sheet(item:$modal) { item in
            if item == .share, let shared { ShareView(item:shared) }
            else {
                ScrollView {
                    VStack(spacing:18) {
                        HStack {
                            Text(item == .pro ? "DuctSpec Pro" : s.t(item.rawValue)).font(.title2.bold())
                            Spacer()
                            Button(s.t("done")) { modal = nil }.foregroundColor(.light)
                        }
                        switch item {
                        case .settings: settings
                        case .pro: paywall
                        case .edit: ChargeFields()
                        case .air: AirFields()
                        default: EmptyView()
                        }
                    }.padding(20)
                }.scrollDismissesKeyboard(.interactively)
                .background(Color.slate).presentationDetents([.medium,.large])
                .sheet(isPresented:$web) {
                    if let url = URL(string:privacyURL+s.lang) { Browser(url:url) }
                }
                .alert(s.t("review"),isPresented:$review) {
                    Button(s.t("rate")) { requestReview() }
                    Button(s.t("cancel"),role:.cancel) {}
                }
                .alert("DuctSpec",isPresented:notice(true)) { Button(s.t("done")) { s.notice = nil } }
                    message: { Text(s.t(s.notice ?? "")) }
            }
        }
        .alert("DuctSpec",isPresented:notice(false)) { Button(s.t("done")) { s.notice = nil } }
            message: { Text(s.t(s.notice ?? "")) }
        .background(Color.slate.ignoresSafeArea()).foregroundColor(.white)
        .font(.custom("Inter-Medium",size:15)).buttonStyle(.plain).tint(.ice)
        .environment(\.locale,Locale(identifier:s.lang))
    }
    func notice(_ inSheet:Bool) -> Binding<Bool> {
        Binding(get:{ (modal != nil) == inSheet && s.notice != nil },set:{ if !$0 { s.notice = nil } })
    }
    var privacy:some View {
        Button(s.t("privacy")) { web = true }.foregroundColor(.light)
    }
    var restore:some View {
        Button(s.t("restore")) { Task { await s.restore() } }.disabled(s.busy)
    }
    var settings:some View {
        VStack(spacing:22) {
            HStack {
                Text(s.t("language")); Spacer()
                Menu(languageNames[languages.firstIndex(of:s.lang) ?? 0]) {
                    ForEach(languages.indices,id:\.self) { i in Button(languageNames[i]) { s.lang = languages[i] } }
                }.foregroundColor(.light)
            }
            privacy.frame(maxWidth:.infinity,alignment:.leading)
            HStack { Text(s.t("units")); Spacer(); UnitsMenu() }
            if s.pro { Field("elevation") }
            else { Button(s.t("elevation")+"  ·  Pro") { modal = .pro } }
            restore
            Button(s.t("rate")) { review = true }
        }.panel()
    }
    var paywall:some View {
        VStack(spacing:22) {
            Image(systemName:"crown").font(.largeTitle).foregroundColor(.copper)
            Text(s.t("benefits")).multilineTextAlignment(.center)
            if s.pro { DuctStatusPill(text:s.t("forever")) }
            else {
                Button {
                    Task { if s.product == nil { await s.loadProduct() } else { await s.buy() } }
                } label: {
                    Text(s.product.map { s.t("unlock")+" · "+$0.displayPrice } ?? s.t("storeerror")).chip(true)
                }.disabled(s.busy)
            }
            restore
            HStack {
                privacy
                if let url = URL(string:"https://www.apple.com/legal/internet-services/itunes/dev/stdeula/") {
                    Link(s.t("terms"),destination:url)
                }
            }.font(.caption)
        }.panel()
    }
}
