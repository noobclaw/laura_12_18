import Combine
import StoreKit

@MainActor final class StoreManager: ObservableObject {
    static let productID = "com.lauraco.leafvox.pro"
    @Published private(set) var product: Product?
    @Published private(set) var pro = false
    @Published var failed = false
    func observe() async {
        await refresh()
        do { product = try await Product.products(for:[Self.productID]).first }
        catch { product = nil }
        for await update in StoreKit.Transaction.updates {
            if case let .verified(tx) = update, tx.productID == Self.productID {
                await refresh(); await tx.finish()
            }
        }
    }
    func refresh() async {
        var found = false
        for await result in StoreKit.Transaction.currentEntitlements {
            if case let .verified(tx) = result, tx.productID == Self.productID, tx.revocationDate == nil {
                found = true
            }
        }
        pro = found
    }
    func buy() async {
        do {
            guard let product else { failed = true; return }
            switch try await product.purchase() {
            case .success(.verified(let tx)): await refresh(); await tx.finish()
            case .success(.unverified): failed = true
            default: break
            }
        } catch { failed = true }
    }
    func restore() async {
        do { try await AppStore.sync(); await refresh() } catch { failed = true }
    }
}
