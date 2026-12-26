import SwiftUI
import UniformTypeIdentifiers
import VisionKit

struct LibraryView: View {
    @EnvironmentObject var lib: LibraryStore
    @EnvironmentObject var player: SystemSpeechEngine
    @EnvironmentObject var store: StoreManager
    @State private var reader = false
    @State private var importer = false
    @State private var choose = false
    @State private var share = false
    @State private var scan = false
    @State private var paste = false
    @State private var upsell = false
    @State private var sorting = false
    @State private var busy = false
    @State private var failed = false
    @State private var pasted = ""
    @State private var pendingDelete: UUID?
    private var docs: [Document] {
        sorting ? lib.shelf.docs.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : lib.shelf.docs
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:19) {
                    HStack {
                        Image("leafvox_brand").resizable().frame(width:26,height:26).clipShape(RoundedRectangle(cornerRadius:7))
                        Text("LeafVox").font(.editorial(20))
                        Spacer()
                        Button { share = true } label: { Image(systemName:"square.and.arrow.up") }.accessibilityLabel(lib.t("share"))
                        NavigationLink { SettingsView() } label: { Image(systemName:"gearshape").padding(.leading,12) }
                            .accessibilityLabel(lib.t("settings"))
                    }.font(.title3).foregroundStyle(Color.pine)
                    Text(lib.t("library")).font(.editorial(41))
                    Button {
                        if store.pro || lib.shelf.canImportFree { choose = true } else { upsell = true }
                    } label: {
                        HStack(spacing:13) {
                            Image(systemName:"plus"); Text(lib.t("import_doc")); Image(systemName:"scanner")
                        }.font(.inter(17,true)).frame(maxWidth:.infinity).padding(.vertical,16)
                            .foregroundStyle(.white).background(Color.forest,in:Capsule())
                    }.disabled(busy)
                    if busy { ProgressView() }
                    HStack {
                        Text(lib.t("all_docs")).font(.inter(15,true))
                        Text("\(docs.count)").font(.inter(11)).padding(5).background(.secondary.opacity(0.12),in:Circle())
                        Spacer()
                        Button { sorting.toggle() } label: {
                            Label(lib.t(sorting ? "title_sort":"recent"),systemImage:"arrow.up.arrow.down")
                        }
                    }.padding(.top,10)
                    LazyVStack(spacing:13) {
                        ForEach(docs) { d in
                            Button { open(d) } label: { book(d) }.buttonStyle(.plain)
                                .contextMenu {
                                    if !d.sample {
                                        Button(lib.t("delete_doc"),role:.destructive) { pendingDelete = d.id }
                                    }
                                }
                        }
                    }
                }.padding(20)
            }.background(Color.paper).safeAreaInset(edge:.bottom) { dock }
            .toolbar(.hidden,for:.navigationBar)
            .navigationDestination(isPresented:$reader) { ReaderPlayerView() }
            .confirmationDialog(lib.t("import_doc"),isPresented:$choose) {
                Button(lib.t("files")) { importer = true }
                if VNDocumentCameraViewController.isSupported { Button(lib.t("camera")) { scan = true } }
                Button(lib.t("paste")) { paste = true }
            }
            .alert(lib.t("delete_doc"),isPresented:Binding(get:{pendingDelete != nil},set:{if !$0 { pendingDelete = nil }})) {
                Button(lib.t("delete_doc"),role:.destructive) {
                    let active = player.doc.id
                    player.pause(); lib.shelf.docs.removeAll { $0.id == pendingDelete && !$0.sample }
                    lib.shelf.active = lib.shelf.docs.firstIndex { $0.id == active } ?? 0
                    lib.save()
                }
                Button(lib.t("cancel"),role:.cancel) {}
            }
            .fileImporter(isPresented:$importer,allowedContentTypes:DocumentImporter.types) { result in
                if case let .success(url) = result { load { try DocumentImporter.read(url) } }
                else { failed = true }
            }
            .sheet(isPresented:$share) { ShareSheet() }
            .sheet(isPresented:$upsell) { NavigationStack { VoicesAndPaywallView() } }
            .sheet(isPresented:$paste) {
                NavigationStack {
                    TextEditor(text:$pasted).padding().navigationTitle(lib.t("paste")).toolbar {
                        Button(lib.t("done")) {
                            paste = false
                            let content = pasted, name = lib.t("pasted_title")
                            pasted = ""
                            load { try DocumentImporter.make(name,"TXT",DocumentImporter.paragraphs(content,1)) }
                        }.disabled(pasted.isEmpty)
                    }
                }
            }
            .fullScreenCover(isPresented:$scan) {
                CameraScan { images in
                    scan = false
                    let name = lib.t("scan_title")
                    if !images.isEmpty { load { try DocumentImporter.scan(images,title:name) } }
                }.ignoresSafeArea()
            }
            .alert(lib.t("error_message"),isPresented:$failed) {}
            .alert(lib.t("save_error"),isPresented:$lib.problem) {}
            .alert(lib.t("voice_error"),isPresented:$player.voiceError) {}
        }
    }
    private func load(_ action: @escaping @Sendable () throws -> Document) {
        busy = true
        Task {
            defer { busy = false }
            do {
                var document = try await Task.detached(priority:.userInitiated,operation:action).value
                document.apply(lib.shelf.defaults)
                document.lockedLanguage = speechTags[languages.firstIndex(of:lib.localeID) ?? 0]
                player.pause(); lib.shelf.docs.insert(document,at:0); lib.shelf.active = 0; lib.save()
                reader = true
            } catch { failed = true }
        }
    }
    private func open(_ d: Document) {
        if d.id != player.doc.id, let index = lib.shelf.docs.firstIndex(where:{$0.id == d.id}) {
            player.pause(); lib.shelf.docs.remove(at:index); lib.shelf.docs.insert(d,at:0)
            lib.shelf.active = 0; lib.save()
        }
        reader = true
    }
    private func book(_ d: Document) -> some View {
        HStack(alignment:.top,spacing:13) {
            ZStack(alignment:.topLeading) {
                let colors = [0x14453D,0xAC522D,0x435F71]
                Color(hex:colors[(lib.shelf.docs.firstIndex { $0.id == d.id } ?? 0)%3])
                Etching()
                Text(String(lib.title(d).prefix(1))).font(.editorial(29)).foregroundStyle(.orange).padding(11)
                Rectangle().fill(.black.opacity(0.18)).frame(width:5)
            }.frame(width:69,height:98).clipShape(RoundedRectangle(cornerRadius:5)).shadow(radius:2,y:2)
            VStack(alignment:.leading,spacing:9) {
                Text(lib.title(d)).font(.editorial(17)).lineLimit(2)
                HStack {
                    Text((d.twoColumns ? lib.t("columns")+" " : "")+d.format).padding(4).background(Color.pine.opacity(0.09),in:RoundedRectangle(cornerRadius:4))
                    Text("\(d.pages) "+lib.t("pages"))
                }.font(.inter(11)).minimumScaleFactor(0.75)
                Label(lib.t("offline"),systemImage:"checkmark.circle.fill").font(.inter(11)).foregroundStyle(Color.pine)
            }.frame(maxWidth:.infinity,alignment:.leading)
            ZStack {
                Circle().stroke(.secondary.opacity(0.16),lineWidth:3)
                Circle().trim(from:0,to:d.progress).stroke(Color.pine,lineWidth:3).rotationEffect(.degrees(-90))
                Text("\(Int(100*d.progress))%").font(.inter(10,true))
            }.frame(width:36,height:36).padding(.top,6)
        }.panel()
    }
    private var dock: some View {
        HStack(spacing:15) {
            Wave(progress:1,mini:true).frame(width:47,height:36)
            Button { reader = true } label: {
                VStack(alignment:.leading,spacing:6) {
                    Text(lib.title(player.doc)).lineLimit(1).font(.inter(15,true))
                    Text(timecode(player.duration*player.doc.progress)+" · "+(player.doc.studio ? "Kokoro" : lib.t("local_voice"))+" · "+speedLabel(lib.shelf.rate)).font(.inter(12))
                }.frame(maxWidth:.infinity)
            }
            Button { player.toggle() } label: { Image(systemName:player.playing ? "pause.fill":"play.fill").font(.title2) }
                .accessibilityLabel(lib.t("play_pause"))
        }.padding(20).foregroundStyle(.white).background(Color.forest)
            .overlay(alignment:.bottom) { ProgressView(value:player.doc.progress).tint(.orange) }
            .clipShape(RoundedRectangle(cornerRadius:23)).shadow(color:.black.opacity(0.15),radius:7,y:6).padding(14)
    }
}
func timecode(_ seconds: Double) -> String { String(format:"%d:%02d",Int(seconds)/60,Int(seconds)%60) }
func speedLabel(_ speed: Double) -> String { String(format:"%g×",speed) }
