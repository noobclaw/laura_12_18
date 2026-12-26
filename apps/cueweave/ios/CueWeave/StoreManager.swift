import SwiftUI
import StoreKit

@MainActor
final class StoreManager: ObservableObject {
    static let sku = "com.lauraco.cueweave.pro"
    @Published var product: Product?
    @Published var pro = UserDefaults.standard.bool(forKey:"pro")
    @Published var notice: String?
    private var observer: Task<Void,Never>?
    init() {
        observer = Task { [weak self] in
            for await value in StoreKit.Transaction.updates {
                if case .verified(let item) = value, item.productID == Self.sku {
                    await self?.refresh()
                    await item.finish()
                }
            }
        }
        Task { await refresh() }
    }
    deinit { observer?.cancel() }
    func refresh() async {
        var valid = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let item) = result, item.productID == Self.sku,
               item.revocationDate == nil { valid = true }
        }
        pro = valid
        UserDefaults.standard.set(valid,forKey:"pro")
        product = try? await Product.products(for:[Self.sku]).first
    }
    func buy() async {
        if product == nil { await refresh() }
        guard let product else { notice = "store_error"; return }
        do {
            switch try await product.purchase() {
            case .success(.verified(let item)):
                await refresh()
                await item.finish()
                notice = pro ? "unlocked" : "store_error"
            case .pending: notice = "pending"
            case .userCancelled: break
            default: notice = "store_error"
            }
        } catch { notice = "store_error" }
    }
    func restore() async {
        do {
            try await AppStore.sync()
            await refresh()
            notice = pro ? "unlocked" : "no_purchase"
        } catch { notice = "store_error" }
    }
}
