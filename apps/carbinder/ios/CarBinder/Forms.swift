import SwiftUI
import PhotosUI
import Vision
import StoreKit

struct Field: View {
    let label: String
    @Binding var value: String
    init(_ label: String,_ value: Binding<String>) { self.label = label; _value = value }
    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            Text(label).font(.caption).foregroundColor(Color(steel))
            TextField(label,text:$value).textFieldStyle(.roundedBorder)
        }
    }
}
struct Choice: View {
    let label: String
    let items: [String]
    @Binding var index: Int
    init(_ label: String,_ items: [String],_ index: Binding<Int>) { self.label = label; self.items = items; _index = index }
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            Picker(label,selection:$index) { ForEach(items.indices,id:\.self) { i in Text(items[i]).tag(i) } }.labelsHidden()
        }
    }
}
struct VehicleForm: View {
    @EnvironmentObject var m: GarageStore
    let old: Vehicle?
    @State var name = ""
    @State var vin = ""
    @State var meter = ""
    @State var kind = 0
    @State var d = 0
    @State var u = 2
    @State var e = 1
    @State var c = 0
    init(old: Vehicle?) {
        self.old = old
        guard let old else { return }
        _name = State(initialValue:old.name)
        _vin = State(initialValue:old.vin)
        _meter = State(initialValue:String(old.meter))
        _kind = State(initialValue:old.kind)
        _d = State(initialValue:old.d)
        _u = State(initialValue:old.u)
        _e = State(initialValue:old.e)
        _c = State(initialValue:old.c)
    }
    func distance(_ next: Int) {
        if let old,(next == 2) != (old.d == 2),!old.entries.isEmpty { m.error = "error_data"; return }
        if next != 2,d != 2,next != d,let x = Double(meter) { meter = String(next == 1 ? x*1.609344 : x/1.609344) }
        d = next
    }
    func save() {
        let n = name.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let meter = Double(meter),!m.book.cars.contains(where:{ $0.name == n && $0.name != old?.name }) else { m.error = "error_data"; return }
        var v = old ?? Vehicle(n,meter,d:d)
        if (v.d == 2) != (d == 2) { v = Vehicle(n,meter,d:d) }
        let df = v.d == d ? 1.0 : (d == 1 ? 1.609344 : 1/1.609344)
        let volumesInL = [3.785411784,4.54609,1.0]
        let vf = volumesInL[v.u]/volumesInL[u]
        v.start = min(meter,v.start*df)
        for i in v.entries.indices { v.entries[i].meter *= df; v.entries[i].fuel *= vf }
        for i in v.rules.indices { v.rules[i].due *= df; v.rules[i].span *= df }
        v.name = n; v.meter = meter; v.vin = vin; v.kind = kind
        v.d = d; v.u = u; v.e = e; v.c = c
        var b = m.book
        if let old,let i = b.cars.firstIndex(of:old) { b.cars[i] = v }
        else if allowed(m.pro,b.cars.count+1) { b.put(v) }
        else { m.gate(); return }
        m.commit(b,select:n)
    }
    var body: some View {
        let t = m.t
        Panel {
            Field(t("name"),$name)
            Choice(t("vehicle"),(0...5).map { t("v\($0)") },$kind)
            Field("VIN",$vin)
            Choice(t("distance"),["mi","km",t("hours")],Binding(get:{ d },set:distance))
            Field(t("meter")+" • "+distances[d],$meter)
            Choice(t("volume"),volumes,$u)
            Choice(t("economy"),economies,$e)
            Choice(t("currency"),currencies,$c)
            Action(label:t("save"),action:save)
        }
    }
}
struct IntervalForm: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle, r: Rule
    @State var span: String
    @State var months: String
    @State var due: String
    @State var date: String
    init(v: Vehicle,r: Rule) {
        self.v = v; self.r = r
        _span = State(initialValue:String(r.span))
        _months = State(initialValue:String(r.months))
        _due = State(initialValue:String(r.due))
        _date = State(initialValue:r.date)
    }
    var body: some View {
        let t = m.t
        Panel {
            Heading(text:t("s\(r.kind)"))
            Field(t("interval")+" • "+distances[v.d],$span)
            Field(t("months"),$months)
            Field(t("next_due")+" • "+distances[v.d],$due)
            Field(t("date")+" YYYY-MM-DD",$date)
            Action(label:t("save")) {
                guard let x = Double(span),let n = Int(months),let target = Double(due) else { m.error = "error_data"; return }
                var next = v
                next.rules = v.rules.map { $0.id == r.id ? Rule(kind:r.kind,due:target,date:date,span:x,months:n) : $0 }
                m.update(next)
            }
        }
    }
}
struct Photo: View {
    let value: String
    var body: some View {
        if let data = Data(base64Encoded:value),let img = UIImage(data:data) { Image(uiImage:img).resizable().scaledToFit() }
    }
}
struct EntryForm: View {
    @EnvironmentObject var m: GarageStore
    let v: Vehicle, rule: Rule?
    @State var mode: Int
    @State var meter: String
    @State var title = ""
    @State var shop = ""
    @State var cost = ""
    @State var volume = ""
    @State var photo = ""
    @State var raw = ""
    @State var date = ISO.today
    @State var picker: PhotosPickerItem?
    @State var busy = false
    init(v: Vehicle,rule: Rule?,fill: Bool) {
        self.v = v; self.rule = rule
        _mode = State(initialValue:fill ? 1 : 0)
        _meter = State(initialValue:String(v.meter))
    }
    func parse(_ s: String) {
        raw = s
        let a = Receipt(s)
        if !a.shop.isEmpty { shop = a.shop }
        if !a.date.isEmpty { date = a.date }
        if !a.cost.isEmpty { cost = a.cost }
        if !a.meter.isEmpty { meter = a.meter }
    }
    func recognize(_ item: PhotosPickerItem) async {
        busy = true
        defer { busy = false }
        do {
            guard let data = try await item.loadTransferable(type:Data.self),let image = UIImage(data:data) else { throw Invalid.data }
            let scale = min(1,2200/max(image.size.width,image.size.height))
            let size = CGSize(width:image.size.width*scale,height:image.size.height*scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let reduced = UIGraphicsImageRenderer(size:size,format:format).image { _ in image.draw(in:CGRect(origin:.zero,size:size)) }
            guard let bytes = reduced.jpegData(compressionQuality:0.87) else { throw Invalid.data }
            try await readPhoto(bytes)
        } catch { m.error = "error_data" }
    }
    func readPhoto(_ bytes: Data) async throws {
        photo = bytes.base64EncodedString()
        let text = try await Task.detached(priority:.userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.automaticallyDetectsLanguage = true
            try VNImageRequestHandler(data:bytes,options:[:]).perform([request])
            return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
        }.value
        parse(text)
    }
    func save() {
        guard let meter = Double(meter),let cost = Double(cost.isEmpty ? "0" : cost),
              let amount = Double(mode == 1 ? volume : "0"),mode == 0 || amount > 0 else { m.error = "error_data"; return }
        let name = mode == 1 ? m.t("fuel") : (title.isEmpty ? m.t("service") : title)
        let item = Entry(date:date,title:name,shop:shop,meter:meter,cost:cost,fuel:amount,photo:photo)
        guard item.valid else { m.error = "error_data"; return }
        var next = v
        next.log(item,completion:rule?.kind)
        m.update(next,aha:true)
    }
    var body: some View {
        let t = m.t
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                    if rule == nil { Choice(t("log_entry"),[t("service"),t("fill")],$mode) }
                    if mode == 0 { Field(t("service"),$title) }
                    Field(t("shop"),$shop)
                    Field(t("date")+" YYYY-MM-DD",$date)
                    Field(t("meter")+" • "+distances[v.d],$meter)
                    Field(t("cost")+" • "+currencies[v.c],$cost)
                    if mode == 1 { Field(t("volume")+" • "+volumes[v.u],$volume) }
                    if busy { ProgressView() } else { Action(label:t("save"),action:save) }
                    attachment
                }.padding()
            }
            .navigationTitle(t(rule == nil ? "log_entry" : "complete")).navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(t("cancel")) { m.entry = false } }
        }
        .onAppear { if let rule { title = t("s\(rule.kind)") } }
        .alert(t(m.error),isPresented:Binding(get:{ !m.error.isEmpty },set:{ if !$0 { m.error = "" } })) { Button("OK") {} }
    }
    var attachment: some View {
        Group {
            PhotosPicker(selection:$picker,matching:.images) { Label(m.t("receipt"),systemImage:"photo") }
                .onChange(of:picker) { value in if let value { Task { await recognize(value) } } }
            Button(m.t("sample")) {
                parse(sample)
                busy = true
                Task {
                    try? await readPhoto(receiptImage(sample))
                    busy = false
                }
            }.disabled(busy)
            Photo(value:photo)
            TextEditor(text:$raw).frame(height:92).accessibilityLabel(m.t("text_receipt"))
            Button(m.t("parse_receipt")) { parse(raw) }
        }
    }
}
struct SettingsPage: View {
    @EnvironmentObject var m: GarageStore
    @Environment(\.requestReview) var requestReview
    var body: some View {
        Panel {
            Choice(m.t("language"),languages,Binding(get:{ m.lang },set:{ m.lang = $0; UserDefaults.standard.set($0,forKey:"lang") }))
            Button(m.t("privacy")) { m.safari = true }
            Divider()
            Button(m.t("rate")) { requestReview() }
            Button("♛ "+m.t("pro")) { m.gate() }
        }
        DataButtons()
    }
}
struct Paywall: View {
    @EnvironmentObject var m: GarageStore
    var body: some View {
        Panel {
            Heading(text:"♛  CarBinder Pro")
            Text(m.t("unlock"))
            if m.pro { Tag(text:"Pro ✓") }
            else { Action(label:m.product?.displayPrice ?? m.t("pro")) { Task { await m.buy() } } }
            Button(m.t("restore_pro")) { Task { await m.buy(true) } }
            Button(m.t("privacy")) { m.safari = true }
        }
    }
}
struct DataButtons: View {
    @EnvironmentObject var m: GarageStore
    var body: some View {
        let t = m.t
        Panel {
            Button(t("import_csv")) { m.pick(true) }
            Button(t("export_csv")) { m.share(Data(CSV.export(m.book).utf8),"csv") }
            Button(t("scan")) { m.batch = nil; m.page = "scan" }
            Button(t("backup")) { m.share(try? Archive.encode(m.book),"cbbackup") }
            Button(t("restore")) { m.pick(false) }
            Button(t("rollback")) { m.undo() }
        }
    }
}
struct Scanner: View {
    @EnvironmentObject var m: GarageStore
    @State var date = ISO.today
    var body: some View {
        let t = m.t
        if let batch = m.batch {
            let count = batch.rows.filter(\.broken).count
            Heading(text:"\(batch.source) • \(batch.rows.count)")
            if count > 0 {
                Tag(text:"\(t("scan")) • \(count)",tone:2)
                Field(t("date")+" YYYY-MM-DD",$date)
                Action(label:t("repair")) {
                    if ISO.parse(date) != nil { m.batch?.repair(date) } else { m.error = "error_data" }
                }
            } else {
                Action(label:t("import_csv")) {
                    guard batch.permitted(m.book,m.pro) else { m.gate(); return }
                    do { m.commit(try batch.merge(m.book),snapshot:true,select:batch.rows.first?.name) }
                    catch { m.error = "error_data" }
                }
            }
            ForEach(batch.rows.indices,id:\.self) { i in
                let r = batch.rows[i]
                Panel {
                    Text(r.name+" • "+r.item.title)
                    Tag(text:r.raw+" → "+r.item.date,tone:r.broken ? 2 : 0)
                    Text("\(r.item.meter.reading) \(distances[r.d]) • \(r.item.cost.fmt(2)) \(currencies[r.c])")
                }
            }
        } else {
            Tag(text:"\(t("guard_iso")) ✓  \(m.book.cars.flatMap(\.entries).filter(\.valid).count)")
            Action(label:t("import_csv")) { m.pick(true) }
        }
    }
}
