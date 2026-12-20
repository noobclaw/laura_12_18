import SwiftUI
import PDFKit
import PhotosUI
import StoreKit

let modes = ["photos","pdf","scrub"]
let styles = ["blackout","pixelate","blur","frost"]
let ink = Color(rgb:0x0F172A), signal = Color(rgb:0xE11D48), teal = Color(rgb:0x0D9488)
let cardEdge = Color(rgb:0xCBD5E1), paper = Color(rgb:0xF8FAFC), slate = Color(rgb:0x1E293B)
extension Color {
    init(rgb:Int) {
        self.init(red:Double(rgb >> 16)/255,green:Double((rgb >> 8) & 255)/255,blue:Double(rgb & 255)/255)
    }
}
struct Input {
    var urls:[URL]
    var mode:Int
    var demo:Bool
    var count:Int
    var name:String
    func data(_ index:Int) throws -> Data {
        try Data(contentsOf:urls[mode == 1 ? 0 : index],options:.mappedIfSafe)
    }
    func frame(_ index:Int) throws -> (UIImage,[String:String]) {
        let bytes = try data(index)
        if mode == 1 {
            guard let pdf = PDFDocument(data:bytes),let page = pdf.page(at:index) else { throw Engine.Failure.invalid }
            return try withExtendedLifetime(pdf) {
                let size = try Engine.pageSize(page)
                return (try Engine.raster(page,dpi:1400*72/max(size.width,size.height)),[:])
            }
        }
        return (try Engine.photo(bytes,limit:1400),try Engine.metadata(bytes))
    }
    func export(_ masks:[Int:[Area]],style:Int,power:CGFloat,dpi:Int,full:Bool,png:Bool) throws -> [URL] {
        let root = try temporaryFolder()
        if mode == 1 {
            let output = root.appendingPathComponent("BlurVault.pdf")
            try Engine.flatten(data(0),boxes:masks,style:style,power:power,dpi:dpi).write(to:output,options:.completeFileProtection)
            return [output]
        }
        return try urls.indices.map { i in
            try autoreleasepool {
                let image = try Engine.photo(data(i),limit:full || mode == 2 ? nil : 2048)
                let final = try Engine.burn(image,boxes:mode == 2 ? [] : masks[i] ?? [],style:style,power:power)
                let output = root.appendingPathComponent("BlurVault-\(i+1)." + (png ? "png":"jpg"))
                try Engine.encode(final,png:png).write(to:output,options:.completeFileProtection)
                return output
            }
        }
    }
}
func temporaryFolder() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("BlurVault/"+UUID().uuidString)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    return dir
}

struct SharedFiles:Identifiable {
    let id = UUID()
    let urls:[URL]
}
struct ActivitySheet:UIViewControllerRepresentable {
    let files:[URL]
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:files,applicationActivities:nil)
    }
    func updateUIViewController(_ vc:UIActivityViewController,context:Context) {}
}

@MainActor final class Workbench:ObservableObject {
    @Published var input:Input?
    @Published var index = 0
    @Published var original:UIImage?
    @Published var preview:UIImage?
    @Published var tags = [String:String]()
    @Published var boxes = [Int:[Area]]()
    @Published var history = [[Int:[Area]]]()
    @Published var future = [[Int:[Area]]]()
    @Published var busy = false
    @Published var verified = false
    @Published var share:SharedFiles?
    @Published var error:String?
    @Published var style = 0
    @Published var power:CGFloat = 0.55
    @Published var png = false
    var mode:Int { input?.mode ?? 1 }
    var areas:[Area] { boxes[index] ?? [] }
    private var revision = 0
    private struct Session {
        let input:Input
        let index:Int
        let boxes:[Int:[Area]]
        let history:[[Int:[Area]]]
        let future:[[Int:[Area]]]
        let style:Int
        let power:CGFloat
    }
    private var sessions = [Int:Session]()
    init() {
        try? FileManager.default.removeItem(at:FileManager.default.temporaryDirectory.appendingPathComponent("BlurVault"))
    }
    func run<T>(_ work:@escaping () throws -> T,then:@escaping (T)->Void) {
        guard !busy else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await Task.detached(priority:.userInitiated) { try work() }.value
                then(result)
            } catch { self.error = "fileerror" }
        }
    }
    func open(_ create:@escaping () throws -> Input,defaultStyle:Int) {
        run({
            let item = try create()
            return (item,try item.frame(0))
        }) { item,frame in
            self.sessions.removeValue(forKey:item.mode)
            self.input = item
            self.index = 0
            self.history = []
            self.future = []
            self.style = item.mode == 1 ? min(1,defaultStyle) : defaultStyle
            self.boxes = item.demo ? Dictionary(uniqueKeysWithValues:(0..<item.count).map {
                ($0,item.mode == 1 ? Area.invoice : item.mode == 0 ? Area.photo : [])
            }) : [:]
            self.show(frame)
        }
    }
    func select(_ next:Int,defaultStyle:Int) {
        guard next != mode,!busy else { return }
        if let input {
            sessions[mode] = Session(input:input,index:index,boxes:boxes,history:history,
                                     future:future,style:style,power:power)
        }
        guard let saved = sessions[next] else {
            demo(next,defaultStyle:defaultStyle)
            return
        }
        run({ try saved.input.frame(saved.index) }) { frame in
            self.input = saved.input
            self.index = saved.index
            self.boxes = saved.boxes
            self.history = saved.history
            self.future = saved.future
            self.style = saved.style
            self.power = saved.power
            self.show(frame)
        }
    }
    func demo(_ mode:Int,defaultStyle:Int) {
        open({
            let name = mode == 1 ? "Invoice_0482.pdf":"Demo.jpg"
            guard let url = Bundle.main.url(forResource:name,withExtension:nil) else { throw Engine.Failure.invalid }
            return Input(urls:[url],mode:mode,demo:true,count:mode == 1 ? 3:1,name:name)
        },defaultStyle:defaultStyle)
    }
    func imported(_ url:URL,defaultStyle:Int) {
        open({
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let dest = try temporaryFolder().appendingPathComponent("input.pdf")
            try FileManager.default.copyItem(at:url,to:dest)
            guard let pdf = PDFDocument(url:dest), !pdf.isLocked, pdf.pageCount>0 else { throw Engine.Failure.invalid }
            return Input(urls:[dest],mode:1,demo:false,count:pdf.pageCount,name:url.lastPathComponent)
        },defaultStyle:defaultStyle)
    }
    func photos(_ items:[PhotosPickerItem],defaultStyle:Int) {
        guard !items.isEmpty,!busy else { return }
        let selectedMode = mode
        busy = true
        Task {
            do {
                var urls = [URL]()
                let folder = try temporaryFolder()
                for item in items {
                    guard let bytes = try await item.loadTransferable(type:Data.self) else { throw Engine.Failure.invalid }
                    let url = folder.appendingPathComponent(UUID().uuidString)
                    try await Task.detached { try bytes.write(to:url,options:.completeFileProtection) }.value
                    urls.append(url)
                }
                busy = false
                open({ Input(urls:urls,mode:selectedMode,demo:false,count:urls.count,name:"") },defaultStyle:defaultStyle)
            } catch { busy = false; self.error = "fileerror" }
        }
    }
    func page(_ next:Int) {
        guard let input,(0..<input.count).contains(next) else { return }
        run({ try input.frame(next) }) { frame in
            self.index = next
            self.show(frame)
        }
    }
    func show(_ frame:(UIImage,[String:String])) {
        original = frame.0
        tags = frame.1
        preview = nil
        redraw()
    }
    func redraw() {
        verified = false
        revision += 1
        guard let original else { return }
        let id = revision, masks = areas, kind = style, strength = power
        Task {
            try? await Task.sleep(nanoseconds:45_000_000)
            guard id == revision else { return }
            let updated = await Task.detached {
                try? Engine.burn(original,boxes:masks,style:kind,power:strength)
            }.value
            guard id == revision else { return }
            preview = updated
            if updated == nil { error = "fileerror" }
        }
    }
    func edit(_ new:[Area]) {
        var next = boxes
        next[index] = new
        commit(next)
    }
    func commit(_ new:[Int:[Area]]) {
        history.append(boxes)
        future.removeAll()
        boxes = new
        redraw()
    }
    func undo(_ redo:Bool = false) {
        if redo,let next = future.popLast() { history.append(boxes); boxes = next }
        else if !redo,let last = history.popLast() { future.append(boxes); boxes = last }
        redraw()
    }
    func draw(_ rect:CGRect) {
        guard mode != 2 else { return }
        var next = areas
        if rect.width < 0.015 && rect.height < 0.015 {
            guard let hit = next.lastIndex(where:{ $0.rect.contains(rect.origin) }) else { return }
            next[hit].active.toggle()
        } else if rect.width>0,rect.height>0 { next.append(Area(rect)) }
        edit(next)
    }
    func scan(_ term:String = "") {
        guard let input,let original else { return }
        let current = index
        run({
            if !term.isEmpty && input.mode == 1 {
                let found = try Engine.search(input.data(0),term:term)
                if !found.isEmpty { return found }
            }
            return [current:try Engine.scan(original,keyword:term)]
        }) { hits in
            var next = self.boxes
            for (page,items) in hits {
                for item in items where !(next[page] ?? []).contains(item) { next[page,default:[]].append(item) }
            }
            if next == self.boxes { self.error = "nohits" } else { self.commit(next) }
        }
    }
    func export(pro:Bool,dpi:Int,proof:[String]?) {
        guard let input else { return }
        let masks = boxes, selected = style, strength = power, format = png
        verified = false
        run({
            let urls = try input.export(masks,style:selected,power:strength,dpi:dpi,full:pro,png:format)
            if let proof {
                for export in urls { try? FileManager.default.removeItem(at:export) }
                let url = try temporaryFolder().appendingPathComponent("BlurVault-Proof.png")
                let card = try Engine.renderer(CGSize(width:1080,height:1350)).image { ctx in
                    UIColor(white:0.97,alpha:1).setFill()
                    ctx.fill(CGRect(x:0,y:0,width:1080,height:1350))
                    UIImage(named:"blurvault_brand")?.draw(in:CGRect(x:80,y:94,width:172,height:172))
                    for (i,line) in (["BlurVault"]+proof).enumerated() {
                        let attr:[NSAttributedString.Key:Any] = [
                            .font:UIFont.boldSystemFont(ofSize:i == 0 ? 98:49),
                            .foregroundColor:i == 2 ? UIColor.systemTeal : UIColor(red:0.06,green:0.09,blue:0.16,alpha:1)]
                        (line as NSString).draw(in:CGRect(x:80,y:CGFloat(325+i*188),width:920,height:185),withAttributes:attr)
                    }
                }
                guard let bytes = card.pngData() else { throw Engine.Failure.invalid }
                try bytes.write(to:url)
                return [url]
            }
            return urls
        }) { urls in
            self.verified = true
            self.share = SharedFiles(urls:urls)
        }
    }
}
