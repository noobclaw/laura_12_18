import SwiftUI
import PhotosUI
import Vision
import StoreKit
import SafariServices
import UniformTypeIdentifiers

struct Safari: UIViewControllerRepresentable {
    func makeUIViewController(context:Context) -> SFSafariViewController { SFSafariViewController(url:URL(string:privacyURL)!) }
    func updateUIViewController(_ controller:SFSafariViewController,context:Context) {}
}
struct ShareFile: UIViewControllerRepresentable, Identifiable {
    let id = UUID()
    let url: URL
    func makeUIViewController(context:Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:[url],applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}
struct Paywall: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) var dismiss
    @State private var policy = false
    var body:some View {
        NavigationStack {
            ScrollView {
                VStack(spacing:22) {
                    Image("vaulthome_brand").resizable().frame(width:96,height:96).cornerRadius(22)
                    Text("VaultHome Pro").font(display(30))
                    Text(s.t("benefits"))
                    Text(s.t("freeplan")).font(.subheadline).foregroundColor(muted)
                    if s.pro { Text(s.t("forever")).bold() }
                    else {
                        Button(s.t("unlock") + (s.product.map { " · " + $0.displayPrice } ?? "")) { Task { await s.buy() } }
                            .buttonStyle(.borderedProminent).disabled(s.busy)
                    }
                    Button(s.t("purchases")) { Task { await s.restore() } }.disabled(s.busy)
                    Button(s.t("privacy")) { policy = true }
                }.padding(24)
            }.background(linen).toolbar { Button(s.t("done")) { dismiss() } }
        }.sheet(isPresented:$policy) { Safari() }.task { await s.loadProduct() }.notices(s)
    }
}
extension View {
    func notices(_ s:Store) -> some View {
        alert("VaultHome",isPresented:Binding(get:{ s.notice != nil },set:{ if !$0 { s.notice = nil } })) {
            Button(s.t("done")) { s.notice = nil }
        } message: { Text(s.t(s.notice ?? "")) }
    }
}
struct Editor: View {
    @EnvironmentObject var s:Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    let panel: Panel
    @State private var draft = Item(box:"",name:"")
    @State private var name = ""
    @State private var price = ""
    @State private var qty = "1"
    @State private var receipt = ""
    @State private var newRoom = ""
    @State private var newBox = ""
    @State private var photo:PhotosPickerItem?
    @State private var policy = false
    @State private var hidden = false
    @State private var picking = false
    @State private var scanning = false
    @State private var mode = ""
    @State private var confirm = ""
    @State private var share: ShareFile?
    @State private var csv: CSV?
    @State private var restored:Home?
    @State private var loaded = false
    var key:String { panel.key }
    var h:Home { s.home }
    var isItem:Bool { ["add","scan","edit"].contains(key) }
    var body: some View {
        Group {
            if key == "unlock" || (["exportpdf","labels"].contains(key) && !s.pro) { Paywall() }
            else { form }
        }
    }
    var form: some View {
        NavigationStack {
            Form {
                switch key {
                case "settings": settings
                case "share": card
                case "csv": wizard
                case "labels","exportpdf":
                    Text(key == "labels" ? "\(h.boxes.count) " + s.t("bins") : h.money(h.total))
                    Button(s.t(key)) { pdf() }
                case "delete":
                    Text(s.t("confirm"))
                    Text(panel.box?.name ?? panel.room?.name ?? "")
                    Button(s.t("delete"),role:.destructive) { remove() }
                default:
                    if isItem { itemForm }
                    else { TextField(s.t("name"),text:$name) }
                }
            }
            .scrollContentBackground(.hidden).background(linen)
            .navigationTitle(s.t(key)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button(s.t("done")) { dismiss() } }
                if isItem || ["addroom","addbox","rename"].contains(key) {
                    ToolbarItem(placement:.confirmationAction) { Button(s.t("save")) { save() }.disabled(scanning) }
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if key == "rename" { name = panel.box?.name ?? panel.room?.name ?? "" }
            draft = panel.item ?? Item(box:panel.box?.id ?? h.boxes.first?.id ?? "",name:"")
            newRoom = h.rooms.first?.id ?? ""
            qty = String(draft.qty); price = panel.item?.price ?? ""
            if key == "csv" { pick("csv") }
        }
        .onChange(of:photo) { value in
            Task {
                if let data = try? await value?.loadTransferable(type:Data.self) { attach(data) }
                else if value != nil { s.notice = "fileerror" }
            }
        }
        .fileImporter(isPresented:$picking,allowedContentTypes:mode == "image" ? [.image] : [.data]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf:url)
                switch mode {
                case "image": attach(data)
                case "restore": restored = try PortableZIP.restore(data); confirm = "replace"
                default:
                    guard let text = String(data:data,encoding:.utf8) else { throw VaultError.invalid }
                    if mode == "csv" { csv = try CSV(text) }
                    else { receipt = text; extract() }
                }
            } catch { s.notice = "fileerror" }
        }
        .sheet(item:$share) { $0 }
        .sheet(isPresented:$policy) { Safari() }
        .sheet(isPresented:$s.paywall) { Paywall().environmentObject(s) }
        .confirmationDialog(s.t(confirm),isPresented:Binding(get:{ !confirm.isEmpty },set:{ if !$0 { confirm = "" } }),titleVisibility:.visible) {
            switch confirm {
            case "review": Button(s.t("rate")) { requestReview() }
            case "confirm": Button(s.t("delete"),role:.destructive) { remove() }
            default: Button(s.t("restore"),role:.destructive) {
                if let restored, s.write(restored,restoring:true) { dismiss() }
            }
            }
        }.notices(s)
    }
    var settings: some View {
        Group {
            Section {
                Picker(s.t("language"),selection:$s.lang) {
                    ForEach(languages.indices,id:\.self) { i in Text(languageNames[i]).tag(languages[i]) }
                }
                Button(s.t("privacy")) { policy = true }
                Button(s.t("rate")) { confirm = "review" }
                Picker(s.t("currency"),selection:Binding(get:{h.currency},set:{ code in s.change { $0.currency = code } })) {
                    ForEach(currencies,id:\.self) { Text($0).tag($0) }
                }
            }
            Section {
                Button(s.t("backup")) { send("VaultHome.vhbackup") { try Backup.export(h) } }
                Button(s.t("backup") + " · ZIP") { send("VaultHome.zip") { try PortableZIP.export(h) } }
                Button(s.t("restore")) { pick("restore") }
                Button(s.t("exportcsv")) { send("VaultHome.csv") { CSV.export(h) } }
                Text(s.t("local")).font(.footnote)
            }
            Section {
                Button(s.t("clear")) { s.change { $0.clearDemo() } }
                Button(s.t("reset")) {
                    var next = h
                    next.clearDemo()
                    let demo = Store.demo()
                    let rooms = Set(next.rooms.map(\.id))
                    let boxes = Set(next.boxes.map(\.id))
                    next.rooms += demo.rooms.filter { !rooms.contains($0.id) }
                    next.boxes += demo.boxes.filter { !boxes.contains($0.id) }
                    next.items += demo.items
                    if s.write(next) { dismiss() }
                }
                Button(s.t(s.pro ? "forever":"unlock")) { s.paywall = true }
            }
        }
    }
    var card: some View {
        Group {
            Toggle(s.t("hide"),isOn:$hidden)
            Image(uiImage:Reports.card(h,hidden:hidden,s.t)).resizable().scaledToFit()
            Button(s.t("share")) { send("VaultHome.png") { Reports.card(h,hidden:hidden,s.t).pngData() } }
        }
    }
    func pick(_ type:String) { mode = type; picking = true }
    func send(_ filename:String,_ make:() throws -> Data?) {
        do {
            guard let data = try make(), !data.isEmpty else { throw VaultError.invalid }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            let url = dir.appendingPathComponent(filename)
            try data.write(to:url,options:[.atomic,.completeFileProtection])
            share = ShareFile(url:url)
        } catch { s.notice = "fileerror" }
    }
    func pdf() {
        guard s.pro else { s.paywall = true; return }
        send(key == "labels" ? "Labels.pdf":"VaultHome.pdf") { Reports.pdf(h,labels:key == "labels",s.t) }
    }
    @ViewBuilder var wizard: some View {
        Button(s.t("csv")) { pick("csv") }
        if let input = csv {
            Section(s.t("mapping") + " · \(input.rows.count)") {
                ForEach(CSV.fields.indices,id:\.self) { i in
                    Picker(s.t(CSV.fields[i]),selection:Binding(get:{ csv?.mapping[i] ?? -1 },set:{ csv?.mapping[i] = $0 })) {
                        Text("—").tag(-1)
                        ForEach(input.headers.indices,id:\.self) { j in Text(input.headers[j]).tag(j) }
                    }
                    if let row = input.rows.first, row.indices.contains(input.mapping[i]) {
                        Text(row[input.mapping[i]]).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button(s.t("save")) {
                    do {
                        let next = try input.applying(to:h,room:s.t("room"),box:s.t("box"))
                        if s.write(next) { dismiss() }
                    } catch { s.notice = "invalid" }
                }
            }
        }
    }
    func field(_ key:String,_ binding:Binding<String>) -> some View {
        VStack(alignment:.leading) {
            Text(s.t(key)).font(.caption).foregroundColor(muted)
            TextField(s.t(key),text:binding)
        }
    }
    @ViewBuilder var itemForm: some View {
        Section {
            field("name",$draft.name)
            if h.boxes.isEmpty {
                if h.rooms.isEmpty { field("room",$newRoom) }
                else {
                    Picker(s.t("room"),selection:$newRoom) { ForEach(h.rooms) { Text($0.name).tag($0.id) } }
                }
                field("box",$newBox)
            } else {
                Picker(s.t("box"),selection:$draft.box) {
                    ForEach(h.boxes) { b in
                        Text((h.rooms.first { $0.id == b.room }?.name ?? "") + " / " + b.name).tag(b.id)
                    }
                }
            }
            field("price",$price).keyboardType(.decimalPad)
            field("qty",$qty).keyboardType(.numberPad)
        }
        Section(s.t("scan")) {
            PhotosPicker(selection:$photo,matching:.images) { Label(s.t("photo"),systemImage:"photo") }
            Button(s.t("scan")) { pick("image") }
            if scanning { ProgressView() }
            if !draft.photo.isEmpty, let data = Data(base64Encoded:draft.photo), let image = UIImage(data:data) {
                Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:200)
                Button(s.t("delete")) { draft.photo = ""; photo = nil }
            }
            Button(s.t("sample")) { receipt = ReceiptOCRParser.sample; extract() }
            TextField(s.t("paste"),text:$receipt,axis:.vertical).lineLimit(2...8)
            Button(s.t("extract")) { extract() }
            Button(s.t("readtext")) { pick("text") }
        }
        Section {
            field("merchant",$draft.merchant)
            field("serial",$draft.serial)
            field("purchase",$draft.purchase)
            field("warranty",$draft.warranty)
            TextField(s.t("notes"),text:$draft.notes,axis:.vertical)
            if panel.item != nil { Button(s.t("delete"),role:.destructive) { confirm = "confirm" } }
        }
    }
    func extract() {
        let result = ReceiptOCRParser.parse(receipt)
        if !result.merchant.isEmpty { draft.merchant = result.merchant }
        if !result.amount.isEmpty { price = result.amount }
        if !result.date.isEmpty { draft.purchase = result.date }
        if !result.serial.isEmpty { draft.serial = result.serial }
    }
    func attach(_ data:Data) {
        guard let image = UIImage(data:data), let thumb = image.preparingThumbnail(of:CGSize(width:960,height:960)),
              let jpg = thumb.jpegData(compressionQuality:0.78) else { s.notice = "fileerror"; return }
        draft.photo = jpg.base64EncodedString()
        scanning = true
        Task {
            defer { scanning = false }
            do {
                receipt = try await Task.detached(priority:.userInitiated) {
                    let request = VNRecognizeTextRequest()
                    request.recognitionLevel = .accurate
                    request.usesLanguageCorrection = false
                    try VNImageRequestHandler(data:data,options:[:]).perform([request])
                    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
                }.value
                extract()
            } catch { s.notice = "fileerror" }
        }
    }
    func save() {
        var next = h
        do {
            let label = name.trimmingCharacters(in:.whitespacesAndNewlines)
            if isItem {
                draft.name = draft.name.trimmingCharacters(in:.whitespacesAndNewlines)
                draft.cents = try parsePrice(price)
                draft.qty = Int(qty) ?? 0
                if h.boxes.isEmpty {
                    if h.rooms.isEmpty { next.rooms.append(Room(name:newRoom.isEmpty ? s.t("room"):newRoom)) }
                    let b = Bin(room:h.rooms.isEmpty ? next.rooms[0].id:newRoom,name:newBox.isEmpty ? s.t("box"):newBox)
                    next.boxes.append(b); draft.box = b.id
                }
                if let i = next.items.firstIndex(where:{ $0.id == draft.id }) {
                    var edited = draft
                    if edited.id.hasPrefix("demo-") && edited != next.items[i] { edited.id = UUID().uuidString }
                    next.items[i] = edited
                }
                else { next.items.append(draft) }
            } else if key == "addroom" { next.rooms.append(Room(name:label)) }
            else if key == "addbox", let room = panel.room { next.boxes.append(Bin(room:room.id,name:label)) }
            else if let b = panel.box, let i = next.boxes.firstIndex(of:b) { next.boxes[i].name = label }
            else if let r = panel.room, let i = next.rooms.firstIndex(of:r) { next.rooms[i].name = label }
            if s.write(next) { dismiss() }
        } catch { s.notice = "invalid" }
    }
    func remove() {
        var next = h
        if let item = panel.item { next.items.removeAll { $0.id == item.id } }
        else if let b = panel.box { next.boxes.removeAll { $0.id == b.id } }
        else if let r = panel.room {
            next.rooms.removeAll { $0.id == r.id }
            next.boxes.removeAll { $0.room == r.id }
        }
        let valid = Set(next.boxes.map(\.id))
        next.items.removeAll { !valid.contains($0.box) }
        if s.write(next) { dismiss() }
    }
}
