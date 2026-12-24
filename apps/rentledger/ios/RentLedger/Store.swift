import SwiftUI
import StoreKit
import LocalAuthentication
import Vision
import SafariServices

let languages = ["en","zh-Hans","zh-Hant","ja","ko","de","fr","es","pt-BR","it"]
let languageNames = ["English","简体中文","繁體中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano"]
let sku = "com.lauraco.rentledger.pro_unlock"

let privacyURL = "https://256btc.com/privacy/"

@MainActor final class Store:ObservableObject {
    @Published var lang:String { didSet { UserDefaults.standard.set(lang,forKey:"lang") } }
    @Published var notice:String?
    @Published var pro = UserDefaults.standard.bool(forKey:"pro")
    @Published var busy = false
    @Published var product:Product?
    @Published var lock = UserDefaults.standard.bool(forKey:"lock")
    @Published var locked = UserDefaults.standard.bool(forKey:"lock")
    @Published var book = Book()
    @Published var month = first(today)
    @Published var page = "roll"
    @Published var tab = "roll"
    @Published var selected = ""
    @Published var editing = ""
    @Published var share:Output?
    @Published var imports = [Rental]()
    var csvSource = ""
    var csvHeader = [String]()
    @Published var mapping = [Int]() 
    @Published var replacement:Book?
    var current:Rental? { book.units.first{$0.id==selected} ?? book.units.first }
    var file = URL.applicationSupportDirectory.appending(path:"RentLedger/ledger.json")
    private var damaged = false
    init() {
        let selected = UserDefaults.standard.string(forKey:"lang") ?? Bundle.preferredLocalizations(from:languages).first ?? "en"
        lang = languages.contains(selected) ? selected : "en"
        do {
            var dir = file.deletingLastPathComponent()
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
            if FileManager.default.fileExists(atPath:file.path) {
                book = try JSONDecoder().decode(Book.self,from:Data(contentsOf:file)).validated()
            } else { try write(Book.sample()) }
        } catch { damaged = true; notice = "fileerror" }
    }
    func write(_ next:Book, restore:Bool = false) throws {
        try requireValid(!damaged || restore)
        try JSONEncoder().encode(next.validated()).write(to:file,options:[.atomic,.completeFileProtection])
        book = next
        damaged = false
    }
    func run(_ action:() throws -> Void) {
        do { try action() } catch { notice = error is Invalid ? "invalid" : "fileerror" }
    }
    func change(_ update:(inout Book) throws -> Void) {
        run {
            var next = book
            try update(&next)
            try write(next)
        }
    }
    func export(_ name:String,_ data:Data) {
        run {
            let url = URL.temporaryDirectory.appending(path:UUID().uuidString+"-"+name)
            try data.write(to:url,options:[.completeFileProtection,.atomic])
            share = Output(url:url)
        }
    }
    func t(_ key:String) -> String {
        let bundle = Bundle.main.path(forResource:lang,ofType:"lproj").flatMap { Bundle(path:$0) } ?? .main
        return bundle.localizedString(forKey:key,value:key,table:nil)
    }
    func authenticate(toggle:Bool = false) {
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication,localizedReason:t("face")) { ok,_ in
            DispatchQueue.main.async {
                if ok {
                    if toggle {
                        self.lock.toggle()
                        UserDefaults.standard.set(self.lock,forKey:"lock")
                    }
                    self.locked = false
                } else { self.notice = "locked" }
            }
        }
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
        product = try? await Product.products(for: ["com.lauraco.rentledger.pro_unlock"]).first { $0.type == .nonConsumable }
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

struct Output:Identifiable { var id = UUID(); let url:URL }
struct ShareSheet:UIViewControllerRepresentable {
    let url:URL
    func makeUIViewController(context:Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems:[url],applicationActivities:nil)
        vc.completionWithItemsHandler = { _,_,_,_ in try? FileManager.default.removeItem(at:url) }
        return vc
    }
    func updateUIViewController(_ vc:UIActivityViewController,context:Context) {}
}
struct Policy:UIViewControllerRepresentable {
    func makeUIViewController(context:Context) -> SFSafariViewController { SFSafariViewController(url:URL(string:privacyURL)!) }
    func updateUIViewController(_ vc:SFSafariViewController,context:Context) {}
}
struct Scan {
    let image:String, amount:Int?
    static func read(_ data:Data) throws -> Scan {
        guard let source = UIImage(data:data) else { throw Invalid.data }
        let size = source.size
        let ratio = min(1,1600/max(size.width,size.height))
        let rect = CGRect(x:0,y:0,width:size.width*ratio,height:size.height*ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let normalized = UIGraphicsImageRenderer(size:rect.size,format:format).image{_ in source.draw(in:rect)}
        guard let jpeg = normalized.jpegData(compressionQuality:0.8), let image = normalized.cgImage else { throw Invalid.data }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try? VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
        let text = request.results?.compactMap{$0.topCandidates(1).first?.string}.joined(separator:"\n") ?? ""
        return Scan(image:jpeg.base64EncodedString(),amount:ExpenseReceiptParser.parse(text))
    }
}
