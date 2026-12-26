import SwiftUI

struct ReaderPlayerView: View {
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: SystemSpeechEngine
    @EnvironmentObject var store: StoreManager
    @Environment(\.dismiss) var dismiss
    @State private var inspector = false
    @State private var voices = false
    @State private var share = false
    @State private var bookmarks = false
    @State private var page = 1
    var d: Document { lib.shelf.current }
    var body: some View {
        VStack(spacing:15) {
            HStack {
                Button { dismiss() } label: { Image(systemName:"chevron.left") }.accessibilityLabel(lib.t("back"))
                Text(lib.title(d)).font(.editorial(16)).lineLimit(1).frame(maxWidth:.infinity)
                Button { share = true } label: { Image(systemName:"square.and.arrow.up") }.accessibilityLabel(lib.t("share"))
            }.font(.title3)
            Button {
                if store.pro || d.canPreview { inspector = true } else { voices = true }
            } label: {
                let margins = d.blocks.filter { $0.skipReason == .header || $0.skipReason == .footer }.count
                let cites = d.blocks.filter { $0.skipReason == .citation }.count
                HStack(spacing:5) {
                    Image(systemName:"slider.horizontal.3")
                    Text(lib.t("clean")).bold()
                    Text("· \(margins) "+lib.t("headers")+" · \(cites) "+lib.t("citations"))
                    Image(systemName:"chevron.right")
                }.frame(maxWidth:.infinity).font(.inter(12)).minimumScaleFactor(0.72).capsule()
            }
            PagePicker(page:Binding(get:{page},set:{ target in
                page = target
                if let first = d.blocks.firstIndex(where:{ $0.page == target && !$0.isSkipped }) {
                    player.edit { $0.position = Position(blockIndex:first) }
                }
            }),count:d.pages,title:d.sample && d.format == "PDF" ? lib.t("model").uppercased() : d.format)
            ScrollViewReader { proxy in
                ScrollView {
                    if d.sample && d.format == "PDF" {
                        Text(lib.t("attention")).font(.editorial(28)).frame(maxWidth:.infinity,alignment:.leading)
                    }
                    BlockColumns(page:page,inspect:false)
                }.id(page)
                .onChange(of:d.position.blockIndex,initial:true) { _,i in
                    page = d.current.page
                    Task { @MainActor in await Task.yield(); proxy.scrollTo(i,anchor:.top) }
                }
            }
        }.padding(.horizontal,20).padding(.top,12)
            .safeAreaInset(edge:.bottom,spacing:0) { console }
            .background(Color.paper).toolbar(.hidden,for:.navigationBar)
            .sheet(isPresented:$inspector) { SmartLayoutInspectorSheet(page:page) }
            .sheet(isPresented:$voices) { NavigationStack { VoicesAndPaywallView() } }
            .sheet(isPresented:$share) { ShareSheet() }
            .alert(lib.t("voice_error"),isPresented:$player.voiceError) {}
            .confirmationDialog(lib.t("bookmark"),isPresented:$bookmarks) {
                ForEach(d.bookmarks.indices,id:\.self) { i in
                    let pos = d.bookmarks[i]
                    Button("\(i+1) · "+lib.t("page")+" \(d.blocks[pos.blockIndex].page)") { player.edit { $0.position = pos } }
                }
            }
    }
    private var console: some View {
        VStack(spacing:15) {
            Capsule().fill(.secondary.opacity(0.3)).frame(width:38,height:4)
            GeometryReader { geo in
                Wave(progress:d.progress).contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onEnded {
                    player.seek($0.location.x/max(1,geo.size.width))
                })
            }.frame(height:46)
            HStack {
                Text(timecode(player.duration*d.progress)); Spacer(); Text("−"+timecode(player.duration*(1-d.progress)))
            }.font(.inter(12)).foregroundStyle(.secondary)
            HStack {
                Menu {
                    ForEach(2...12,id:\.self) { rate in
                        Button(speedLabel(Double(rate)/4)) {
                            lib.shelf.rate = Double(rate)/4; player.edit { _ in }
                        }
                    }
                } label: { Text(speedLabel(lib.shelf.rate)).font(.inter(14,true)).capsule() }
                Spacer()
                Button { player.skip(-15) } label: { Image(systemName:"gobackward.15") }
                Spacer()
                Button { player.toggle() } label: {
                    Image(systemName:player.playing ? "pause.fill":"play.fill").foregroundStyle(.white)
                        .frame(width:72,height:72).background(Color.forest,in:Circle()).shadow(color:.black.opacity(0.23),radius:5,y:5)
                }.accessibilityLabel(lib.t("play_pause"))
                Spacer()
                Button { player.skip(15) } label: { Image(systemName:"goforward.15") }
                Spacer()
                Image(systemName:d.bookmarks.contains(d.position) ? "bookmark.fill":"bookmark")
                    .font(.title2).padding(8).onTapGesture {
                        if let i = d.bookmarks.firstIndex(of:d.position) { player.doc.bookmarks.remove(at:i) }
                        else { player.doc.bookmarks.append(d.position) }
                        lib.save()
                    }.onLongPressGesture { bookmarks = true }.accessibilityLabel(lib.t("bookmark"))
            }.font(.title)
            HStack {
                Button { voices = true } label: {
                    Label(d.studio ? "Kokoro Studio · Heart" : lib.t("local_voice"),systemImage:"waveform").capsule()
                }
                Spacer()
                Menu {
                    ForEach([5,15,30,60],id:\.self) { m in Button("\(m) "+lib.t("minute")) { player.timer(m) } }
                    Button(lib.t("chapter")) { player.timer(-1) }
                    Button(lib.t("off")) { player.timer(0) }
                } label: {
                    let minutes = player.sleepMinutes
                    Label(minutes == 0 ? lib.t("sleep_timer") : (minutes < 0 ? lib.t("chapter") : "\(minutes) "+lib.t("minute")),systemImage:"moon").capsule()
                }
            }.font(.inter(13)).minimumScaleFactor(0.7)
        }.padding(18).background(Color.card,in:UnevenRoundedRectangle(topLeadingRadius:32,topTrailingRadius:32))
            .shadow(color:.black.opacity(0.06),radius:13,y:-5)
    }
}
struct PagePicker: View {
    @EnvironmentObject var lib: LibraryStore
    @Binding var page: Int
    let count: Int, title: String
    var body: some View {
        HStack {
            Text(title).font(.inter(12,true)); Spacer()
            Button { page -= 1 } label: { Image(systemName:"chevron.left") }.disabled(page <= 1)
            Text(lib.t("page")+" \(page) / \(count)").font(.inter(13))
            Button { page += 1 } label: { Image(systemName:"chevron.right") }.disabled(page >= count)
        }.padding(.top,10)
    }
}
struct BlockColumns: View {
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: SystemSpeechEngine
    let page: Int, inspect: Bool
    var doc: Document { lib.shelf.current }
    private var indices: [Int] { doc.blocks.indices.filter { doc.blocks[$0].page == page && (inspect || !doc.blocks[$0].isSkipped) } }
    var body: some View {
        let ids = indices
        let left = ids.filter { doc.blocks[$0].column == 1 }
        let right = ids.filter { doc.blocks[$0].column == 2 }
        let single = ids.filter { doc.blocks[$0].column == 0 }
        let top = single.filter { $0 < (left.first ?? right.first ?? Int.max) }
        VStack(alignment:.leading,spacing:10) {
            group(top,0)
            if !left.isEmpty || !right.isEmpty {
                HStack(alignment:.top,spacing:9) {
                    group(left,1)
                    if !inspect { Divider() }
                    group(right,2)
                }
            }
            group(Array(single.dropFirst(top.count)),0)
        }
    }
    @ViewBuilder func group(_ ids: [Int],_ column: Int) -> some View {
        if !ids.isEmpty {
            let boxed = inspect && column > 0
            VStack(alignment:.leading,spacing:6) {
                if boxed {
                    Text(lib.t("col").uppercased()+" \(column)").font(.inter(11,true)).padding(5)
                        .foregroundStyle(.white).background(Color.forest,in:RoundedRectangle(cornerRadius:5))
                }
                ForEach(ids,id:\.self) { i in
                    let b = doc.blocks[i]
                    VStack(alignment:.leading,spacing:3) {
                        highlighted(b,i).strikethrough(b.isSkipped).opacity(b.isSkipped ? 0.48 : 1)
                            .font(.custom("Georgia",size:inspect ? 15 : 18)).lineSpacing(4)
                            .fixedSize(horizontal:false,vertical:true)
                        if inspect, let reason = b.skipReason {
                            Text(lib.t(reason == .pageNumber ? "numbers":reason.rawValue)+" · "+lib.t("skipped"))
                                .font(.inter(10)).padding(4).background(Color.paper,in:RoundedRectangle(cornerRadius:4))
                        }
                    }.id(i).contentShape(Rectangle()).onTapGesture {
                        if inspect {
                            player.edit {
                                $0.blocks[i].overrideSkip = !b.isSkipped
                                let filters = $0.filterSettings
                                $0.blocks[i].apply(filters)
                            }
                        } else {
                            player.edit { $0.position = Position(blockIndex:i) }
                            if !player.playing { player.play() }
                        }
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(boxed ? 9 : 0)
                .background(Color.pine.opacity(boxed ? 0.045:0),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(Color.pine.opacity(boxed ? 0.4:0)))
        }
    }
    func highlighted(_ b: Block,_ i: Int) -> Text {
        let s = b.text
        var a = AttributedString(s)
        if !inspect && i == doc.position.blockIndex {
            if let r = b.sentences.dropFirst(doc.position.sentenceIndex).first, let range = Range(r,in:s),
               let span = Range(range,in:a) { a[span].backgroundColor = Color.amber.opacity(0.22) }
            if player.playing, let range = Range(player.word,in:s), let span = Range(range,in:a) {
                a[span].backgroundColor = Color.amber; a[span].foregroundColor = Color.black
            }
        }
        return Text(a)
    }
}
