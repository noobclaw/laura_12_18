import SwiftUI

struct StyleAndExportSheet: View {
    @EnvironmentObject var studio: Studio
    @EnvironmentObject var store: StoreManager
    @Binding var project: CaptionProject
    @AppStorage("used") private var used = false
    @AppStorage("fps") private var fps = 0

    private func export(_ vtt: Bool) {
        do {
            let text = SrtVttCodec.serialize(project.timeline.cues,vtt:vtt)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(vtt ? "CueWeave.vtt" : "CueWeave.srt")
            try text.write(to:url,atomically:true,encoding:.utf8)
            _ = try SrtVttCodec.parse(String(contentsOf:url,encoding:.utf8))
            studio.exported(url,video:false)
        } catch { studio.notice = "file_error" }
    }
    private func video() {
        guard project.allowsVideo(pro:store.pro,used:used) else { studio.path.append(.models); return }
        studio.busy = true
        Task {
            defer { studio.busy = false }
            do {
                let url = try await NativeFPSVideoBurnInExporter.export(source:project.url,cues:project.timeline.cues,
                                                                        style:project.style,fpsLimit:fps)
                let saved = project.lastExport
                if FileManager.default.fileExists(atPath:saved.path) {
                    _ = try FileManager.default.replaceItemAt(saved,withItemAt:url)
                } else {
                    try FileManager.default.moveItem(at:url,to:saved)
                }
                if !store.pro { used = true }
                project.exported = true
                studio.save()
                studio.exported(saved,video:true)
            } catch { studio.notice = "export_error" }
        }
    }
    private func preset(_ p: StudioPreset) -> some View {
        let chosen = project.style.preset == p
        let sample = CaptionCue(words:[TimedWord(text:"Keep",startMs:0,endMs:500),
                                       TimedWord(text:"going",startMs:500,endMs:1000)])
        let img = CaptionArtwork.draw(sample,style:CaptionStyle(preset:p,size:54),width:360,
                                      active:p == .gold ? sample.words.last?.id : nil)
        return Button { project.style.preset = p } label: {
            VStack(spacing:5) {
                Color.deck.frame(height:72)
                    .overlay(Image("alpine.jpg").resizable().scaledToFill().opacity(0.55)).clipped()
                    .overlay(Image(uiImage:img).resizable().scaledToFit().padding(4))
                    .overlay(alignment:.topTrailing) {
                        if chosen { Image(systemName:"checkmark.circle.fill").foregroundColor(.cinema).background(.white, in:Circle()).padding(5) }
                    }.cornerRadius(12).overlay(RoundedRectangle(cornerRadius:12).stroke(chosen ? Color.cinema : Color.edge,lineWidth:2))
                Text(studio.t(p.rawValue)).font(.deck(12,chosen)).lineLimit(1).minimumScaleFactor(0.55)
            }
        }
    }
    private func slider(_ key: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ unit: String) -> some View {
        HStack {
            Text(studio.t(key)).frame(width:92,alignment:.leading).lineLimit(2).minimumScaleFactor(0.7)
            Slider(value:value,in:range,step:1)
            Text(String(Int(value.wrappedValue))+unit).font(.system(size:13,design:.monospaced)).frame(width:55)
        }
    }
    private func spec(_ icon: String, _ name: String, _ value: String) -> some View {
        HStack {
            Label(studio.t(name),systemImage:icon).foregroundColor(.muted)
            Spacer()
            Text(value).font(.deck(14,true)).foregroundColor(name == "integrity" ? .amber : .titanium)
        }.font(.deck(14)).lineLimit(1).minimumScaleFactor(0.65).frame(minHeight:30)
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:17) {
                Text(studio.t("caption_style")).font(.deck(19,true))
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:3),spacing:14) {
                    ForEach(StudioPreset.allCases,id:\.self) { p in preset(p) }
                }
                VStack {
                    slider("size",$project.style.size,18...72," pt")
                    slider("position",$project.style.y,12...90,"%")
                }.padding(15).panel()
                Text(studio.t("checklist")).font(.deck(19,true))
                VStack {
                    let original = Int(project.fps.rounded())
                    spec("film","rate_fps",(fps == 0 || fps >= original ? studio.t("original")+" \(original)" : "\(fps)")+" FPS")
                    Divider()
                    spec("square.3.layers.3d","formats","MP4 + SRT + VTT")
                    Divider()
                    spec("checkmark.shield","integrity","✓ "+studio.t("on_label"))
                    Divider()
                    spec("circle.circle","cost",studio.t("zero"))
                }.padding(15).panel()
                Button(action:video) { Label(studio.t("export_video"),systemImage:"square.and.arrow.up").cta() }
                if FileManager.default.fileExists(atPath:project.lastExport.path) {
                    Button { studio.share = ShareItem(url:project.lastExport) } label: {
                        Label(studio.t("share")+" · "+studio.t("exported")+" MP4",systemImage:"film").cta(false)
                    }
                }
                HStack {
                    Button { export(false) } label: { Text(studio.t("export")+" SRT").cta(false) }
                    Button { export(true) } label: { Text(studio.t("export")+" VTT").cta(false) }
                }
            }.buttonStyle(.plain).padding(20)
        }.background(Color.obsidian.ignoresSafeArea())
            .navigationTitle(studio.t("style_export")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Button { studio.card(project,ms:project.demo ? 12480 : 0) } label: {
                    Label(studio.t("share"),systemImage:"square.and.arrow.up")
                }
            }.onChange(of:project.style) { _ in project.exported = false; studio.save() }
    }
}
