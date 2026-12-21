import SwiftUI
import StoreKit

@MainActor final class Store: ObservableObject {
    @Published var lang: String {
        didSet { UserDefaults.standard.set(lang,forKey:"lang") }
    }
    @Published var home = Home()
    @Published var notice: String?
    @Published var pro = UserDefaults.standard.bool(forKey:"pro")
    @Published var busy = false
    @Published var product: Product?
    @Published var panel: Panel?
    @Published var paywall = false
    private var damaged = false
    private let file = URL.applicationSupportDirectory.appending(path:"VaultHome/home.json")
    static func demo() -> Home {
        Home.demo { UIImage(named:$0)?.pngData()?.base64EncodedString() ?? "" }
    }
    init() {
        let code = UserDefaults.standard.string(forKey:"lang") ?? Bundle.preferredLocalizations(from:languages).first ?? "en"
        lang = languages.contains(code) ? code : "en"
        do {
            var dir = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var flags = URLResourceValues()
            flags.isExcludedFromBackup = true
            try dir.setResourceValues(flags)
            if FileManager.default.fileExists(atPath:file.path) {
                home = try JSONDecoder().decode(Home.self,from:Data(contentsOf:file)).checked()
            } else { home = Self.demo() }
        } catch { damaged = true; notice = "fileerror" }
    }
    func t(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource:lang,ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return bundle.localizedString(forKey:key,value:key,table:nil)
    }
    @discardableResult func write(_ next: Home, restoring: Bool = false) -> Bool {
        guard !damaged || restoring else { notice = "fileerror"; return false }
        do {
            let valid = try next.permitted(from:home.items.count,pro:pro || restoring)
            try JSONEncoder().encode(valid).write(to:file,options:[.atomic,.completeFileProtection])
            damaged = false
            home = valid
            return true
        } catch VaultError.limit { paywall = true }
        catch VaultError.invalid { notice = "invalid" }
        catch { notice = "fileerror" }
        return false
    }
    func change(_ body: (inout Home) -> Void) {
        var next = home
        body(&next)
        write(next)
    }
    func open(_ key:String, room:Room? = nil, box:Bin? = nil, item:Item? = nil) {
        if ["add","scan"].contains(key) && home.items.count >= 30 && !pro { paywall = true; return }
        panel = Panel(key:key,room:room,box:box,item:item)
    }
}
struct Panel: Identifiable {
    let id = UUID()
    let key: String
    var room: Room?
    var box: Bin?
    var item: Item?
}

@main struct VaultHomeApp: App {
    @StateObject private var store = Store()
    var body: some Scene {
        WindowGroup {
            Catalog().environmentObject(store)
                .environment(\.locale,Locale(identifier:store.lang))
                .preferredColorScheme(.light)
                .tint(bronze)
                .task { await store.listen() }
                .task { await store.refresh(); await store.loadProduct() }
        }
    }
}
