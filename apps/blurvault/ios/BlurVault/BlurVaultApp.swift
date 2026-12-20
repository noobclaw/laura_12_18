import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import StoreKit
import SafariServices

private struct PrivacyBrowser: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }
    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

@main struct BlurVaultApp:App {
    @StateObject private var store = Store()
    var body:some Scene {
        WindowGroup {
            Bench().environmentObject(store).preferredColorScheme(.light)
                .task { await store.listen() }
                .task { await store.refresh(); await store.loadProduct() }
        }
    }
}

struct VaultStatusPill:View {
    let text:String
    var body:some View {
        Label(text,systemImage:"checkmark.shield").font(.system(size:12,weight:.bold))
            .foregroundColor(teal).padding(.horizontal,8).padding(.vertical,5)
            .background(Color(rgb:0xDFF5EF),in:Capsule())
    }
}
extension View {
    func card(_ fill:Color = .white,_ edge:Color = cardEdge) -> some View {
        background(fill,in:RoundedRectangle(cornerRadius:9))
            .overlay(RoundedRectangle(cornerRadius:9).stroke(edge,lineWidth:1.5))
    }
}
struct SheetCanvas:View {
    @ObservedObject var work:Workbench
    @State private var draft:CGRect?
    var body:some View {
        ZStack {
            Canvas { ctx,size in
                for x in stride(from:2.0,to:size.width,by:11) {
                    for y in stride(from:2.0,to:size.height,by:11) {
                        ctx.fill(Path(ellipseIn:CGRect(x:x,y:y,width:1.6,height:1.6)),with:.color(cardEdge))
                    }
                }
            }
            VStack(spacing:8) {
                if let image = work.preview {
                    Image(uiImage:image).resizable().scaledToFit()
                        .shadow(color:ink.opacity(0.16),radius:6,y:4)
                        .overlay {
                            GeometryReader { geo in
                                let size = geo.size
                                ZStack(alignment:.topLeading) {
                                    Color.clear
                                    ForEach(work.areas.indices,id:\.self) { i in
                                        let a = work.areas[i]
                                        let rect = a.pixels(size)
                                        Rectangle().stroke(signal,style:StrokeStyle(lineWidth:1.4,dash:a.active ? []:[4]))
                                            .frame(width:rect.width,height:rect.height).offset(x:rect.minX,y:rect.minY)
                                        if i == work.areas.count-1 {
                                            ForEach(0..<4,id:\.self) { n in
                                                Circle().fill(.white).overlay(Circle().stroke(signal,lineWidth:1.6))
                                                    .frame(width:6,height:6)
                                                    .position(x:n%2 == 0 ? rect.minX:rect.maxX,y:n<2 ? rect.minY:rect.maxY)
                                            }
                                        }
                                    }
                                    if let draft { Path(draft).stroke(signal,lineWidth:2) }
                                }.contentShape(Rectangle())
                                    .highPriorityGesture(DragGesture(minimumDistance:0)
                                        .onChanged { v in
                                            draft = CGRect(origin:v.startLocation,size:v.translation).standardized
                                                .intersection(CGRect(origin:.zero,size:size))
                                        }.onEnded { v in
                                            defer { draft = nil }
                                            guard let draft,size.width>0,size.height>0,!draft.isNull else { return }
                                            work.draw(draft.applying(CGAffineTransform(scaleX:1/size.width,y:1/size.height)))
                                        })
                            }
                        }.padding(.horizontal,14)
                } else { ProgressView() }
                if let input = work.input,input.count>1 {
                    HStack(spacing:12) {
                        Button { work.page(work.index-1) } label:{ Image(systemName:"chevron.left").frame(width:30,height:30) }.disabled(work.index==0)
                        Text("\(work.index+1)  /  \(input.count)").monospacedDigit()
                        Button { work.page(work.index+1) } label:{ Image(systemName:"chevron.right").frame(width:30,height:30) }.disabled(work.index+1==input.count)
                    }.font(.system(size:13,weight:.bold)).padding(.horizontal,4).background(.white,in:Capsule())
                }
            }.padding(.vertical,10)
        }.frame(height:work.mode == 2 ? 194:340).background(Color(rgb:0xE5EBF2))
    }
}

struct Bench:View {
    @EnvironmentObject var store:Store
    @Environment(\.requestReview) var requestReview
    @StateObject private var work = Workbench()
    @AppStorage("style") private var preferred = 0
    @AppStorage("strip") private var strip = true
    @AppStorage("dpi") private var dpi = 150
    @State private var picks:[PhotosPickerItem] = []
    @State private var importing = false
    @State private var settings = false
    @State private var showingPrivacy = false
    @State private var paywall = false
    @State private var search = false
    @State private var query = ""
    @State private var confirm = false
    @State private var proof = false
    private func t(_ key:String)->String { store.t(key) }

    var body:some View {
        VStack(spacing:10) {
            header.padding(.horizontal,15)
            segments.padding(.horizontal,15)
            ScrollView {
                VStack(spacing:12) {
                    actions.padding(.horizontal,16)
                    SheetCanvas(work:work)
                    VStack(spacing:12) {
                        if work.mode == 2 { inspector } else { controls }
                        verification
                        Button { prepare(false) } label:{
                            Label(t(work.mode == 2 ? "save":"export"),systemImage:"square.and.arrow.up")
                                .font(.system(size:16,weight:.bold)).foregroundColor(.white)
                                .frame(maxWidth:.infinity,minHeight:49).card(slate,slate)
                        }
                        if work.mode != 1 {
                            Picker("",selection:$work.png) {
                                Text("JPEG").tag(false)
                                Text("PNG").tag(true)
                            }.pickerStyle(.segmented).onChange(of:work.png) { _ in work.verified = false }
                        }
                        if work.mode != 2 {
                            Text(t("hint")).font(.footnote).foregroundColor(.secondary)
                        }
                    }.padding(.horizontal,16)
                }.padding(.vertical,6)
            }
        }.padding(.top,6).background(paper.ignoresSafeArea())
        .foregroundColor(ink).tint(signal).buttonStyle(.plain)
        .font(.custom("Inter-Medium",size:14)).minimumScaleFactor(0.73)
        .disabled(work.busy)
        .overlay { if work.busy { ProgressView().padding(24).card() } }
        .task { if work.input == nil { work.demo(1,defaultStyle:preferred) } }
        .onChange(of:picks) { items in
            guard !items.isEmpty else { return }
            work.photos(items,defaultStyle:preferred)
            picks = []
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.pdf]) { result in
            if case .success(let url) = result { work.imported(url,defaultStyle:preferred) }
            else { work.error = "fileerror" }
        }
        .sheet(item:$work.share) { item in ActivitySheet(files:item.urls) }
        .sheet(isPresented:$settings) { preferences }
        .sheet(isPresented:$paywall) { proSheet }
        .alert(t("search"),isPresented:$search) {
            TextField(t("search"),text:$query)
            Button(t("scan")) { work.scan(query.trimmingCharacters(in:.whitespacesAndNewlines)) }
            Button(t("cancel"),role:.cancel) {}
        }
        .alert(t("strip"),isPresented:$confirm) {
            Button(t("save")) { perform() }
            Button(t("cancel"),role:.cancel) {}
        }
        .alert("BlurVault",isPresented:Binding(get:{work.error != nil},set:{if !$0 { work.error = nil }})) {
            Button("OK") { work.error = nil }
        } message:{ Text(t(work.error ?? "")) }
    }
    private var header:some View {
        HStack(spacing:7) {
            Text("BlurVault").font(.custom("Inter-Bold",size:25)).tracking(-1)
            VaultStatusPill(text:t("offline"))
            Spacer(minLength:0)
            tool("square.and.arrow.up","proof") { prepare(true) }
            tool("crown","pro") { paywall = true }
            tool("gearshape","settings") { settings = true }
        }.lineLimit(1)
    }
    private func tool(_ symbol:String,_ key:String,_ action:@escaping ()->Void)->some View {
        Button(action:action) { Image(systemName:symbol).font(.system(size:19)).frame(width:34,height:38) }
            .accessibilityLabel(t(key))
    }
    private var segments:some View {
        HStack(spacing:2) {
            ForEach(modes.indices,id:\.self) { n in
                let on = work.mode == n
                Button {
                    if !on { work.select(n,defaultStyle:preferred) }
                } label:{
                    HStack(spacing:4) {
                        if on { Image(systemName:["photo","doc.text","shield"][n]) }
                        Text(t(modes[n])).bold().lineLimit(1)
                    }.foregroundColor(on ? signal:slate)
                    .frame(maxWidth:.infinity,minHeight:35)
                    .background(on ? Color.white:Color.clear,in:RoundedRectangle(cornerRadius:8))
                }
            }
        }.padding(3).background(Color(rgb:0xE8EDF3),in:RoundedRectangle(cornerRadius:11))
    }
    private var actions:some View {
        HStack(spacing:8) {
            if work.mode == 1 {
                Menu {
                    Button(t("importpdf")) { importing = true }
                    Button(t("sample")) { work.demo(1,defaultStyle:preferred) }
                } label:{
                    HStack {
                        Image(systemName:"folder")
                        Text(work.input?.name ?? t("importpdf")).lineLimit(1).bold()
                        Image(systemName:"chevron.down").font(.caption)
                    }
                }
            } else {
                PhotosPicker(selection:$picks,maxSelectionCount:work.mode == 2 || !store.pro ? 1:nil,
                             matching:.images,preferredItemEncoding:.current) {
                    Label(t("pick"),systemImage:"photo").bold()
                }
                Button(t("sample")) { work.demo(work.mode,defaultStyle:preferred) }.foregroundColor(teal)
            }
            Spacer(minLength:0)
            if work.mode != 2 {
                tool("arrow.uturn.backward","undo") { work.undo() }.disabled(work.history.isEmpty)
                tool("arrow.uturn.forward","redo") { work.undo(true) }.disabled(work.future.isEmpty)
                tool("viewfinder","scan") { work.scan() }
                if work.mode == 1 { tool("magnifyingglass","search") { search = true } }
            }
        }.frame(minHeight:36)
    }
    private var controls:some View {
        VStack(spacing:10) {
            HStack {
                Text(t("style")).bold()
                Spacer()
                Text("\(work.areas.filter(\.active).count) " + t("areas")).font(.footnote)
                Button(t("clear")) { work.edit([]) }.foregroundColor(signal)
            }
            HStack(spacing:8) {
                ForEach(0..<(work.mode == 1 ? 2:4),id:\.self) { i in
                    let on = work.style == i
                    Button {
                        work.style = i
                        work.redraw()
                    } label:{
                        VStack(spacing:3) {
                            Image(systemName:["rectangle.fill","square.grid.3x3.fill","drop","snowflake"][i])
                            Text(t(styles[i])).bold().lineLimit(1)
                        }.frame(maxWidth:.infinity,minHeight:48)
                            .foregroundColor(on ? signal:ink)
                            .card(on ? Color(rgb:0xFFF1F3):.white,on ? signal:cardEdge)
                    }
                }
                Button { work.draw(CGRect(x:0.26,y:0.46,width:0.48,height:0.08)) } label:{
                    VStack(spacing:3) {
                        Image(systemName:"plus")
                        Text(t("add")).lineLimit(1)
                    }.frame(maxWidth:.infinity,minHeight:48).card()
                }
            }
            if work.style != 0 {
                Slider(value:$work.power,in:0...1).accessibilityLabel(t("strength"))
                    .onChange(of:work.power) { _ in work.redraw() }
            }
        }
    }
    private var inspector:some View {
        VStack(alignment:.leading,spacing:8) {
            let groups = ["GPS","Model","DateTime"].filter { group in work.tags.keys.contains { $0.contains(group) } }.count
            let risk = t("risk")+" (\(work.tags.count)) · \(groups)/3"
            Text(t("before") + "  ·  " + (work.tags.isEmpty ? t("none") : risk))
                .bold().foregroundColor(work.tags.isEmpty ? teal:signal)
            ForEach(work.tags.keys.sorted(),id:\.self) { key in
                HStack {
                    Text(key).bold()
                    Spacer()
                    Text(work.tags[key] ?? "").multilineTextAlignment(.trailing)
                }.font(.footnote)
            }
        }.frame(maxWidth:.infinity,alignment:.leading).padding(14).card()
    }
    private var resolution:String { work.mode == 1 ? t("flat") : t("clean") }
    private var verification:some View {
        HStack {
            Image(systemName:work.verified ? "checkmark.shield.fill":"shield")
            Text((work.verified ? t("verified"):t("target"))+" · "+resolution).bold()
        }.font(.footnote).foregroundColor(Color(rgb:0x086B64))
            .frame(maxWidth:.infinity,minHeight:38).card(Color(rgb:0xE4F7F3),Color(rgb:0x99DCD2))
    }
    private func prepare(_ card:Bool) {
        guard let input = work.input else { return }
        if !card && !store.pro && !input.demo && input.count > (input.mode == 1 ? 2:1) {
            paywall = true
            return
        }
        proof = card
        if !strip && work.mode != 1 && !card { confirm = true }
        else { perform() }
    }
    private func perform() {
        let lines = [t("proof"),t("verified"),resolution,t("offline")+" · "+t(modes[work.mode])+" × \(work.input?.count ?? 1)"]
        work.export(pro:store.pro,dpi:dpi,proof:proof ? lines:nil)
    }
    private var privacyButton:some View {
        Button(t("privacy")) { showingPrivacy = true }
            .sheet(isPresented:$showingPrivacy) { PrivacyBrowser(url:store.privacy) }
    }
    private var preferences:some View {
        NavigationStack {
            Form {
                Picker(t("language"),selection:$store.lang) {
                    ForEach(languages.indices,id:\.self) { i in Text(languageNames[i]).tag(languages[i]) }
                }
                privacyButton
                Picker(t("defaultstyle"),selection:$preferred) {
                    ForEach(styles.indices,id:\.self) { n in Text(t(styles[n])).tag(n) }
                }
                Toggle(t("strip"),isOn:$strip)
                Picker("PDF · DPI",selection:$dpi) { Text("150").tag(150); Text("200").tag(200) }
                restore
                Button(t("rate")) { requestReview() }
            }.navigationTitle(t("settings")).toolbar { Button(t("done")) { settings = false } }
        }.tint(signal)
    }
    private var restore:some View {
        Group {
            Button(t("restore")) { Task { await store.restore() } }.disabled(store.busy)
            if let key = store.notice { Text(t(key)).foregroundColor(teal) }
        }
    }
    private var proSheet:some View {
        VStack(spacing:22) {
            Image("blurvault_brand").resizable().frame(width:86,height:86).clipShape(RoundedRectangle(cornerRadius:20))
            Text("BlurVault Pro").font(.title.bold())
            Text(t("benefits")).multilineTextAlignment(.center)
            Button(store.pro ? t("forever") : t("unlock") + (store.product.map { " · " + $0.displayPrice } ?? "")) {
                Task { await store.buy() }
            }.buttonStyle(.borderedProminent).disabled(store.busy || store.pro)
            restore
            privacyButton
            Button(t("done")) { paywall = false }
        }.padding(24).tint(signal).presentationDetents([.medium,.large])
    }
}
