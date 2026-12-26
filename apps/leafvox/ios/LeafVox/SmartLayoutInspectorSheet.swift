import SwiftUI

struct SmartLayoutInspectorSheet: View {
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: SystemSpeechEngine
    @EnvironmentObject var store: StoreManager
    @Environment(\.dismiss) var dismiss
    @State var page: Int
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Button { dismiss() } label: { Label(lib.t("reader"),systemImage:"chevron.left") }
                    Spacer(); Button(lib.t("done")) { dismiss() }
                }
                Text(lib.t("layout")).font(.editorial(34))
                PagePicker(page:$page,count:player.doc.pages,title:lib.t("order"))
                BlockColumns(page:page,inspect:true).panel()
                HStack {
                    Text(lib.t("clean")).font(.editorial(25))
                    Spacer()
                    Button { player.edit { $0.apply(Filters(),reset:true) } } label: { Label(lib.t("reset"),systemImage:"arrow.counterclockwise") }
                }
                VStack(spacing:15) {
                    row("headers","doc.text",\.margins,[.header,.footer]); Divider()
                    row("citations","quote.opening",\.citations,[.citation]); Divider()
                    row("numbers","number",\.numbers,[.pageNumber])
                }.panel()
                Text(lib.t("filter_hint")).foregroundStyle(.secondary).font(.inter(13))
            }.padding(20)
        }.background(Color.paper).onChange(of:player.doc.canPreview) { _,available in
            if !available && !store.pro { dismiss() }
        }
    }
    func row(_ key: String,_ symbol: String,_ path: WritableKeyPath<Filters,Bool>,_ reasons: [SkipReason]) -> some View {
        let count = player.doc.blocks.filter { b in b.isSkipped && reasons.contains { $0 == b.detected } }.count
        return Toggle(isOn:Binding(get:{ player.doc.filterSettings[keyPath:path] },set:{ value in
            player.edit { doc in
                var f = doc.filterSettings; f[keyPath:path] = value
                for i in doc.blocks.indices where reasons.contains(where:{ $0 == doc.blocks[i].detected }) {
                    doc.blocks[i].overrideSkip = nil
                }
                doc.apply(f)
            }
        })) {
            HStack {
                Label(lib.t(key),systemImage:symbol); Spacer()
                Text("\(count) "+lib.t("skipped")).font(.inter(11)).foregroundStyle(.secondary)
            }
        }.tint(.green)
    }
}
