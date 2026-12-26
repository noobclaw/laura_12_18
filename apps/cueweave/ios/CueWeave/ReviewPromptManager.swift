import SwiftUI
import StoreKit

struct ReviewPromptManager: ViewModifier {
    @AppStorage("reviewDate") var last = 0.0
    @Environment(\.requestReview) var review
    @Environment(\.openURL) var openURL
    @EnvironmentObject var studio: Studio
    @State private var visible = false
    nonisolated static func eligible(last: Double, now: Double) -> Bool { last == 0 || now-last >= 30*86400 }
    func body(content: Content) -> some View {
        content.onChange(of:studio.reviewEvent) { _ in
            let now = Date().timeIntervalSince1970
            if Self.eligible(last:last, now:now) { last = now; visible = true }
        }.confirmationDialog(studio.t("review_title"),isPresented:$visible,titleVisibility:.visible) {
            Button(studio.t("rate")) { review() }
            Button(studio.t("feedback")) {
                let address = Bundle.main.object(forInfoDictionaryKey:"CueWeaveFeedbackEmail") as? String ?? ""
                if let url = URL(string:"mailto:\(address)?subject=CueWeave%20Feedback") { openURL(url) }
            }
            Button(studio.t("later"),role:.cancel) {}
        }
    }
}
