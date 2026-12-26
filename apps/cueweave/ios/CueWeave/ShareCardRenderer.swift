import SwiftUI
import UIKit

@MainActor
enum ShareCardRenderer {
    static func png(_ project: CaptionProject, at ms: Int) throws -> Data {
        guard let cue = project.timeline.cues.first(where: { $0.startMs <= ms && $0.endMs > ms })
                ?? project.timeline.cues.first else { throw StudioError.invalid }
        let active = cue.words.first { $0.startMs <= ms && ms < $0.endMs } ?? cue.words.first
        let art = CaptionArtwork.draw(cue,style:project.style,width:1032,active:active?.id)
        let view = VStack(spacing:0) {
            HStack {
                Image("cueweave_brand").resizable().frame(width:96,height:96).cornerRadius(24)
                Text("CueWeave").font(.deck(56,true))
                Spacer()
            }.padding(42)
            Image("alpine.jpg").resizable().scaledToFill().frame(width:1080,height:950).clipped()
                .overlay(Color.black.opacity(0.23))
                .overlay(Image(uiImage:art))
            VStack(alignment:.leading,spacing:14) {
                Text(project.title).font(.deck(48,true)).lineLimit(1)
                Text(SrtVttCodec.timestamp(ms,vtt:true)).font(.system(size:38,design:.monospaced)).foregroundColor(.amber)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(52)
        }.frame(width:1080,height:1350).background(Color.obsidian).foregroundColor(.titanium)
        let renderer = ImageRenderer(content:view)
        renderer.scale = 1
        guard let png = renderer.uiImage?.pngData() else { throw StudioError.exportFailed }
        return png
    }
}

struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL
    var complete: (Bool) -> Void
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems:[url],applicationActivities:nil)
        vc.completionWithItemsHandler = { _,ok,_,_ in complete(ok) }
        return vc
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
