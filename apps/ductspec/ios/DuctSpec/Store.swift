import SwiftUI
import StoreKit

let languages = ["en","zh-Hans","zh-Hant","ja","ko","de","fr","es","pt-BR","it"]
let languageNames = ["English","简体中文","繁體中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano"]
let sku = "com.lauraco.ductspec.pro_unlock"
let defaults: [String:Double] = ["pressure":118,"suction":57,"liquidp":303.6,"liquid":90,"sht":12,"sct":10,"outdoor":95,"wet":67,"returnair":75,"supply":57,"flow":1200,"tons":3,"friction":0.08,"ratio":2,"width":20,"height":10,"diameter":16,"staticp":0.5,"elevation":0]
let systems = ["°F / PSIG","°C / kPa","°C / bar"]
let privacyURL = "https://256btc.com/privacy/ductspec/?lang="
let reportKeys = ["pressure","liquidp","suction","liquid","sh","sc","air","flow","staticp","diameter","width","height","speed","friction","vp","elevation"]

struct Scale {
    let unit:String, factor:Double, offset:Double
    init(_ unit:String, _ factor:Double = 1, _ offset:Double = 0) {
        self.unit = unit; self.factor = factor; self.offset = offset
    }
    func base(_ x:Double) -> Double { (x-offset)/factor }
    func number(_ x:Double, _ digits:Int = 1) -> String {
        x.isFinite ? String(format:"%.*f",digits,x*factor+offset) : ""
    }
    func display(_ x:Double) -> String {
        guard x.isFinite else { return "—" }
        let digits = ["in.wg","in.wg/100ft","Pa/m","bar"].contains(unit) ? 3 : 1
        return number(x,digits) + (unit.hasPrefix("°") ? "" : " ") + unit
    }
}

func scale(_ key:String, _ system:Int) -> Scale {
    let m = system != 0
    switch key {
    case "pressure","liquidp": return [Scale("PSIG"),Scale("kPa",6.894757293),Scale("bar",0.06894757293)][system]
    case "suction","liquid","returnair","supply","outdoor","wet","bubble","dew": return m ? Scale("°C",5/9,-160/9) : Scale("°F")
    case "sh","sc","sht","sct","glide","air": return m ? Scale("°C",5/9) : Scale("°F")
    case "diameter","width","height": return m ? Scale("mm",25.4) : Scale("in")
    case "flow": return m ? Scale("L/s",0.47194745) : Scale("CFM")
    case "speed": return m ? Scale("m/s",0.00508) : Scale("FPM")
    case "vp","staticp": return m ? Scale("Pa",249.08891) : Scale("in.wg")
    case "friction": return m ? Scale("Pa/m",249.08891/30.48) : Scale("in.wg/100ft")
    case "elevation": return m ? Scale("m",0.3048) : Scale("ft")
    case "tons": return Scale("TR")
    default: return Scale("")
    }
}

struct Job: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var name,model,address,notes,fluid,verdict,material:String
    var readings:[String:Double]
    func lines(_ system:Int, _ include:Bool, _ t:(String)->String) -> [String] {
        var result = [name, date.formatted(date:.abbreviated,time:.shortened),model]
        if include { result.append(address) }
        result += [fluid + "   ·   " + t(verdict),t(material)]
        for key in reportKeys {
            if let value = readings[key] { result.append(t(key)+"   "+scale(key,system).display(value)) }
        }
        return result.filter { !$0.isEmpty } + [notes]
    }
}

@MainActor final class Store:ObservableObject {
    @Published var lang:String { didSet { UserDefaults.standard.set(lang,forKey:"lang") } }
    @Published var system:Int { didSet { UserDefaults.standard.set(system,forKey:"system") } }
    @Published var notice:String?
    @Published var pro = UserDefaults.standard.bool(forKey:"pro") {
        didSet { if !pro && !["R-454B","R-410A"].contains(fluid) { fluid = fluids[0] } }
    }
    @Published var busy = false
    @Published var product:Product?
    @Published var v = defaults
    @Published var fluid = fluids[0]
    @Published var mode = "size"
    @Published var fixed = false
    @Published var flex = false
    @Published var branch = false
    @Published var include = false
    @Published var jobs = [Job]()
    @Published var name = ""
    @Published var model = ""
    @Published var address = ""
    @Published var notes = ""
    @Published var verdict = "pass"
    private var damaged = false
    private let file = URL.applicationSupportDirectory.appending(path:"DuctSpec/jobs.json")
    init() {
        let selected = UserDefaults.standard.string(forKey:"lang") ?? Bundle.preferredLocalizations(from:languages).first ?? "en"
        lang = languages.contains(selected) ? selected : "en"
        let index = UserDefaults.standard.integer(forKey:"system")
        system = systems.indices.contains(index) ? index : 0
        v["elevation"] = UserDefaults.standard.double(forKey:"ft")
        do {
            var dir = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
            if FileManager.default.fileExists(atPath:file.path) {
                jobs = try JSONDecoder().decode([Job].self,from:Data(contentsOf:file))
            }
        } catch { damaged = true; notice = "fileerror" }
    }
    func write(_ next:[Job]) {
        guard !damaged else { notice = "fileerror"; return }
        do {
            try JSONEncoder().encode(next).write(to:file,options:[.atomic,.completeFileProtection])
            jobs = next
        } catch { notice = "fileerror" }
    }
    func t(_ key:String) -> String {
        let bundle = Bundle.main.path(forResource:lang,ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return bundle.localizedString(forKey:key,value:key,table:nil)
    }
    func set(_ key:String,_ value:Double) {
        let valid = abs(value) <= 1e6 && (key != "elevation" || (-1500...30000).contains(value))
        v[key] = valid ? value : .nan
        if valid && key == "elevation" { UserDefaults.standard.set(value,forKey:"ft") }
    }
    var ft:Double { pro ? v["elevation"] ?? 0 : 0 }
    var sat:Saturation? { PT.shared.at(fluid,v["pressure"] ?? .nan,ft:ft) }
    var charge:Charge? { Charge.solve(.shared,fluid,v,fixed,ft) }
    var duct:Duct? { Duct.solve(v,mode,flex,branch) }
    var air:Air? { Air(v) }
    func show(_ key:String,_ value:Double) -> String { scale(key,system).display(value) }
    func snapshot() -> Job? {
        guard let c = charge, let d = duct, let a = air, v["staticp"]?.isFinite == true else { return nil }
        var data = v.filter { reportKeys.contains($0.key) }
        data["sh"] = c.sh; data["sc"] = c.sc; data["air"] = a.delta; data["elevation"] = ft
        data["diameter"] = d.diameter; data["width"] = d.width; data["height"] = d.height
        data["friction"] = d.friction; data["speed"] = d.speed; data["vp"] = d.vp
        return Job(name:name,model:model,address:address,notes:notes,fluid:fluid,verdict:verdict,
                   material:flex ? "flex" : "metal",readings:data)
    }
    private func grant(_ value: Bool) {
        pro = value
        UserDefaults.standard.set(value,forKey:"pro")
    }
    private func apply(_ tx: StoreKit.Transaction) async {
        guard tx.productID == sku, tx.productType == .nonConsumable else { return }
        grant(tx.revocationDate == nil)
        await tx.finish()
    }
    func listen() async {
        for await result in StoreKit.Transaction.updates {
            if case .verified(let tx) = result { await apply(tx) }
        }
    }
    func refresh(restoring: Bool = false) async {
        var found = false
        var unverified = false
        for await result in StoreKit.Transaction.currentEntitlements {
            switch result {
            case .verified(let tx):
                if tx.productID == sku && tx.productType == .nonConsumable && tx.revocationDate == nil { found = true }
            case .unverified: unverified = true
            }
        }
        if found { grant(true) }
        else if !unverified { grant(false) }
        if restoring { notice = found ? "forever" : unverified ? "storeerror" : "notfound" }
    }
    func loadProduct() async {
        product = try? await Product.products(for: ["com.lauraco.ductspec.pro_unlock"]).first { $0.type == .nonConsumable }
    }
    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await AppStore.sync(); await refresh(restoring:true) }
        catch { notice = "storeerror" }
    }
    func buy() async {
        guard !busy && !pro else { return }
        busy = true
        defer { busy = false }
        if product == nil { await loadProduct() }
        guard let product else { notice = "storeerror"; return }
        do {
            switch try await product.purchase() {
            case .success(.verified(let tx)): await apply(tx)
            case .success(.unverified): notice = "storeerror"
            case .pending: notice = "pending"
            case .userCancelled: break
            @unknown default: notice = "storeerror"
            }
        } catch { notice = "storeerror" }
    }
}
