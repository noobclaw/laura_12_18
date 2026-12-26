import SwiftUI
import StoreKit

struct SettingsView: View {
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var store: StoreManager
    @Environment(\.requestReview) var requestReview
    @AppStorage("night") var night = false
    var body: some View {
        Form {
            Section {
                NavigationLink { VoicesAndPaywallView() } label: {
                    VStack(alignment:.leading,spacing:9) {
                        Text(lib.t(store.pro ? "active_pro":"pro")).font(.editorial(26))
                        Label(lib.t("voices"),systemImage:"waveform")
                    }.foregroundStyle(.white).padding(.vertical,10)
                }.listRowBackground(Color.forest)
            }
            Section {
                Picker(lib.t("language"),selection:Binding(get:{lib.localeID},set:{ lib.shelf.language = $0; lib.save() })) {
                    ForEach(languages,id:\.self) { Text(languageName($0)).tag($0) }
                }
                Link(lib.t("privacy"),destination:privacyURL)
            }
            Section(lib.t("defaults")) {
                Toggle(lib.t("headers"),isOn:$lib.shelf.defaults.margins)
                Toggle(lib.t("citations"),isOn:$lib.shelf.defaults.citations)
                Toggle(lib.t("numbers"),isOn:$lib.shelf.defaults.numbers)
                Toggle(lib.t("dark_mode"),isOn:$night)
            }
            Section {
                Button(lib.t("rate")) { requestReview() }
                Button(lib.t("restore")) { Task { await store.restore() } }
                LabeledContent(lib.t("about"),value:"LeafVox 1.0")
            }
        }.scrollContentBackground(.hidden).background(Color.paper).navigationTitle(lib.t("settings"))
            .toolbar(.visible,for:.navigationBar)
            .onChange(of:lib.shelf.defaults) { _,_ in lib.save() }
            .alert(lib.t("error_message"),isPresented:$store.failed) {}
    }
}
