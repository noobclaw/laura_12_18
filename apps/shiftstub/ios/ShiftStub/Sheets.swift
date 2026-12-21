import SwiftUI
import StoreKit
import SafariServices
import UniformTypeIdentifiers

func purchaseCaption(_ title:String,_ displayPrice:String?,_ fallback:String) -> String {
    title+" · "+(displayPrice ?? fallback)
}

private struct SharedFile:Identifiable {
    let id:URL
}

private struct Browser:UIViewControllerRepresentable {
    func makeUIViewController(context:Context) -> SFSafariViewController {
        SFSafariViewController(url:URL(string:privacyURL)!)
    }
    func updateUIViewController(_ controller:SFSafariViewController,context:Context) {}
}
private struct SystemShare:UIViewControllerRepresentable {
    let file:URL
    func makeUIViewController(context:Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems:[file],applicationActivities:nil)
        controller.completionWithItemsHandler = { _,_,_,_ in try? FileManager.default.removeItem(at:file) }
        return controller
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}
struct Sheets:View {
    @ObservedObject var s:Store
    @ObservedObject var ui:UIState
    let rows:[Entry], period:Range<Date>
    @Environment(\.requestReview) private var requestReview
    @State private var browser = false
    @State private var sharing:SharedFile?
    @State private var choosing = false
    @State private var restore:Ledger?
    @State private var imported:Importer?
    @State private var mapping = [Int]()
    @State private var dayFirst = false
    var b:Ledger { s.book }
    var d:Display { Display(book:b,lang:s.lang,t:s.t) }
    func setting<V>(_ path:WritableKeyPath<Ledger,V>) -> Binding<V> {
        Binding(get:{ b[keyPath:path] },set:{ value in
            var next = b
            next[keyPath:path] = value
            s.save(next)
        })
    }
    func send(_ ext:String,_ make:() throws -> Data) {
        do {
            let file = URL.temporaryDirectory.appending(path:"ShiftStub-"+UUID().uuidString+"."+ext)
            try make().write(to:file,options:[.atomic,.completeFileProtection])
            sharing = SharedFile(id:file)
        } catch { s.notice = "fileerror" }
    }
    func read(_ result:Result<URL,Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf:url)
            if ui.modal == "share" && s.pro {
                let parsed = try Importer(String(decoding:data,as:UTF8.self))
                imported = parsed
                mapping = parsed.suggested
                ui.modal = "importcsv"
            } else {
                restore = try Ledger.restore(data)
                ui.modal = "restorefile"
            }
        } catch { s.notice = "invalid" }
    }
    var body:some View {
        NavigationStack {
            Form {
                switch ui.modal {
                case "settings": settings
                case "pro": pro
                case "share": share
                case "punchin":
                    ForEach(b.jobs) { j in
                        Button(j.name) {
                            var next = b
                            next.punchIn(j.id)
                            ui.save(s,next,Date())
                        }
                    }
                case "job": JobEditor(s:s,ui:ui,job:ui.editJob)
                case "shift": ShiftEditor(s:s,ui:ui)
                case "taxes": Taxes(s:s,ui:ui,tax:b.tax,deduction:b.deduction)
                case "importcsv": wizard
                case "restorefile":
                    if let next = restore {
                        Text(s.t("replace"))
                        Text(s.t("jobs")+" \(next.jobs.count) · "+s.t("shifts")+" \(next.shifts.count)")
                        if b.punchJob.isEmpty {
                            Button(s.t("restorefile"),role:.destructive) {
                                if s.save(next,restore:true) { ui.focus = Date(); ui.modal = "" }
                            }
                        } else { Text(s.t("punchout")) }
                    }
                case "rateapp":
                    Text(s.t("review"))
                    Button(s.t("rateapp")) { ui.modal = ""; requestReview() }
                default: EmptyView()
                }
            }.id(ui.modal).navigationTitle(s.t(ui.modal)).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement:.confirmationAction) { Button(s.t("done")) { ui.modal = "" } } }
        }
        .sheet(isPresented:$browser) { Browser().ignoresSafeArea() }
        .sheet(item:$sharing) { SystemShare(file:$0.id) }
        .fileImporter(isPresented:$choosing,allowedContentTypes:[.data],onCompletion:read)
        .alert(s.t(s.notice ?? ""),isPresented:Binding(get:{ s.notice != nil },set:{ if !$0 { s.notice = nil } })) {
            Button(s.t("done")) { s.notice = nil }
        }.environment(\.locale,d.locale).environment(\.timeZone,b.cal.timeZone)
    }
    @ViewBuilder var settings:some View {
        Section {
            Picker(s.t("language"),selection:$s.lang) {
                ForEach(languages.indices,id:\.self) { i in Text(languageNames[i]).tag(languages[i]) }
            }
            Button(s.t("privacy")) { browser = true }
        }
        Section {
            Picker(s.t("currency"),selection:setting(\.currency)) {
                ForEach(currencies,id:\.self) { Text($0).tag($0) }
            }
            Picker(s.t("weekstart"),selection:setting(\.first)) {
                ForEach(1...7,id:\.self) { i in
                    Text(d.date(b.cal.plus(b.cal.week(Date(),1),i-1),"EEEE")).tag(i)
                }
            }
            Picker(s.t("period"),selection:setting(\.cycle)) {
                ForEach(cycles.indices,id:\.self) { i in Text(s.t(cycles[i])).tag(i) }
            }
            Text(b.zoneName).font(.caption).foregroundColor(muted)
        }
        Section {
            Button(s.t("backup")) { send("ssbackup") { try b.backup() } }
            Button(s.t("restorefile")) { choosing = true }
            Button(s.t("rateapp")) { ui.modal = "rateapp" }
            Button(s.t("pro")) { ui.modal = "pro" }
        }
        Section {
            if b.shifts.contains(where:{ $0.demo }) {
                Button(s.t("clear")) { var next = b; next.clearDemo(); s.save(next) }
            }
            if b.jobs.allSatisfy({ $0.demo }) && b.shifts.allSatisfy({ $0.demo }) && b.punchJob.isEmpty {
                Button(s.t("reset")) { ui.save(s,Ledger.sample(),Date()) }
            }
        }
    }
    @ViewBuilder var pro:some View {
        Image("shiftstub_brand").resizable().frame(width:72,height:72).clipShape(RoundedRectangle(cornerRadius:16))
        Text(s.t("benefits"))
        if s.pro { Text(s.t("forever")).foregroundColor(green) }
        else {
            Button(purchaseCaption(s.t("unlock"),s.product?.displayPrice,s.t("price"))) {
                Task { await s.buy() }
            }.disabled(s.busy)
        }
        Button(s.t("restorebuy")) { Task { await s.restore() } }.disabled(s.busy)
        Button(s.t("privacy")) { browser = true }
    }
    @ViewBuilder var share:some View {
        let title = d.range(period)+(ui.forecast ? " · "+s.t("forecast") : "")
        Section(title) {
            Toggle(s.t("hide"),isOn:$ui.hide)
            Button(s.t("card")) { send("png") { d.card(rows.total,title,ui.hide) } }
        }
        Section(s.t("pro")) {
            Button(s.t("pdf")) {
                if s.pro { send("pdf") { d.pdf(rows,title) } } else { ui.modal = "pro" }
            }
            Button(s.t("csv")) {
                if s.pro { send("csv") { Data(b.csv().utf8) } } else { ui.modal = "pro" }
            }
            Button(s.t("importcsv")) { if s.pro { choosing = true } else { ui.modal = "pro" } }
        }
    }
    @ViewBuilder var wizard:some View {
        if let imp = imported {
            ForEach(fields.indices,id:\.self) { i in
                Picker(s.t(fields[i]),selection:$mapping[i]) {
                    Text("—").tag(-1)
                    ForEach(imp.headers.indices,id:\.self) { j in Text(imp.headers[j]).tag(j) }
                }
            }
            Toggle("DD/MM/YYYY",isOn:$dayFirst)
            if let next = try? imp.merge(b,mapping,dayFirst) {
                Text(s.t("jobs")+" +\(next.jobs.count-b.jobs.count) · "+s.t("shifts")+" +\(next.shifts.count-b.shifts.count)")
                Button(s.t("save")) {
                    if s.pro { ui.save(s,next,next.shifts.last?.start.date) } else { ui.modal = "pro" }
                }
            } else { Text(s.t("invalid")).foregroundColor(orange) }
        }
    }
}
private struct Amount:View {
    let title:String
    @Binding var value:Double
    init(_ title:String,_ value:Binding<Double>) { self.title = title; _value = value }
    var body:some View {
        LabeledContent(title) {
            TextField(title,value:$value,format:.number.precision(.fractionLength(0...4)))
                .multilineTextAlignment(.trailing).keyboardType(.decimalPad)
        }
    }
}
private struct Taxes:View {
    @ObservedObject var s:Store
    @ObservedObject var ui:UIState
    @State var tax:Double
    @State var deduction:Double
    var body:some View {
        Amount(s.t("tax"),$tax)
        Amount(s.t("deduction"),$deduction)
        Button(s.t("save")) {
            var next = s.book
            next.tax = tax
            next.deduction = deduction
            if s.pro { ui.save(s,next) } else { ui.modal = "pro" }
        }
    }
}
private struct JobEditor:View {
    @ObservedObject var s:Store
    @ObservedObject var ui:UIState
    @State var job:Job
    @State private var mode = 0
    func time(_ key:WritableKeyPath<Job,Int>) -> Binding<Date> {
        let c = s.book.cal
        return Binding(get:{ c.at(Date(timeIntervalSince1970:1704110400),job[keyPath:key]).date },
                       set:{ job[keyPath:key] = c.minute($0) })
    }
    var body:some View {
        Section {
            TextField(s.t("name"),text:$job.name)
            Amount(s.t("rate"),$job.rate)
            LabeledContent(s.t("pause")) {
                TextField(s.t("pause"),value:$job.pause,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
            }
        }
        Section(s.t("ot")) {
            Picker(s.t("ot"),selection:$job.weekly) {
                Text(s.t("daily")).tag(false)
                Text(s.t("weekly")).tag(true)
            }
            Amount(s.t("threshold"),$job.threshold)
            Picker(s.t("otrate"),selection:$mode) {
                Text("1.5×").tag(0)
                Text("2×").tag(1)
                Text(s.t("flat")).tag(2)
            }
            if mode == 2 { Amount(s.t("flat"),$job.flat) }
        }.onAppear { mode = job.flat>0 ? 2 : job.multiplier == 2 ? 1 : 0 }
        Section {
            Amount(s.t("night"),$job.night)
            DatePicker(s.t("from"),selection:time(\.nightFrom),displayedComponents:.hourAndMinute)
            DatePicker(s.t("to"),selection:time(\.nightTo),displayedComponents:.hourAndMinute)
            Amount(s.t("weekendrate"),$job.weekend)
            Text(s.t("recalculate")).font(.caption).foregroundColor(muted)
        }
        Button(s.t("save")) {
            var next = s.book
            guard mode != 2 || job.flat>0 else { s.notice = "invalid"; return }
            job.multiplier = mode == 1 ? 2 : 1.5
            if mode != 2 { job.flat = 0 }
            job.demo = false
            if let i = next.jobs.firstIndex(where:{ $0.id == job.id }) { next.jobs[i] = job }
            else if next.canAdd(s.pro) { next.jobs.append(job) } else { ui.modal = "pro"; return }
            ui.save(s,next)
        }
        if s.book.jobs.contains(where:{ $0.id == job.id }) && s.book.punchJob != job.id && !s.book.shifts.contains(where:{ $0.job == job.id }) {
            Button(s.t("delete"),role:.destructive) {
                var next = s.book
                next.jobs.removeAll { $0.id == job.id }
                ui.save(s,next)
            }
        }
    }
}
private struct ShiftEditor:View {
    @ObservedObject var s:Store
    @ObservedObject var ui:UIState
    @State var shift:Shift
    @State var start:Date
    @State var end:Date
    @State private var confirm = false
    init(s:Store,ui:UIState) {
        self.s = s
        self.ui = ui
        let c = s.book.cal, j = s.book.jobs.first ?? Job()
        let x = ui.editShift ?? Shift(job:j.id,start:c.at(ui.focus,1140),end:c.at(c.plus(ui.focus,1),210),pause:j.pause,planned:ui.forecast)
        _shift = State(initialValue:x)
        _start = State(initialValue:x.start.date)
        _end = State(initialValue:x.end.date)
    }
    var c:Calendar { s.book.cal }
    var nextDay:Bool { c.minute(end)<=c.minute(start) }
    var body:some View {
        Picker(s.t("job"),selection:$shift.job) {
            ForEach(s.book.jobs) { j in Text(j.name).tag(j.id) }
        }.onChange(of:shift.job) { id in shift.pause = s.book.jobs.first { $0.id == id }?.pause ?? 0 }
        DatePicker(s.t("start"),selection:$start)
        DatePicker(s.t("end")+(nextDay ? " "+s.t("nextday") : ""),selection:$end,displayedComponents:.hourAndMinute)
        LabeledContent(s.t("pause")) {
            TextField(s.t("pause"),value:$shift.pause,format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing)
        }
        Amount(s.t("tips"),$shift.tips)
        Toggle(s.t("planned"),isOn:$shift.planned)
        Button(s.t("save")) {
            var next = s.book
            if start.epoch != shift.start || end.epoch != shift.end {
                shift.start = start.epoch
                shift.end = c.at(c.plus(start,nextDay ? 1 : 0),c.minute(end))
            }
            shift.demo = false
            next.shifts.removeAll { $0.id == shift.id }
            next.shifts.append(shift)
            ui.save(s,next,start,shift.planned)
        }
        if ui.editShift != nil {
            Button(s.t(confirm ? "confirm" : "delete"),role:.destructive) {
                if confirm {
                    var next = s.book
                    next.shifts.removeAll { $0.id == shift.id }
                    ui.save(s,next)
                } else { confirm = true }
            }
        }
    }
}
