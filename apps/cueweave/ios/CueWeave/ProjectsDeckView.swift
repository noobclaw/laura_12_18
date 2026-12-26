import SwiftUI
import AVFoundation
import PhotosUI
import UniformTypeIdentifiers

func timecode(_ ms: Int, precision: Bool = true) -> String {
    let stamp = SrtVttCodec.timestamp(ms,vtt:true)
    let value = ms >= 3600000 ? stamp : String(stamp.dropFirst(3))
    return precision ? value : String(value.dropLast(4))
}
struct SubtitlePicker: ViewModifier {
    @Binding var shown: Bool
    var receive: ([CaptionCue]) -> Void
    @EnvironmentObject var studio: Studio
    func body(content: Content) -> some View {
        content.fileImporter(isPresented:$shown,allowedContentTypes:[.data]) { result in
            do {
                let url = try result.get()
                let opened = url.startAccessingSecurityScopedResource()
                defer { if opened { url.stopAccessingSecurityScopedResource() } }
                receive(try SrtVttCodec.parse(String(contentsOf:url,encoding:.utf8)))
            } catch { studio.notice = "file_error" }
        }
    }
}

struct ProjectCard: View {
    let project: CaptionProject
    @EnvironmentObject var studio: Studio
    @State private var frame: UIImage?
    var body: some View {
        HStack(spacing:15) {
            ZStack(alignment:.bottomTrailing) {
                if let frame { Image(uiImage:frame).resizable().scaledToFill() }
                else { Color.edge }
                Text(timecode(project.durationMs,precision:false)).font(.system(size:11,weight:.bold,design:.monospaced))
                    .padding(5).background(.black.opacity(0.75)).cornerRadius(5).padding(5)
            }.frame(width:80,height:128).clipped().cornerRadius(11)
            VStack(alignment:.leading,spacing:15) {
                HStack {
                    Text(project.demo ? studio.t("demo") : project.title).font(.deck(18,true)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer()
                    Image(systemName:"chevron.right").foregroundColor(.muted)
                }
                HStack {
                    Text("\(Int(project.fps.rounded())) FPS · \(project.resolution)p")
                        .font(.deck(12,true)).padding(6).background(Color.edge).cornerRadius(7)
                    Text("\(project.timeline.words.count) "+studio.t("words")).foregroundColor(.muted)
                }.font(.deck(12)).lineLimit(1).minimumScaleFactor(0.65)
                HStack(spacing:5) {
                    Image(systemName:project.exported ? "checkmark" : "pencil").foregroundColor(project.exported ? .amber : .muted)
                    Text(studio.t(project.exported ? "exported" : "draft"))
                    Text("·")
                    Text(project.modified,style:.date)
                }.foregroundColor(.muted).font(.deck(12)).lineLimit(1).minimumScaleFactor(0.65)
            }
        }.padding(11).panel()
        .task(id:project.file) {
            let gen = AVAssetImageGenerator(asset:AVURLAsset(url:project.url))
            gen.appliesPreferredTrackTransform = true
            gen.maximumSize = CGSize(width:500,height:500)
            if let result = try? await gen.image(at:.zero) { frame = UIImage(cgImage:result.image) }
        }
    }
}

struct ProjectsDeckView: View {
    @EnvironmentObject private var studio: Studio
    @State private var pick = false
    @State private var item: PhotosPickerItem?
    @State private var importing = false
    @State private var subtitles: [CaptionCue]?
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:12) {
                HStack(spacing:20) {
                    Text(studio.t("projects")).font(.deck(34,true)).minimumScaleFactor(0.7).lineLimit(1)
                    Spacer()
                    if let p = studio.projects.first {
                        Button { studio.card(p,ms:p.demo ? 12480 : 0) } label: { Image(systemName:"square.and.arrow.up") }
                    }
                    Button { studio.path.append(.settings) } label: { Image(systemName:"gearshape") }
                }.font(.system(size:22)).padding(.bottom,15)
                Button { subtitles = nil; pick = true } label: {
                    Label(studio.t("new_video"),systemImage:"plus").cta()
                }
                Button { importing = true } label: {
                    Label(studio.t("import_srt"),systemImage:"doc.badge.arrow.up").cta(false)
                }
                HStack {
                    Text(studio.t("recent")).font(.deck(19,true))
                    Spacer()
                    Button { studio.path.append(.models) } label: {
                        Label(studio.t("local"),systemImage:"checkmark.shield").font(.deck(12,true))
                            .foregroundColor(.muted).padding(7).background(Color.deck).clipShape(Capsule())
                    }
                }.padding(.top,20).lineLimit(1).minimumScaleFactor(0.7)
                ForEach(studio.projects) { project in
                    Button { studio.path.append(.editor(project.id)) } label: { ProjectCard(project:project) }
                        .contextMenu {
                            Button(studio.t("share")) { studio.card(project,ms:project.demo ? 12480 : 0) }
                            if !project.demo {
                                Button(studio.t("delete"),role:.destructive) {
                                    studio.projects.removeAll { $0.id == project.id }
                                    studio.save()
                                    try? FileManager.default.removeItem(at:project.url)
                                    try? FileManager.default.removeItem(at:project.lastExport)
                                }
                            }
                        }
                }
            }.buttonStyle(.plain).padding(20)
        }.background(Color.obsidian.ignoresSafeArea()).toolbar(.hidden,for:.navigationBar)
        .modifier(SubtitlePicker(shown:$importing) { cues in
            subtitles = cues
            DispatchQueue.main.async { pick = true }
        })
        .photosPicker(isPresented:$pick,selection:$item,matching:.videos)
        .onChange(of:item) { selected in
            if let selected {
                item = nil
                Task { await studio.add(selected,subtitles:subtitles) }
            }
        }
    }
}
