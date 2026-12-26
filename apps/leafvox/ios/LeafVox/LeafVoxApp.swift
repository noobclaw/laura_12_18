import SwiftUI
import UIKit

let languages = ["en","zh-Hant","zh-Hans","ja","ko","de","fr","es","pt-BR","it"]
let speechTags = ["en-US","zh-TW","zh-CN","ja-JP","ko-KR","de-DE","fr-FR","es-ES","pt-BR","it-IT"]
func languageName(_ tag: String) -> String { Locale(identifier:tag).localizedString(forIdentifier:tag) ?? tag }
extension LibraryStore {
    var localeID: String {
        Bundle.preferredLocalizations(from:languages,forPreferences:[shelf.language]).first ?? "en"
    }
    func t(_ key: String) -> String {
        let bundle = Bundle.main.path(forResource:localeID,ofType:"lproj").flatMap { Bundle(path:$0) }
        return (bundle ?? Bundle.main).localizedString(forKey:key,value:nil,table:nil)
    }
    func title(_ d: Document) -> String { d.sample && d.format == "TXT" ? t("guide") : d.title }
}
extension Color {
    init(hex: Int) { self.init(red:Double(hex>>16)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255) }
    static func adaptive(_ light: Int,_ dark: Int) -> Color {
        Color(uiColor:UIColor { traits in
            UIColor(Color(hex:traits.userInterfaceStyle == .dark ? dark : light))
        })
    }
    static let paper = adaptive(0xF7F4EC,0x111615)
    static let card = adaptive(0xFFFFFF,0x1A2220)
    static let ink = adaptive(0x17211E,0xF7F4EC)
    static let pine = adaptive(0x14453D,0x9BD6C2)
    static let amber = Color(hex:0xD9822B)
    static let forest = LinearGradient(colors:[Color(hex:0x1C584D),Color(hex:0x0D312B)],startPoint:.topLeading,endPoint:.bottomTrailing)
}
extension Font {
    static func editorial(_ size: CGFloat) -> Font { .custom("Georgia-Bold",size:size) }
    static func inter(_ size: CGFloat = 15,_ bold: Bool = false) -> Font { .custom(bold ? "Inter-Bold" : "Inter-Medium",size:size) }
}
extension View {
    func panel() -> some View {
        padding(15).background(Color.card,in:RoundedRectangle(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(Color.secondary.opacity(0.12)))
            .shadow(color:.black.opacity(0.05),radius:4,y:3)
    }
    func capsule() -> some View {
        padding(.horizontal,12).padding(.vertical,10).background(Color.pine.opacity(0.07),in:Capsule())
    }
}
struct Etching: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            for i in 0...32 {
                let u = CGFloat(i)/32
                var path = Path()
                path.move(to:CGPoint(x:0,y:h))
                path.addCurve(to:CGPoint(x:w,y:h*0.33),control1:CGPoint(x:w*u,y:h*0.38),control2:CGPoint(x:w*(1-u),y:h*(0.5+u)))
                context.stroke(path,with:.color(.yellow.opacity(0.38)),lineWidth:0.55)
            }
        }.clipped().allowsHitTesting(false)
    }
}
struct Wave: View {
    let progress: Double
    var mini = false
    var body: some View {
        Canvas { ctx,size in
            let count = mini ? 10 : 75
            let dx = size.width/CGFloat(count)
            for i in 0..<count {
                let amplitude = abs(sin(Double(i)*1.73)*cos(Double(i)*0.21))
                let h = size.height * CGFloat(0.17 + 0.82 * amplitude)
                let rect = CGRect(x:CGFloat(i)*dx,y:(size.height-h)/2,width:dx*0.6,height:h)
                let color: Color = mini ? .orange : (Double(i)/Double(count) < progress ? .pine : .secondary.opacity(0.22))
                ctx.fill(Path(roundedRect:rect,cornerRadius:2),with:.color(color))
            }
            if !mini { ctx.fill(Path(CGRect(x:size.width * CGFloat(progress),y:0,width:2,height:size.height)),with:.color(.amber)) }
        }
    }
}
@main @MainActor struct LeafVoxApp: App {
    @StateObject private var library: LibraryStore
    @StateObject private var engine: SystemSpeechEngine
    @AppStorage("night") var night = false
    @Environment(\.scenePhase) var phase
    init() {
        let lib = LibraryStore()
        _library = StateObject(wrappedValue:lib)
        _engine = StateObject(wrappedValue:SystemSpeechEngine(lib))
    }
    var body: some Scene {
        WindowGroup {
            LibraryView()
                .modifier(ReviewCard())
                .environmentObject(library).environmentObject(engine)
                .environmentObject(engine.studio).environmentObject(engine.store).environmentObject(engine.review)
                .environment(\.locale,Locale(identifier:library.localeID))
                .preferredColorScheme(night ? .dark : .light)
                .font(.inter()).tint(Color.pine).foregroundStyle(Color.ink)
                .task { await engine.store.observe() }
                .onChange(of:phase) { _,p in if p != .active { library.save() } }
        }
    }
}
