import SwiftUI
import StoreKit
import UniformTypeIdentifiers
import Combine
import SafariServices

private struct PrivacyBrowser: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

@main struct VoicePureApp: App {
    var body: some Scene { WindowGroup { Console().preferredColorScheme(.dark) } }
}

extension Color {
    init(rgb: Int) {
        self.init(red:Double((rgb >> 16)&255)/255,green:Double((rgb >> 8)&255)/255,blue:Double(rgb&255)/255)
    }
    static let night = Color(rgb:0x0D0A1A), panel = Color(rgb:0x17122B)
    static let edge = Color(rgb:0x352958), violet = Color(rgb:0x8B5CF6)
    static let lavender = Color(rgb:0xCEB5FF), studioMint = Color(rgb:0x10B981)
    static let bright = Color(rgb:0x55EDBB)
}
extension Font {
    static func inter(_ size: CGFloat, _ bold: Bool = false) -> Font {
        .custom(bold ? "Inter-Bold" : "Inter-Medium",size:size)
    }
}

struct StudioPill: View {
    let text: String
    var color: Color = .lavender
    var fill: Color = Color(rgb:0x372756)
    var body: some View {
        Text(text).font(.inter(12,true)).foregroundColor(color).padding(.horizontal,8).padding(.vertical,6)
            .background(fill,in:RoundedRectangle(cornerRadius:9))
    }
}

private extension View {
    func box(_ color: Color = .panel, radius: CGFloat = 16, border: Color = .edge) -> some View {
        background(color,in:RoundedRectangle(cornerRadius:radius))
            .overlay(RoundedRectangle(cornerRadius:radius).stroke(border))
    }
}

struct Waveform: View {
    let raw, clean: [Double]
    var fraction: Double?
    var active = true
    var referencePeak: Double = 0
    var body: some View {
        Canvas { context, size in
            let mid = size.height/2
            let scale = max(0.001,referencePeak,raw.max() ?? 0,clean.max() ?? 0)
            let dx = size.width/CGFloat(max(1,raw.count,clean.count))
            for i in 0..<15 {
                let x = CGFloat(i)*size.width/14
                var line = Path()
                line.move(to:CGPoint(x:x,y:0))
                line.addLine(to:CGPoint(x:x,y:size.height))
                context.stroke(line,with:.color(.edge),style:StrokeStyle(lineWidth:1,dash:[2,5]))
            }
            for (values,color) in [(raw,Color.violet),(clean,Color.studioMint.opacity(active ? 1 : 0.35))] {
                var bars = Path()
                for (i,value) in values.enumerated() {
                    let h = max(1,mid*CGFloat(value/scale)*0.91)
                    let x = dx*(CGFloat(i)+0.5)
                    bars.move(to:CGPoint(x:x,y:mid-h))
                    bars.addLine(to:CGPoint(x:x,y:mid+h))
                }
                context.stroke(bars,with:.color(color),style:StrokeStyle(lineWidth:dx*0.68,lineCap:.round))
            }
            if let fraction {
                let x = CGFloat(fraction)*size.width
                context.fill(Path(CGRect(x:x-0.8,y:5,width:1.6,height:size.height-5)),with:.color(.white))
                context.fill(Path(ellipseIn:CGRect(x:x-4,y:1,width:8,height:8)),with:.color(.white))
            }
        }
    }
}

struct Console: View {
    @StateObject private var s = Store()
    @StateObject private var a = Studio()
    @AppStorage("wav") private var wav = false
    @AppStorage("strip") private var strip = true
    @AppStorage("used") private var used = 0
    @Environment(\.scenePhase) private var scene
    @Environment(\.requestReview) private var requestReview
    @State private var rating = false
    @State private var showingPrivacy = false
    private let clock = Timer.publish(every:0.05,on:.main,in:.common).autoconnect()
    private let keys = ["podcast","outdoor","fan","room","custom_mix"]
    private var ready: Bool { a.result?.mix == a.mix && a.progress.isEmpty }
    private func time(_ t: Double) -> String { String(format:"%02d:%02d",Int(t)/60,Int(t)%60) }
    private func meter(_ r: Render) -> String { String(format:"%+.1f ",r.reduction)+s.t("removed") }

    var body: some View {
        ZStack {
            RadialGradient(colors:[Color(rgb:0x251840),.night],center:.topLeading,startRadius:0,endRadius:440).ignoresSafeArea()
            ScrollView {
                VStack(spacing:13) {
                    header
                    if let r = a.result { hero(r) }
                    sources
                    controls
                    footer
                }.padding(.horizontal,16).padding(.vertical,12)
            }.disabled(!a.progress.isEmpty)
            if !a.progress.isEmpty {
                ProgressView(s.t("processing")+" "+a.progress).padding(24).box()
            }
        }
        .font(.inter(14)).tint(.lavender).buttonStyle(.plain)
        .onReceive(clock) { _ in a.tick() }
        .onChange(of:scene) { if $0 != .active { a.pause() } }
        .task { if a.result == nil { a.load() } }
        .task { await s.listen() }
        .task { await s.refresh(); await s.loadProduct() }
        .fileImporter(isPresented:$a.importing,allowedContentTypes:[.audio,.movie],allowsMultipleSelection:a.batch) { event in
            switch event {
            case .success(let items):
                if a.batch && s.pro { a.runBatch(items,wav:wav,strip:strip) }
                else if let url = items.first { a.load(url) }
            case .failure: a.error = true
            }
        }
        .sheet(item:$a.panel,onDismiss:{ a.sheetDismissed() }) { panel in
            switch panel {
            case .share: if let image = a.card { ShareCard(image:image) }
            case .destination:
                Destination(urls:a.urls) { success in
                    if success && a.countFree { used += 1 }
                    a.countFree = false
                    a.panel = nil
                }
            default: sheet(panel)
            }
        }
        .alert(s.t("fileerror"),isPresented:$a.error) { Button(s.t("done")) {} }
    }

    private var header: some View {
        HStack(spacing:12) {
            Image("voicepure_brand").resizable().frame(width:35,height:35).clipShape(RoundedRectangle(cornerRadius:10))
            Text("VoicePure").font(.inter(22,true)).lineLimit(1).minimumScaleFactor(0.72)
            Spacer(minLength:0)
            Button {
                if let r = a.result {
                    let renderer = ImageRenderer(content:report(r))
                    renderer.scale = 1
                    a.card = renderer.uiImage
                    if a.card != nil { a.panel = .share } else { a.error = true }
                }
            } label: { Image(systemName:"square.and.arrow.up") }.disabled(!ready).accessibilityLabel(s.t("share"))
            Button { a.panel = .pro } label: {
                Label("Pro",systemImage:"crown").font(.inter(13,true)).foregroundColor(.lavender)
                    .padding(.horizontal,10).frame(height:34).box(Color(rgb:0x342354),radius:18,border:Color(rgb:0x594082))
            }
            Button { a.panel = .settings } label: { Image(systemName:"gearshape") }.accessibilityLabel(s.t("settings"))
        }.font(.system(size:19))
    }
    private func hero(_ r: Render) -> some View {
        VStack(spacing:10) {
            HStack(spacing:6) {
                Text(s.t(r.source.demo.map { demos[$0] } ?? "file_track")).font(.inter(16,true)).lineLimit(2).minimumScaleFactor(0.75)
                if r.source.demo != nil { StudioPill(text:s.t("demo")) }
                Spacer(minLength:0)
                StudioPill(text:a.mix == r.mix ? meter(r) : "…",color:.bright,fill:Color(rgb:0x103330))
            }
            GeometryReader { geo in
                Waveform(raw:r.before,clean:r.after,fraction:a.position/r.source.seconds,active:a.clean)
                    .contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged { drag in
                        a.seek(Double(drag.location.x/max(1,geo.size.width))*r.source.seconds)
                    })
                    .accessibilityElement().accessibilityLabel(s.t("seek")).accessibilityValue(time(a.position))
                    .accessibilityAdjustableAction { a.seek(a.position + ($0 == .increment ? 1 : -1)) }
            }.frame(height:99)
            HStack { Text(time(a.position)); Spacer(); Text(time(r.source.seconds)).foregroundColor(.secondary) }
                .font(.system(size:12,design:.monospaced))
            HStack(spacing:34) {
                Button { a.seek(a.position-10) } label: { Image(systemName:"backward.fill") }.accessibilityLabel("−10 s")
                Button { a.toggle() } label: {
                    Image(systemName:a.playing ? "pause.fill" : "play.fill")
                        .foregroundColor(.panel).frame(width:48,height:48).background(.white,in:Circle())
                }.accessibilityLabel(s.t(a.playing ? "pause" : "play"))
                Button { a.seek(a.position+10) } label: { Image(systemName:"forward.fill") }.accessibilityLabel("+10 s")
            }.font(.system(size:19))
            HStack(spacing:4) {
                compareButton(false)
                compareButton(true)
            }.padding(4).box(.night)
        }.padding(14).box(Color(rgb:0x1B1532),radius:22)
    }
    private func compareButton(_ processed: Bool) -> some View {
        let active = a.clean == processed
        let fill = Color(rgb:processed ? 0x133C37 : 0x352259)
        return Button { a.compare(processed) } label: {
            Label(processed ? "VoicePure" : s.t("original"),systemImage:processed ? "sparkles" : "waveform")
                .font(.inter(14,true)).frame(maxWidth:.infinity,minHeight:37)
                .foregroundColor(active ? (processed ? Color.bright : .lavender) : .secondary)
                .background(active ? fill : Color.clear,in:RoundedRectangle(cornerRadius:11))
        }
    }
    private var sources: some View {
        HStack(spacing:9) {
            Button { a.batch = false; a.importing = true } label: {
                Label(s.t("import_file"),systemImage:"folder.badge.plus")
                    .frame(maxWidth:.infinity,minHeight:46).foregroundColor(.lavender).box(Color(rgb:0x2C1D50))
            }
            Menu {
                ForEach(0..<3,id:\.self) { i in
                    Button(s.t(demos[i])) { a.load(kind:i,autoplay:true) }
                }
            } label: {
                Label(s.t("try_demo"),systemImage:"waveform")
                    .padding(.horizontal,14).frame(minHeight:46).box()
            }
        }.font(.inter(13,true)).lineLimit(2).minimumScaleFactor(0.78)
    }
    private var controls: some View {
        VStack(spacing:11) {
            HStack {
                Text(s.t("studio")).font(.inter(18,true))
                Spacer()
                Button { a.change(presets[1]) } label: { Label(s.t("reset"),systemImage:"arrow.counterclockwise") }
                    .foregroundColor(.lavender)
            }
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:7) {
                    ForEach(0..<5,id:\.self) { i in
                        let active = (presets.firstIndex(of:a.mix) ?? 4) == i
                        Button {
                            if i == 4 { a.panel = .custom } else { a.change(presets[i]) }
                        } label: {
                            Text(s.t(keys[i])).font(.inter(13)).padding(.horizontal,12).frame(height:34)
                                .box(active ? Color(rgb:0x382463) : .panel,radius:18,border:active ? .violet : .edge)
                        }
                    }
                }.padding(1)
            }
            VStack(spacing:5) {
                dial("strength","waveform",\.strength,0...100,"%.0f%%")
                dial("natural","point.3.connected.trianglepath.dotted",\.natural,0...100,"%.0f%%")
                dial("rumble","wind",\.wind,40...200,"%.0f Hz")
                dial("clarity","sparkles",\.presence,0...6,"+%.1f dB")
            }.padding(14).box(.panel,radius:21)
        }
    }
    private func dial(_ key: String, _ icon: String, _ path: WritableKeyPath<Mix,Double>,
                      _ range: ClosedRange<Double>, _ format: String) -> some View {
        let binding = Binding(get:{ a.mix[keyPath:path] },set:{ value in
            var next = a.mix
            next[keyPath:path] = value
            a.change(next)
        })
        return VStack(spacing:0) {
            HStack {
                Image(systemName:icon).foregroundColor(.lavender)
                Text(s.t(key))
                Spacer()
                Text(String(format:format,binding.wrappedValue)).foregroundColor(.lavender)
            }
            Slider(value:binding,in:range,step:range.upperBound == 6 ? 0.1 : 1)
                .tint(.violet).accessibilityLabel(s.t(key))
        }
    }
    private var footer: some View {
        HStack {
            Button {
                a.format = wav && s.pro ? 1 : 0
                a.panel = .export
            } label: {
                Label(s.t("export_audio"),systemImage:"arrow.down.to.line").font(.inter(16,true))
                    .frame(maxWidth:.infinity,minHeight:52)
                    .background(LinearGradient(colors:[.violet,Color(rgb:0x7544E7)],startPoint:.leading,endPoint:.trailing),
                                in:RoundedRectangle(cornerRadius:16))
            }.disabled(!ready)
            Button {
                if s.pro { a.batch = true; a.importing = true } else { a.panel = .pro }
            } label: { Image(systemName:"square.3.layers.3d").font(.title2).frame(width:54,height:52).box() }
                .accessibilityLabel(s.t("batch"))
        }
    }

    private func sheet(_ panel: Panel) -> some View {
        NavigationStack {
            List {
                switch panel {
                case .settings: settings
                case .pro:
                    Text(s.t("benefits"))
                    if s.pro { Text(s.t("forever")).foregroundColor(.bright) }
                    else if let price = s.product?.displayPrice {
                        Button(s.t("unlock")+" · "+price) { Task { await s.buy() } }.disabled(s.busy)
                    } else {
                        Button(s.t("retry")) { Task { await s.loadProduct() } }
                    }
                    restore
                    privacyButton
                case .export:
                    if !s.pro { Text(s.t("free_limit")+" · "+String(max(0,3-used))) }
                    ForEach(0..<4,id:\.self) { i in
                        if i < 3 || a.result?.source.video == true {
                            Button { a.format = i } label: {
                                HStack {
                                    Text((i == 3 ? s.t("video")+" · " : "")+formats[i])
                                    if i > 0 && !s.pro { StudioPill(text:"Pro") }
                                    Spacer()
                                    if a.format == i { Image(systemName:"checkmark") }
                                }
                            }
                        }
                    }
                    Button(s.t("save")) {
                        if !s.pro && (a.format != 0 || used >= 3 || (a.result?.source.seconds ?? 0) > 90) { a.panel = .pro }
                        else { a.save(strip:strip,free:!s.pro) }
                    }
                case .custom:
                    Picker(s.t("notch"),selection:Binding(get:{ a.mix.hum },set:{ value in
                        var next = a.mix; next.hum = value; a.change(next)
                    })) {
                        Text("50 Hz").tag(50)
                        Text("60 Hz").tag(60)
                    }
                default: EmptyView()
                }
                if let notice = s.notice { Text(s.t(notice)).foregroundColor(.lavender) }
            }
            .scrollContentBackground(.hidden).background(Color.night)
            .navigationTitle(panel == .pro ? "VoicePure Pro" : s.t(panel == .export ? "export_audio" : panel == .custom ? "custom_mix" : "settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(s.t("done")) { s.notice = nil; a.panel = nil } }
        }
        .tint(.lavender)
        .presentationDetents([.medium,.large])
        .sheet(isPresented: $showingPrivacy) { PrivacyBrowser(url: s.privacy) }
    }
    private var privacyButton: some View {
        Button(s.t("privacy")) { showingPrivacy = true }
    }
    private var restore: some View {
        Button(s.t("restore")) { Task { await s.restore() } }.disabled(s.busy)
    }
    @ViewBuilder private var settings: some View {
        Picker(s.t("language"),selection:$s.lang) {
            ForEach(languages.indices,id:\.self) { i in Text(languageNames[i]).tag(languages[i]) }
        }
        privacyButton
        Picker(s.t("default_format"),selection:Binding(get:{ wav },set:{ value in
            if value && !s.pro { a.panel = .pro } else { wav = value }
        })) {
            Text("M4A").tag(false)
            Text("WAV").tag(true)
        }
        Toggle(s.t("strip"),isOn:$strip)
        restore
        Button(s.t("rate")) { rating = true }
            .confirmationDialog(s.t("rate"),isPresented:$rating,titleVisibility:.visible) {
                Button(s.t("rate")) { requestReview() }
                Button(s.t("later"),role:.cancel) {}
            }
    }

    private func report(_ r: Render) -> some View {
        let peak = max(r.before.max() ?? 0,r.after.max() ?? 0)
        return VStack(alignment:.leading,spacing:30) {
            Text("VoicePure").font(.inter(78,true))
            Text(s.t("report")).font(.inter(44)).foregroundColor(.lavender)
            Spacer()
            Text(meter(r)).font(.inter(94,true)).foregroundColor(.bright).lineLimit(1).minimumScaleFactor(0.55)
            Text(s.t("original")).font(.inter(38,true)).foregroundColor(.lavender)
            Waveform(raw:r.before,clean:[],referencePeak:peak).frame(height:245)
            Text("VoicePure").font(.inter(38,true)).foregroundColor(.bright)
            Waveform(raw:[],clean:r.after,referencePeak:peak).frame(height:245)
            Spacer()
            Text(s.t("offline")).font(.inter(34))
        }
        .padding(78).frame(width:1080,height:1350).background(Color.night).foregroundColor(.white)
    }
}
