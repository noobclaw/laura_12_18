import SwiftUI
import UIKit
import StoreKit

let languages = ["en","zh-Hans","zh-Hant","es","de","fr","ja","ko","pt","it"]
let languageNames = ["English","简体中文","繁體中文","Español","Deutsch","Français","日本語","한국어","Português","Italiano"]
let sku = "com.lauraco.rigvolt.pro_unlock"

@MainActor final class Store: ObservableObject {
    @Published var rig = Rig() {
        didSet {
            if let bytes = try? JSONEncoder().encode(rig) {
                UserDefaults.standard.set(bytes, forKey: "rig")
            }
        }
    }
    var unit: String { metric ? "m" : "ft" }
    var scale: Double { metric ? 0.3048 : 1 }
    func distance(_ feet: Double) -> String { num(feet * scale) + " " + unit }
    func temperature(_ c: Int) -> String { rig.fahrenheit ? "\(c * 9 / 5 + 32)°F" : "\(c)°C" }
    func title(_ r: Run) -> String { r.name.isEmpty ? t(branches[r.branch]) : r.name }

    @Published var lang: String {
        didSet { UserDefaults.standard.set(lang,forKey:"lang") }
    }
    @Published var metric = UserDefaults.standard.bool(forKey:"metric") {
        didSet { UserDefaults.standard.set(metric,forKey:"metric") }
    }
    @Published var notice: String?
    @Published private(set) var pro = UserDefaults.standard.bool(forKey:"pro")
    @Published var busy = false
    @Published var product: Product?
    var privacy: URL { URL(string:"https://256btc.com/privacy/rigvolt/?lang=" + lang)! }
    init() {
        let initial = Bundle.preferredLocalizations(from:languages).first ?? "en"
        let chosen = UserDefaults.standard.string(forKey:"lang") ?? initial
        lang = languages.contains(chosen) ? chosen : "en"
        if let bytes = UserDefaults.standard.data(forKey: "rig"),
           let saved = try? JSONDecoder().decode(Rig.self, from: bytes),
           saved.lengths.count == 5, branches.indices.contains(saved.draft.branch),
           saved.schedule.allSatisfy({ branches.indices.contains($0.branch) }) {
            rig = saved
        }
    }
    func t(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource:lang,ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return bundle.localizedString(forKey:key,value:key,table:nil)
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
        product = try? await Product.products(for: ["com.lauraco.rigvolt.pro_unlock"]).first { $0.type == .nonConsumable }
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
