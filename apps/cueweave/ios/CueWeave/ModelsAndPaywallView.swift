import SwiftUI
import Speech
import StoreKit

struct ProCard: View {
    @EnvironmentObject var studio: Studio
    @EnvironmentObject var store: StoreManager
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack { Image("cueweave_brand").resizable().frame(width:24,height:24).cornerRadius(6); Text("CueWeave").bold() }
            Text(studio.t("pro")).font(.deck(30,true))
            HStack {
                if let product = store.product { Text(product.displayPrice).font(.deck(27,true)) }
                Text(studio.t("once")).font(.deck(13)).foregroundColor(.muted)
            }
            ForEach(["unlimited","watermark","no_sub"],id:\.self) { key in
                HStack {
                    Image(systemName:"checkmark").foregroundColor(.cinema)
                    Text(studio.t(key))
                }
            }
            Divider()
            Text(studio.t("free_limit")).font(.deck(13)).foregroundColor(.muted)
            Button { Task { await store.buy() } } label: {
                Text(studio.t(store.pro ? "unlocked" : "unlock")).cta()
            }.buttonStyle(.plain).disabled(store.pro)
        }.padding(20).background(alignment:.topTrailing) {
            Canvas { context,size in
                for i in 0...36 {
                    var path = Path()
                    let d = CGFloat(i)*2
                    path.move(to:CGPoint(x:size.width*0.38,y:150+d))
                    path.addCurve(to:CGPoint(x:size.width+20,y:d-20),
                                  control1:CGPoint(x:size.width*0.68,y:d-68),
                                  control2:CGPoint(x:size.width*0.66,y:142+d))
                    context.stroke(path,with:.color(.cinema.opacity(0.32)),lineWidth:0.8)
                }
            }.clipped().cornerRadius(18)
        }.panel(Color(rgb:0x231C22),border:.cinema.opacity(0.5))
    }
}
struct ModelsAndPaywallView: View {
    @EnvironmentObject var studio: Studio
    @EnvironmentObject var store: StoreManager
    @EnvironmentObject var models: ModelManager
    private var available: Bool {
        SFSpeechRecognizer(locale:Locale(identifier:studio.language))?.supportsOnDeviceRecognition == true
    }
    private func model(_ variant: WhisperVariant?) -> some View {
        let id = variant?.id ?? "instant"
        let selected = studio.engine == id
        let installed = variant?.cached != nil
        return HStack(spacing:14) {
            Image(systemName:variant == nil ? "waveform" : "cpu").font(.title2).foregroundColor(selected ? .cinema : .titanium)
            VStack(alignment:.leading,spacing:7) {
                Text(variant?.label ?? studio.t("instant")).font(.deck(16,true))
                if let variant {
                    Text(variant.bytesLabel+" · "+studio.t("langs")+(installed ? " · "+studio.t("offline") : ""))
                        .font(.deck(12)).foregroundColor(.muted)
                    if models.downloading == variant { ProgressView(value:models.progress) }
                } else {
                    Text(studio.t(available ? "ready" : "unavailable")+" · 0 MB").font(.deck(12)).foregroundColor(.amber)
                }
            }
            Spacer()
            if selected { Image(systemName:"checkmark.circle.fill").foregroundColor(.cinema) }
            if let variant {
                Button {
                    if installed {
                        if selected { studio.engine = "instant" }
                        models.delete(variant)
                    } else if models.downloading == variant { models.cancel() }
                    else { models.download(variant) }
                } label: {
                    Image(systemName:installed ? "trash" : models.downloading == variant ? "xmark" : "arrow.down.to.line")
                        .padding(6)
                }
            }
        }.padding(16).frame(minHeight:78)
        .panel(selected ? Color(rgb:0x281C1E) : .deck,border:selected ? .cinema : .edge)
        .contentShape(Rectangle()).onTapGesture {
            if variant == nil || installed { studio.engine = id }
            else if let variant { models.download(variant) }
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14) {
                Text(studio.t("speech")).font(.deck(20,true))
                model(nil)
                ForEach(WhisperVariant.allCases) { variant in model(variant) }
                Label(studio.t("private_video"),systemImage:"lock").font(.deck(13)).foregroundColor(.muted)
                ProCard().padding(.top,6)
                HStack {
                    Button(studio.t("restore")) { Task { await store.restore() } }
                    Text("·")
                    Link(studio.t("privacy"),destination:privacyURL)
                }.font(.deck(13)).frame(maxWidth:.infinity).padding()
            }.padding(20)
        }.background(Color.obsidian.ignoresSafeArea()).navigationTitle(studio.t("models")).navigationBarTitleDisplayMode(.inline)
    }
}
