import SwiftUI
import StoreKit

struct SettingsView: View {
    @EnvironmentObject var studio: Studio
    @EnvironmentObject var store: StoreManager
    @Environment(\.requestReview) private var review
    @AppStorage("fps") private var fps = 0
    @AppStorage("preset") private var preset = "gold"
    var body: some View {
        List {
            Button { studio.path.append(.models) } label: {
                HStack {
                    Image("cueweave_brand").resizable().frame(width:54,height:54).cornerRadius(12)
                    VStack(alignment:.leading,spacing:4) {
                        Text(studio.t(store.pro ? "unlocked" : "pro")).font(.deck(19,true))
                        Text(studio.t("models")).foregroundColor(.muted)
                    }
                    Spacer()
                    Image(systemName:"chevron.right")
                }.padding(.vertical,6)
            }.listRowBackground(Color.deck)
            Section {
                Picker(studio.t("language"),selection:$studio.language) {
                    ForEach(locales.indices,id:\.self) { i in Text(languageNames[i]).tag(locales[i]) }
                }
                Link(studio.t("privacy"),destination:privacyURL)
                Picker(studio.t("default_fps"),selection:$fps) {
                    Text(studio.t("original")).tag(0)
                    ForEach([24,25,30,60],id:\.self) { value in Text("\(value) FPS").tag(value) }
                }
                Picker(studio.t("caption_style"),selection:$preset) {
                    ForEach(StudioPreset.allCases,id:\.self) { p in Text(studio.t(p.rawValue)).tag(p.rawValue) }
                }
                Button(studio.t("rate")) { review() }
                Button(studio.t("restore")) { Task { await store.restore() } }
                HStack { Text(studio.t("about")); Spacer(); Text("CueWeave 1.0").foregroundColor(.muted) }
            }.listRowBackground(Color.deck)
        }.scrollContentBackground(.hidden).background(Color.obsidian.ignoresSafeArea())
            .navigationTitle(studio.t("settings")).navigationBarTitleDisplayMode(.inline)
    }
}
