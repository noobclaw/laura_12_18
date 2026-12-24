import SwiftUI
import StoreKit

let languages = ["en","zh-Hans","zh-Hant","ja","ko","de","fr","es","pt-BR","it"]
let languageNames = ["English","简体中文","繁體中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano"]
let sku = "com.lauraco.shiftstub.pro_unlock"
let privacyURL = "https://256btc.com/privacy/"
@MainActor final class Store: ObservableObject {
    @Published var lang:String { didSet { UserDefaults.standard.set(lang, forKey:"lang") } }
    @Published var notice:String?
    @Published var pro = UserDefaults.standard.bool(forKey:"pro")
    @Published var busy = false
    @Published var product:Product?
    @Published private(set) var book = Ledger()
    private var damaged = false
    private let file = URL.applicationSupportDirectory.appending(path:"ShiftStub/ledger.json")
    init() {
        let selected = UserDefaults.standard.string(forKey:"lang") ?? Bundle.preferredLocalizations(from:languages).first ?? "en"
        lang = languages.contains(selected) ? selected : "en"
        do {
            var dir = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at:dir, withIntermediateDirectories:true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
            if FileManager.default.fileExists(atPath:file.path) {
                book = try Ledger.restore(Data(contentsOf:file))
            } else { save(Ledger.sample()) }
        } catch { damaged = true; notice = "fileerror" }
    }
    func t(_ key:String) -> String {
        let bundle = Bundle.main.path(forResource:lang,ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return bundle.localizedString(forKey:key,value:key,table:nil)
    }
    @discardableResult func save(_ next:Ledger, restore:Bool = false) -> Bool {
        guard !damaged || restore else { notice = "fileerror"; return false }
        do {
            try next.validate()
            try next.backup().write(to:file,options:[.atomic,.completeFileProtection])
            book = next
            damaged = false
            return true
        } catch { notice = "fileerror"; return false }
    }
    private func grant(_ value: Bool) {
        pro = value
        UserDefaults.standard.set(value,forKey:"pro")
    }
    private func apply(_ tx: StoreKit.Transaction) async {
        guard tx.productID == sku, tx.productType == .nonConsumable else { return }
        grant(tx.revocationDate == nil)
        await tx.finish()
    }
    func listen() async {
        for await result in StoreKit.Transaction.updates {
            if case .verified(let tx) = result { await apply(tx) }
        }
    }
    func refresh(restoring: Bool = false) async {
        var found = false
        var unverified = false
        for await result in StoreKit.Transaction.currentEntitlements {
            switch result {
            case .verified(let tx):
                if tx.productID == sku && tx.productType == .nonConsumable && tx.revocationDate == nil { found = true }
            case .unverified: unverified = true
            }
        }
        if found { grant(true) }
        else if !unverified { grant(false) }
        if restoring { notice = found ? "forever" : unverified ? "storeerror" : "notfound" }
    }
    func loadProduct() async {
        product = try? await Product.products(for: ["com.lauraco.shiftstub.pro_unlock"]).first { $0.type == .nonConsumable }
    }
    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await AppStore.sync(); await refresh(restoring:true) }
        catch { notice = "storeerror" }
    }
    func buy() async {
        guard !busy && !pro else { return }
        busy = true
        defer { busy = false }
        if product == nil { await loadProduct() }
        guard let product else { notice = "storeerror"; return }
        do {
            switch try await product.purchase() {
            case .success(.verified(let tx)): await apply(tx)
            case .success(.unverified): notice = "storeerror"
            case .pending: notice = "pending"
            case .userCancelled: break
            @unknown default: notice = "storeerror"
            }
        } catch { notice = "storeerror" }
    }
}
