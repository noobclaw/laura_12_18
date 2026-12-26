import SwiftUI
import UIKit

@MainActor enum ShareCardRenderer {
    static func png(_ doc: Document, hidden: Bool) -> Data? {
        let content = VStack(alignment:.leading,spacing:48) {
            Label("LeafVox",systemImage:"leaf.fill").font(.editorial(56))
            Rectangle().frame(height:3)
            Spacer()
            Text(hidden ? "\(Int(doc.progress*100))%" : "“"+String(doc.current.text.prefix(230))+"”")
                .font(.custom("Georgia",size:hidden ? 164:68)).lineLimit(9).minimumScaleFactor(0.6)
            Spacer()
            if !hidden { Text(doc.title).font(.inter(38,true)).lineLimit(2) }
            ProgressView(value:doc.progress).tint(Color.amber).scaleEffect(x:1,y:3)
            Text(hidden ? "LeafVox" : "\(Int(doc.progress*100))%   ·   \(doc.current.page) / \(doc.pages)").font(.inter(36))
        }.padding(90).frame(width:1080,height:1350).foregroundStyle(Color(hex:0xF7F4EC))
            .background(alignment:.bottomTrailing) { Etching().frame(width:700,height:420).opacity(0.55) }
            .background(Color.forest)
        let renderer = ImageRenderer(content:content)
        renderer.scale = 1
        return renderer.uiImage?.pngData()
    }
}
struct ShareSheet: View {
    @EnvironmentObject var lib: LibraryStore
    @State var hidden = false
    var body: some View {
        VStack(spacing:20) {
            if let data = ShareCardRenderer.png(lib.shelf.current,hidden:hidden), let ui = UIImage(data:data) {
                let image = Image(uiImage:ui)
                image.resizable().scaledToFit()
                Toggle(lib.t("hide"),isOn:$hidden)
                ShareLink(item:image,preview:SharePreview("LeafVox",image:image)) {
                    Label(lib.t("share"),systemImage:"square.and.arrow.up").capsule()
                }
            }
        }.padding(26).background(Color.paper)
    }
}
