import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import StoreKit
import SafariServices

struct Safari:UIViewControllerRepresentable {
    func makeUIViewController(context:Context)->SFSafariViewController {
        SFSafariViewController(url:URL(string:privacyURL)!)
    }
    func updateUIViewController(_ controller:SFSafariViewController,context:Context) {}
}
struct ShareSheet:UIViewControllerRepresentable {
    let file:URL
    func makeUIViewController(context:Context)->UIActivityViewController {
        UIActivityViewController(activityItems:[file],applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}

struct Panels:View {
    @ObservedObject var d:Deck
    @ObservedObject var s:Store
    @Environment(\.requestReview) private var requestReview
    @State private var name = ""
    @State private var privacy = false
    @State private var selecting = false
    @State private var markers = false
    @State private var photo:PhotosPickerItem?
    var types:[UTType] {
        markers ? [.data] : [.audio,.movie]+["mp3","m4a","wav","flac","mp4","mov"].compactMap { UTType(filenameExtension:$0) }
    }
    var body:some View {
        VStack {
            HStack {
                Text(d.panel == "pro" ? "LoopDeck Pro" : s.t(d.panel)).font(.title2.bold())
                Spacer()
                Button(s.t("done")) { d.dismiss() }
            }.padding(.top,22)
            if d.busy || s.busy { ProgressView() }
            ScrollView {
                VStack(alignment:.leading,spacing:12) {
                    switch d.panel {
                    case "library": library
                    case "settings": settings
                    case "pro": pro
                    case "save": save
                    case "share": sharing
                    case "trainer": trainer
                    case "eq":
                        ForEach(0..<3,id:\.self) { i in
                            Nudge(value:"\(d.gains[i]) dB",title:s.t(["bass","mid","treble"][i])) { delta in
                                guard s.pro else { d.panel = "pro"; return }
                                d.gains[i] = max(-12,min(12,d.gains[i]+delta)); d.tune()
                            }
                        }
                    case "review":
                        action(s.t("rate")) {
                            d.dismiss()
                            Task { try? await Task.sleep(nanoseconds:500_000_000); requestReview() }
                        }
                        action(s.t("cancel")) { d.dismiss() }
                    default: EmptyView()
                    }
                }.padding(.vertical,10)
            }
        }.padding(.horizontal,20).foregroundColor(.ink).background(Color.deck.ignoresSafeArea())
            .tint(.amber)
            .sheet(isPresented:$privacy) { Safari() }
            .sheet(isPresented:Binding(get:{ d.attachment != nil },set:{ if !$0 { d.attachment = nil } })) {
                if let url = d.attachment { ShareSheet(file:url) }
            }
            .alert(s.t(s.notice ?? "fileerror"),isPresented:Binding(get:{ d.failed || s.notice != nil },set:{ _ in
                s.notice = nil; d.failed = false
            })) { Button(s.t("done")) {} }
            .fileImporter(isPresented:$selecting,allowedContentTypes:types) { result in
                do {
                    let url = try result.get()
                    if markers && s.pro { d.merge(url) }
                    else if !markers { d.pick(url,pro:s.pro) }
                } catch { d.failed = true }
            }
            .onChange(of:photo) { item in
                guard let item else { return }
                Task {
                    defer { photo = nil }
                    do {
                        guard let movie = try await item.loadTransferable(type:MovieCopy.self) else { throw PracticeError.invalid }
                        d.pick(movie.file,pro:s.pro,temporary:true)
                    } catch { d.failed = true }
                }
            }
    }
    func action(_ text:String,_ run:@escaping ()->Void)->some View {
        Button(action:run) {
            Text(text).font(.headline).padding(14).frame(maxWidth:.infinity,alignment:.leading).panelStyle(false,.well)
        }.buttonStyle(.plain)
    }
    @ViewBuilder var library:some View {
        Text(s.t("guardrail")).font(.headline).foregroundColor(.amber).padding(14).panelStyle(true)
        Text(s.t("demos")).foregroundColor(.muted)
        ForEach(demos) { song in
            let index = demos.firstIndex(of:song) ?? 0
            action(song.title+"    ·    "+String(lengths[index])+" s") {
                d.dismiss(); d.load(song)
            }.disabled(d.busy)
        }
        Text(s.t("local")+"   "+String(d.tracks.count)+(s.pro ? "" : " / 3")).font(.headline)
        if !s.pro { Text(s.t("slots")).font(.subheadline).foregroundColor(.muted) }
        ForEach(d.tracks) { song in
            HStack {
                action(song.title) { d.dismiss(); d.load(song) }
                Button { d.remove(song) } label:{ Image(systemName:"trash").padding(8) }
                    .accessibilityLabel(s.t("delete"))
            }.disabled(d.busy)
        }
        action("＋ "+s.t("files")) {
            if allowed(d.tracks.count,s.pro) { markers = false; selecting = true }
            else { d.panel = "pro" }
        }.disabled(d.busy)
        if allowed(d.tracks.count,s.pro) {
            PhotosPicker(selection:$photo,matching:.videos) {
                Label(s.t("photos"),systemImage:"photo.on.rectangle").padding(12)
            }.disabled(d.busy)
        } else { action(s.t("photos")) { d.panel = "pro" } }
    }
    @ViewBuilder var settings:some View {
        HStack {
            Text(s.t("language")).font(.headline)
            Spacer()
            Picker(s.t("language"),selection:$s.lang) {
                ForEach(languages.indices,id:\.self) { i in Text(languageNames[i]).tag(languages[i]) }
            }.pickerStyle(.menu).labelsHidden()
        }.padding(10).panelStyle(false,.well)
        action(s.t("privacy")) { privacy = true }
        action(s.t("rate")) { d.panel = "review" }
        action("LoopDeck Pro") { d.panel = "pro" }
    }
    @ViewBuilder var pro:some View {
        Image("loopdeck_brand").resizable().frame(width:76,height:76).clipShape(RoundedRectangle(cornerRadius:17))
        Text(s.t("forever")+(s.pro ? "  ✓" : "")).font(.title2.bold()).foregroundColor(.amber)
        Text(s.t("benefits"))
        if !s.pro {
            action(s.t("unlock")+(s.product.map { "  ·  "+$0.displayPrice } ?? "")) { Task { await s.buy() } }
            action(s.t("restore")) { Task { await s.restore() } }
        }
        Button(s.t("privacy")) { privacy = true }.padding(.vertical,10)
    }
    @ViewBuilder var save:some View {
        TextField(s.t("loop"),text:$name).textFieldStyle(.roundedBorder)
            .onAppear { name = s.t("loop")+" "+String(d.marks.count+1) }
        action(s.t("save")) {
            guard allowed(d.marks.count,s.pro) else { d.panel = "pro"; return }
            let title = String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(80))
            if !title.isEmpty {
                let next = d.snapshot(title)
                if !d.marks.contains(next) { d.write(d.marks+[next]) }
                d.dismiss()
            }
        }
    }
    @ViewBuilder var sharing:some View {
        action(s.t("card")) { d.share("png",s) }
        action(s.t("packout")+"  ·  .loopdeck") { d.share("loopdeck",s) }
        action(s.t("packin")+"  ·  .loopdeck") {
            if s.pro { markers = true; selecting = true } else { d.panel = "pro" }
        }
        if d.prepared?.audio != nil {
            action(s.t("wav")+"  ·  WAV  "+(d.loop ? "A–B" : stamp(d.length))) { d.share("wav",s) }
        }
    }
    @ViewBuilder var trainer:some View {
        if !d.training {
            Nudge(value:"\(d.ramp.start)%",title:s.t("start")) { d.ramp.start = max(25,min(d.ramp.target-1,d.ramp.start+$0)) }
            Nudge(value:"\(d.ramp.target)%",title:s.t("target")) { d.ramp.target = max(d.ramp.start+1,min(200,d.ramp.target+$0)) }
            Nudge(value:"+\(d.ramp.step)%",title:s.t("step")) { d.ramp.step = max(1,min(50,d.ramp.step+$0)) }
            Nudge(value:String(d.ramp.every),title:s.t("loop")) { d.ramp.every = max(1,min(32,d.ramp.every+$0)) }
        } else {
            Text("\(d.tempo)%   ·   "+s.t("loop")+" × "+String(d.wraps)).foregroundColor(.electric)
        }
        action(s.t(d.training ? "stop" : "start")) {
            guard s.pro else { d.panel = "pro"; return }
            d.training.toggle()
            if d.training {
                d.wraps = 0; d.tempo = d.ramp.start; d.loop = true; d.position = d.region.a; d.play()
            }
            d.dismiss()
        }
    }
}
