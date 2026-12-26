import SwiftUI
import StoreKit

let privacyURL = URL(string:"https://256btc.com/privacy/")!
struct VoicesAndPaywallView: View {
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: SystemSpeechEngine
    @EnvironmentObject var studio: KokoroStudioEngine
    @EnvironmentObject var store: StoreManager
    @Environment(\.dismiss) var dismiss
    var eligible: Bool { player.doc.lockedLanguage.hasPrefix("en") && (store.pro || player.doc.canPreview) }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                Text(lib.t("voices")).font(.editorial(34))
                Text(lib.t("airplane")).foregroundStyle(.secondary)
                VStack(spacing:14) {
                    Button { player.edit { $0.studio = false } } label: {
                        choice("speaker.wave.2",lib.t("system_voice"),lib.t("included"),!player.doc.studio)
                    }
                    Divider()
                    HStack {
                        Button {
                            if studio.ready { player.edit { $0.studio = true } }
                            else { studio.download() }
                        } label: {
                            choice("waveform","Kokoro-82M Studio Neural","≈98 MB · "+lib.t(studio.ready ? "offline":"english_only"),player.doc.studio && studio.ready)
                        }.disabled(!eligible || studio.loading)
                        if studio.loading {
                            ProgressView()
                            Button(lib.t("cancel")) { studio.cancel() }
                        } else if studio.ready {
                            Button {
                                player.pause(); player.doc.studio = false; lib.save()
                                Task { await studio.clear() }
                            } label: { Image(systemName:"trash") }.accessibilityLabel(lib.t("remove_pack"))
                        } else {
                            Button { studio.download() } label: { Image(systemName:"icloud.and.arrow.down") }
                                .disabled(!eligible).accessibilityLabel(lib.t("download"))
                        }
                    }
                    Picker(lib.t("speech"),selection:Binding(get:{player.doc.lockedLanguage},set:{ tag in
                        player.edit { $0.lockedLanguage = tag; $0.studio = false }
                    })) {
                        ForEach(speechTags,id:\.self) { Text(languageName($0)).tag($0) }
                    }.pickerStyle(.menu)
                }.panel()
                if studio.failed { Text(lib.t("error_message")).foregroundStyle(.red) }
                VStack(alignment:.leading,spacing:15) {
                    Label("LeafVox",systemImage:"leaf.fill").font(.editorial(18)).foregroundStyle(.orange)
                    Text(lib.t(store.pro ? "active_pro":"pro")).font(.editorial(31))
                    if !store.pro {
                        HStack {
                            Text(store.product?.displayPrice ?? lib.t("not_available")).font(.inter(store.product == nil ? 17:34,true))
                            Text(lib.t("once")).foregroundStyle(.orange)
                        }
                        Text(lib.t("compare")).font(.inter(13))
                    }
                    Divider().overlay(.white.opacity(0.3))
                    ForEach([lib.t("unlimited"),"Kokoro Studio",lib.t("layout")+" · "+lib.t("clean")],id:\.self) {
                        Label($0,systemImage:"checkmark").tint(.orange)
                    }
                    if !store.pro {
                        Button { Task { await store.buy() } } label: {
                            Text(lib.t("unlock")).font(.inter(16,true)).frame(maxWidth:.infinity).padding()
                                .foregroundStyle(Color(hex:0x14453D)).background(Color(hex:0xF7F4EC),in:Capsule())
                        }.disabled(store.product == nil)
                        Text(lib.t("preview")).font(.inter(12))
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(22).foregroundStyle(.white)
                    .background(alignment:.topTrailing) { Etching().frame(width:133,height:180).opacity(0.65) }
                    .background(Color.forest,in:RoundedRectangle(cornerRadius:24))
                HStack {
                    Spacer(); Button(lib.t("restore")) { Task { await store.restore() } }
                    Divider(); Link(lib.t("privacy"),destination:privacyURL); Spacer()
                }.font(.inter(13))
            }.padding(18)
        }.background(Color.paper).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(lib.t("done")) { dismiss() } }
            .alert(lib.t("error_message"),isPresented:$store.failed) {}
    }
    func choice(_ icon: String,_ label: String,_ subtitle: String,_ selected: Bool) -> some View {
        HStack(spacing:12) {
            Image(systemName:icon).font(.title3).capsule()
            VStack(alignment:.leading,spacing:5) {
                Text(label).font(.inter(15,true)).foregroundStyle(Color.ink)
                Text(subtitle).font(.inter(12)).foregroundStyle(.secondary)
            }
            Spacer()
            if selected { Image(systemName:"checkmark.circle.fill").font(.title3) }
        }.multilineTextAlignment(.leading)
    }
}
