import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import PhotosUI
import CoreTransferable

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb>>16)/255,green:Double(rgb>>8 & 255)/255,blue:Double(rgb & 255)/255)
    }
    static let obsidian = Color(rgb:0x101217), deck = Color(rgb:0x191C24), edge = Color(rgb:0x2A2F3D)
    static let cinema = Color(rgb:0xFF4D2E), amber = Color(rgb:0xF5B731), titanium = Color(rgb:0xF4F6FA)
    static let muted = Color(rgb:0xA8AFBF)
}
extension Font {
    static func deck(_ size: CGFloat, _ bold: Bool = false) -> Font {
        .custom(bold ? "Inter-Bold" : "Inter-Medium",size:size)
    }
}
extension View {
    func panel(_ fill: Color = .deck, border: Color = .edge) -> some View {
        background(RoundedRectangle(cornerRadius:18).fill(fill))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(border,lineWidth:0.8))
    }
    func cta(_ primary: Bool = true) -> some View {
        font(.deck(primary ? 17 : 15,true)).lineLimit(1).minimumScaleFactor(0.65)
            .foregroundColor(.white).frame(maxWidth:.infinity).frame(height:primary ? 56 : 48)
            .panel(primary ? .cinema : .deck,border:primary ? .cinema : .edge)
    }
}
let locales = ["en","zh-Hant","zh-Hans","ja","ko","de","fr","es","pt-BR","it"]
let languageNames = ["English","繁體中文","简体中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano"]
let privacyURL = URL(string:"https://256btc.com/privacy/")!

enum Route: Hashable { case editor(String), style(String), models, settings }
struct ShareItem: Identifiable { let url: URL; var id: URL { url } }

struct MovieFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType:.movie) { received in
            let dest = CaptionProject.folder.appendingPathComponent(UUID().uuidString+"."+received.file.pathExtension)
            try FileManager.default.copyItem(at:received.file,to:dest)
            return MovieFile(url:dest)
        }
    }
}

@MainActor
final class Studio: ObservableObject {
    @Published var projects = [CaptionProject]()
    @Published var path = [Route]()
    @Published var busy = false
    @Published var notice: String?
    @Published var share: ShareItem?
    @Published var reviewEvent = 0
    @Published var language = UserDefaults.standard.string(forKey:"lang") ??
        Bundle.main.preferredLocalizations.first ?? "en" {
        didSet { UserDefaults.standard.set(language,forKey:"lang") }
    }
    @Published var engine = UserDefaults.standard.string(forKey:"engine") ?? "instant" {
        didSet { UserDefaults.standard.set(engine,forKey:"engine") }
    }
    private let indexURL = CaptionProject.folder.appendingPathComponent("projects.json")
    private var verified = false
    init() {
        do {
            var folder = CaptionProject.folder
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? folder.setResourceValues(values)
            if FileManager.default.fileExists(atPath:indexURL.path) {
                projects = try JSONDecoder().decode([CaptionProject].self,from:Data(contentsOf:indexURL))
            } else { projects = [try CaptionProject.demoProject()] }
        } catch { notice = "file_error" }
    }
    func t(_ key: String) -> String {
        let path = Bundle.main.path(forResource:language,ofType:"lproj")
        return (path.flatMap { Bundle(path:$0) } ?? Bundle.main).localizedString(forKey:key,value:nil,table:nil)
    }
    func save() {
        do { try JSONEncoder().encode(projects).write(to:indexURL,options:.atomic) }
        catch { notice = "file_error" }
    }
    func card(_ project: CaptionProject, ms: Int) {
        do {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("CueWeave.png")
            try ShareCardRenderer.png(project,at:ms).write(to:url,options:.atomic)
            share = ShareItem(url:url)
        } catch { notice = "file_error" }
    }
    func exported(_ url: URL, video: Bool) {
        verified = video
        share = ShareItem(url:url)
    }
    func shared(_ ok: Bool) {
        if ok, share?.url.pathExtension == "srt" { verified = true }
    }
    func closed() {
        if verified { verified = false; reviewEvent += 1 }
    }
    func add(_ item: PhotosPickerItem, subtitles: [CaptionCue]?) async {
        busy = true
        defer { busy = false }
        do {
            guard let movie = try await item.loadTransferable(type:MovieFile.self) else { throw StudioError.invalid }
            let url = movie.url
            let probe = try await ExportIntegrityVerifier.verify(url,sourceHadAudio:false)
            let ms = Int((probe.duration*1000).rounded())
            if let first = subtitles?.first, first.startMs >= ms {
                try? FileManager.default.removeItem(at:url)
                throw StudioError.invalid
            }
            var timeline = WordLockedTimelineEngine(cues:subtitles ?? [])
            var fallback = false
            if timeline.cues.isEmpty {
                do {
                    timeline = try await DualTranscriptionEngine.transcribe(url,variant:WhisperVariant(rawValue:engine),
                                                                            locale:Locale(identifier:language))
                } catch {
                    fallback = true
                    timeline.cues = [CaptionCue(words:[TimedWord(text:t("caption"),startMs:0,endMs:min(3000,ms))])]
                }
            }
            var project = CaptionProject(title:t("project")+" \(projects.count+1)",file:url.lastPathComponent,
                durationMs:ms,fps:Double(probe.nominalFrameRate),resolution:Int(min(probe.naturalSize.width,probe.naturalSize.height)),
                timeline:timeline)
            project.style.preset = StudioPreset(rawValue:UserDefaults.standard.string(forKey:"preset") ?? "") ?? .gold
            project.wave = (try? await DualTranscriptionEngine.waveform(url:url,duration:probe.duration)) ?? []
            projects.insert(project,at:0)
            save()
            path.append(.editor(project.id))
            if fallback { notice = "speech_error" }
        } catch { notice = "file_error" }
    }
}

@main
struct CueWeaveApp: App {
    @StateObject private var studio = Studio()
    @StateObject private var store = StoreManager()
    @StateObject private var models = ModelManager()
    var body: some Scene {
        WindowGroup {
            NavigationStack(path:$studio.path) {
                ProjectsDeckView()
                    .navigationDestination(for:Route.self) { route in
                        switch route {
                        case .settings: SettingsView()
                        case .models: ModelsAndPaywallView()
                        case .editor(let id):
                            if let i = studio.projects.firstIndex(where: { $0.id == id }) {
                                CaptionStudioEditorView(project:$studio.projects[i])
                            }
                        case .style(let id):
                            if let i = studio.projects.firstIndex(where: { $0.id == id }) {
                                StyleAndExportSheet(project:$studio.projects[i])
                            }
                        }
                    }
            }
            .overlay {
                if studio.busy {
                    ZStack { Color.black.opacity(0.6).ignoresSafeArea(); ProgressView(studio.t("working")).padding(24).panel() }
                }
            }
            .sheet(item:$studio.share,onDismiss:studio.closed) { item in
                ActivitySheet(url:item.url,complete:studio.shared)
            }
            .alert("CueWeave",isPresented: Binding(get:{ studio.notice != nil || store.notice != nil || models.failed },
                set:{ _ in studio.notice = nil; store.notice = nil; models.failed = false })) {
                Button("OK") {}
            } message: { Text(studio.t(studio.notice ?? store.notice ?? "model_error")) }
            .modifier(ReviewPromptManager())
            .environmentObject(studio).environmentObject(store).environmentObject(models)
            .environment(\.locale,Locale(identifier:studio.language))
            .font(.deck(15)).foregroundColor(.titanium).tint(.cinema).preferredColorScheme(.dark)
        }
    }
}
