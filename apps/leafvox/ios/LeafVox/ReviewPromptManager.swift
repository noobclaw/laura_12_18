import Combine
import SwiftUI
import StoreKit

@MainActor final class ReviewPromptManager: ObservableObject {
    @Published var show = false
    func milestone(now: Date = Date()) {
        let key = "lastReviewCard"
        if let previous = UserDefaults.standard.object(forKey:key) as? Date,
           now.timeIntervalSince(previous) < 30*86400 { return }
        UserDefaults.standard.set(now,forKey:key)
        show = true
    }
}
struct ReviewCard: ViewModifier {
    @EnvironmentObject var review: ReviewPromptManager
    @EnvironmentObject var library: LibraryStore
    @Environment(\.requestReview) var requestReview
    @Environment(\.openURL) var openURL
    func body(content: Content) -> some View {
        content.confirmationDialog(library.t("milestone"),isPresented:$review.show,titleVisibility:.visible) {
            Button(library.t("rate")) { requestReview() }
            Button(library.t("feedback")) { openURL(URL(string:"mailto:support@256btc.com?subject=LeafVox")!) }
            Button(library.t("later"),role:.cancel) {}
        }
    }
}
