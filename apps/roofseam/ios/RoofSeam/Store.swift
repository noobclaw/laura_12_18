import SwiftUI
import UIKit
import StoreKit

let languages = ["en","zh-Hans","zh-Hant","es","de","fr","ja","ko","pt","it"]
let languageNames = ["English","简体中文","繁體中文","Español","Deutsch","Français","日本語","한국어","Português","Italiano"]
let sku = "com.lauraco.roofseam.pro_unlock"

@MainActor final class Store: ObservableObject {

    @Published var page = 0
    @Published var job = Job() { didSet { persist() } }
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
    private var damaged = false
    private let file = URL.applicationSupportDirectory.appending(path:"RoofSeam/library.json")
    var privacy: URL { URL(string:"https://256btc.com/privacy/roofseam/?lang=" + lang)! }
    init() {
        let initial = Bundle.preferredLocalizations(from:languages).first ?? "en"
        let chosen = UserDefaults.standard.string(forKey:"lang") ?? initial
        lang = languages.contains(chosen) ? chosen : "en"
        do {
            var dir = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
            if FileManager.default.fileExists(atPath:file.path) {

                let data = try Data(contentsOf:file)
                job = try JSONDecoder().decode(Job.self,from:data).validated()
            }
        } catch { damaged = true; notice = "fileerror" }
    }
    func t(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource:lang,ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return bundle.localizedString(forKey:key,value:key,table:nil)
    }
    private func persist() {
        guard !damaged else { return }
        do { try JSONEncoder().encode(job).write(to:file,options:[.atomic,.completeFileProtection]) }
        catch { notice = "fileerror" }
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
        product = try? await Product.products(for: ["com.lauraco.roofseam.pro_unlock"]).first { $0.type == .nonConsumable }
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
