import SwiftUI
import StoreKit
import SafariServices
import UniformTypeIdentifiers

@MainActor final class GarageStore: ObservableObject {
    @Published var book = Book(cars:[])
    @Published var selected = ""
    @Published var page = ""
    @Published var tab = 0
    @Published var lang = UserDefaults.standard.integer(forKey:"lang")
    @Published var product: Product?
    @Published var pro = false
    @Published var error = ""
    @Published var ask = ""
    @Published var review = false
    @Published var safari = false
    @Published var activity: Export?
    @Published var picking = false
    @Published var entry = false
    @Published var batch: Import?
    var completion: Rule?
    var fuel = false
    var receipt = ""
    var csv = false
    var previous = ""
    var confirm: () -> Void = {}
    var blocked = false
    private let sku = "com.lauraco.carbinder.pro_unlock"
    private let root = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0]
    var t: Strings { Strings(lang) }
    var current: Vehicle? { book.cars.first { $0.name == selected } ?? book.cars.first }
    init() {
        let file = root.appendingPathComponent("garage.cbbackup")
        if FileManager.default.fileExists(atPath:file.path) {
            do { book = try Archive.decode(Data(contentsOf:file)) }
            catch { blocked = true; self.error = "error_data" }
        } else { commit(Book(cars:[demoWithReceipt()])) }
    }
    func commit(_ next: Book, snapshot: Bool = false, select: String? = nil, aha: Bool = false, restoring: Bool = false) {
        do {
            guard !blocked || restoring else { throw Invalid.data }
            let data = try Archive.encode(next)
            if blocked {
                try FileManager.default.copyItem(at:root.appendingPathComponent("garage.cbbackup"),
                    to:root.appendingPathComponent("damaged-\(UUID().uuidString).cbbackup"))
            } else if snapshot {
                try Archive.encode(book).write(to:root.appendingPathComponent("previous.cbbackup"),options:.atomic)
            }
            try data.write(to:root.appendingPathComponent("garage.cbbackup"),options:.atomic)
            blocked = false
            book = next
            if let select { selected = select }
            batch = nil
            page = ""
            entry = false
            if aha { prompt() }
        } catch { self.error = "error_data" }
    }
    func update(_ v: Vehicle,aha: Bool = false) {
        var b = book
        b.put(v)
        commit(b,aha:aha)
    }
    func log(_ fill: Bool = false, _ rule: Rule? = nil) {
        completion = rule
        fuel = fill
        entry = true
    }
    func gate() { previous = page; page = "pro" }
    func back() { page = page == "pro" ? previous : ""; previous = "" }
    func verify(_ key: String,_ action: @escaping () -> Void) { confirm = action; ask = key }
    func prompt() {
        let prefs = UserDefaults.standard
        if Date().timeIntervalSince1970-prefs.double(forKey:"review") >= 30*86400 {
            prefs.set(Date().timeIntervalSince1970,forKey:"review")
            DispatchQueue.main.asyncAfter(deadline:.now()+0.6) { self.review = true }
        }
    }
    func share(_ data: Data?,_ ext: String,_ aha: Bool = false) {
        do {
            guard let data else { throw Invalid.data }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("CarBinder-\(UUID().uuidString).\(ext)")
            try data.write(to:url,options:.atomic)
            activity = Export(url:url,aha:aha)
        } catch { self.error = "error_data" }
    }
    func pick(_ isCSV: Bool) { csv = isCSV; picking = true }
    func load(_ result: Result<URL,Error>) {
        do {
            let url = try result.get()
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            let bytes = try Data(contentsOf:url)
            if csv {
                batch = try CSV.read(String(decoding:bytes,as:UTF8.self),current)
                page = "scan"
            } else { try restore(bytes) }
        } catch { self.error = "error_data" }
    }
    func restore(_ data: Data) throws {
        let next = try Archive.decode(data)
        verify("replace_book") { [weak self] in self?.commit(next,snapshot:true,restoring:true) }
    }
    func undo() {
        do { try restore(Data(contentsOf:root.appendingPathComponent("previous.cbbackup"))) }
        catch { self.error = "error_data" }
    }
    func refresh() async {
        var found = false
        for await value in StoreKit.Transaction.currentEntitlements {
            if case .verified(let tx) = value,tx.productID == sku,tx.revocationDate == nil { found = true }
        }
        pro = found
    }
    func listen() async {
        for await result in StoreKit.Transaction.updates {
            if case .verified(let tx) = result,tx.productID == sku {
                await refresh()
                await tx.finish()
            }
        }
    }
    func connect() async {
        await refresh()
        product = try? await Product.products(for:[sku]).first
    }
    func buy(_ restore: Bool = false) async {
        do {
            if restore { try await AppStore.sync(); await refresh(); return }
            if product == nil { await connect() }
            guard let product else { throw Invalid.data }
            if case .success(let value) = try await product.purchase() {
                guard case .verified(let tx) = value,tx.productID == sku else { throw Invalid.data }
                await refresh()
                await tx.finish()
            }
        } catch { self.error = "unavailable" }
    }
}
struct Export: Identifiable { let url: URL, aha: Bool; var id: URL { url } }
struct ShareController: UIViewControllerRepresentable {
    let file: Export
    let done: () -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems:[file.url],applicationActivities:nil)
        c.completionWithItemsHandler = { _,_,_,_ in
            try? FileManager.default.removeItem(at:file.url)
            if file.aha { done() }
        }
        return c
    }
    func updateUIViewController(_ controller: UIActivityViewController,context: Context) {}
}
struct Safari: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url:URL(string:"https://256btc.com/privacy/")!)
    }
    func updateUIViewController(_ controller: SFSafariViewController,context: Context) {}
}
@main struct CarBinderApp: App {
    @StateObject var store = GarageStore()
    var body: some Scene {
        WindowGroup { RootView().environmentObject(store).preferredColorScheme(.light) }
    }
}
struct RootView: View {
    @EnvironmentObject var m: GarageStore
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scene
    @ViewBuilder private var header: some View {
        let t = m.t
        HStack(spacing:16) {
            if m.page.isEmpty {
                Image("carbinder_brand").resizable().frame(width:34,height:34).clipShape(RoundedRectangle(cornerRadius:9))
                Text("CarBinder").font(.custom("Inter-Bold",size:21))
                Spacer()
                Button { m.page = "share" } label: { Image(systemName:"square.and.arrow.up") }
                    .disabled(m.current == nil).accessibilityLabel(t("share"))
                Button { m.page = "settings" } label: { Image(systemName:"gearshape") }
                    .accessibilityLabel(t("settings"))
                Button { m.gate() } label: { Image(systemName:"crown.fill").foregroundColor(Color(signalRed)) }
                    .accessibilityLabel(t("pro"))
            } else {
                Button { m.back() } label: { Image(systemName:"xmark") }
                Heading(text:t(m.page))
                Spacer()
            }
        }.font(.title3).foregroundColor(Color(asphalt)).padding().background(.white)
    }

    @ViewBuilder private var layout: some View {
        let scrollID: String = "\(m.tab)-\(m.page)-\(m.current?.name ?? "")"
        let locale = Locale(identifier:locales[m.lang])
        VStack(spacing:0) {
            header
            ScrollView {
                LazyVStack(alignment:.leading,spacing:14) { content }.padding()
            }.id(scrollID)
            if m.page.isEmpty { Tabs() }
        }
        .font(.custom("Inter-Medium",size:15)).foregroundColor(Color(asphalt))
        .background(Color(UIColor(rgb:0xF5F6F8))).tint(Color(signalRed))
        .environment(\.locale,locale)
    }

    @ViewBuilder private var presentations: some View {
        layout
            .sheet(isPresented:$m.entry) { if let v = m.current { EntryForm(v:v,rule:m.completion,fill:m.fuel) } }
            .sheet(isPresented:$m.safari) { Safari() }
            .sheet(item:$m.activity) { file in ShareController(file:file) { m.prompt() } }
            .fileImporter(isPresented:$m.picking,allowedContentTypes:[.data],onCompletion:m.load)
    }

    @ViewBuilder private var alerts: some View {
        let t = m.t
        let showError: Binding<Bool> = Binding(get:{ !m.error.isEmpty && !m.entry },set:{ if !$0 { m.error = "" } })
        let showPrompt: Binding<Bool> = Binding(get:{ !m.ask.isEmpty },set:{ if !$0 { m.ask = "" } })
        presentations
            .alert(t(m.error),isPresented:showError) { Button("OK") {} }
            .alert(t(m.ask),isPresented:showPrompt) {
                Button(t("cancel"),role:.cancel) {}
                Button("OK",role:.destructive) { m.confirm() }
            }
            .alert(t("review"),isPresented:$m.review) {
                Button(t("later"),role:.cancel) {}
                Button(t("rate")) { requestReview() }
            }
    }

    var body: some View {
        alerts
            .task { await m.connect() }
            .task { await m.listen() }
            .onChange(of:scene) { value in if value == .active { Task { await m.refresh() } } }
    }

    @ViewBuilder private var selectedTab: some View {
        Switcher()
        if let v = m.current {
            switch m.tab {
            case 0: Dashboard(v:v)
            case 1: Ledger(v:v)
            default: BinderView(v:v)
            }
        } else { DataButtons() }
    }
    @ViewBuilder var content: some View {
        switch m.page {
        case "settings": SettingsPage()
        case "add": VehicleForm(old:nil)
        case "vehicle": VehicleForm(old:m.current)
        case "pro": Paywall()
        case "scan": Scanner()
        case "interval": if let v = m.current,let r = m.completion { IntervalForm(v:v,r:r) }
        case "share": if let v = m.current { CardPage(v:v) }
        case "receipt": Photo(value:m.receipt)
        default: selectedTab
        }
    }
}
struct Tabs: View {
    @EnvironmentObject var m: GarageStore

    @ViewBuilder private func tabButton(_ i: Int) -> some View {
        let icon: String = ["car.fill","book.closed.fill","doc.richtext.fill"][i]
        let key: String = ["garage","ledger","pdf"][i]
        let color: Color = m.tab == i ? Color(signalRed) : Color(steel)
        Button { m.tab = i } label: {
            VStack(spacing:5) {
                Image(systemName:icon).font(.title3)
                Text(m.t(key)).font(.caption)
            }.frame(maxWidth:.infinity).foregroundColor(color)
        }
    }

    var body: some View {
        HStack {
            ForEach(0..<3,id:\.self) { i in tabButton(i) }
        }.padding(.vertical,11).background(.white)
    }
}
