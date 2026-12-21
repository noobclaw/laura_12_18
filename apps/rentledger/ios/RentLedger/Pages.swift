import SwiftUI
import StoreKit
import UniformTypeIdentifiers

struct Pages:View {
    @ObservedObject var s:Store
    @Binding var policy:Bool
    @Environment(\.requestReview) var review
    @State var fileMode = ""
    @State var importing = false
    @State var hide = true
    var book:Book { s.book }
    var year:String { String(s.month.prefix(4)) }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            switch s.page {
            case "settings": settings
            case "about": about
            case "share": sharing
            case "pro": paywall
            case "ledger": ledger
            case "properties": properties
            case "expenses": expenses
            case "tax": tax
            case "import": mapping
            case "preview": preview
            case "rate":
                Text(s.t("review"))
                Action(title:s.t("rate"),primary:true){ s.page = "settings"; review() }
            default: Editor(s:s)
            }
        }
        .fileImporter(isPresented:$importing,allowedContentTypes:[.data,.item]) { result in
            guard case .success(let url) = result else { return }
            s.run {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf:url)
                s.replacement = nil
                s.imports = []
                if fileMode=="backup" {
                    s.replacement = try Book.restore(data)
                    s.page = "preview"
                } else {
                    s.csvSource = String(decoding:data,as:UTF8.self)
                    s.csvHeader = try LegacyCSV.rows(s.csvSource)[0]
                    s.mapping = LegacyCSV.suggest(s.csvHeader)
                    s.page = "import"
                }
            }
        }
    }
    @ViewBuilder var settings:some View {
        Menu {
            ForEach(languages.indices,id:\.self){ i in Button(languageNames[i]){s.lang = languages[i]} }
        } label:{ choice("language",languageNames[languages.firstIndex(of:s.lang) ?? 0]) }
        Action(title:s.t("privacy")){policy = true}
        Menu {
            ForEach(formats,id:\.self){ f in Button(f){s.change{$0.format = f}} }
        } label:{ choice("format",book.format) }
        Menu {
            ForEach(currencies,id:\.self){ c in Button(c){s.change{$0.currency = c}} }
        } label:{ choice("currency",book.currency) }
        Toggle(s.t("lock"),isOn:Binding(get:{s.lock},set:{_ in s.authenticate(toggle:true)})).panel()
        Action(title:s.t("csv")){s.export("RentLedger.csv",Data(book.csv().utf8))}
        Action(title:s.t("backup")){s.run{s.export("RentLedger.rlbackup",try book.backup())}}
        Action(title:s.t("recover")){fileMode = "backup"; importing = true}
        Text("Landlordy · Landlord Studio · Excel\nproperty,unit,tenant,rent,openingBalance,date").font(.caption).foregroundStyle(muted)
        Action(title:s.t("import")){fileMode = "csv"; importing = true}
        if book.units.contains(where:\.demo) {
            Action(title:s.t("clear")){s.change{$0.clearDemo()}}
        }
        Action(title:s.t("reset")){
            var next = book
            next.clearDemo()
            guard next.units.isEmpty else {s.notice = "demoOnly";return}
            let sample = Book.sample()
            next.units = sample.units
            next.expenses = sample.expenses
            s.change{$0 = next}
            s.month = first(today)
        }
        Action(title:s.t("rate")){s.page = "rate"}
        about
    }
    func choice(_ key:String,_ value:String) -> some View {
        HStack { Text(s.t(key)); Spacer(); Text(value).foregroundStyle(mint); Image(systemName:"chevron.down") }.panel()
    }
    @ViewBuilder var about:some View {
        HStack {
            Image("rentledger_brand").resizable().frame(width:66,height:66).clipShape(RoundedRectangle(cornerRadius:15))
            Text(s.t("pitch")).font(.footnote)
        }.panel()
    }
    @ViewBuilder var mapping:some View {
        let fields = ["property","unit","tenant","opening","date","rent"]
        Text("Landlordy · Landlord Studio · Excel").foregroundStyle(muted)
        ForEach(fields.indices,id:\.self) { i in
            let selected = s.mapping[i]
            Menu {
                Button("—"){s.mapping[i] = -1}
                ForEach(s.csvHeader.indices,id:\.self){ j in
                    Button(s.csvHeader[j]){s.mapping[i] = j}
                }
            } label:{
                choice(fields[i],selected<0 ? "—":s.csvHeader[selected])
            }
        }
        Action(title:s.t("preview"),primary:true) {
            s.run {
                s.imports = try LegacyCSV.read(s.csvSource,book,mapping:s.mapping)
                s.page = "preview"
            }
        }
    }
    @ViewBuilder var preview:some View {
        let entries = s.replacement?.units ?? s.imports
        if s.replacement != nil { Text(s.t("replace")).foregroundStyle(gold) }
        else {Action(title:s.t("import")){s.page = "import"}}
        ForEach(entries) { r in
            Text(r.title+" · "+r.tenant+"\n"+book.date(r.start)+"   "+(s.replacement ?? book).money(r.balance)).panel()
        }
        Action(title:s.t("save"),primary:true) {
            s.run {
                if let restored = s.replacement { try s.write(restored,restore:true) }
                else {
                    guard book.canAdd(entries.count,pro:s.pro) else {s.page = "pro";return}
                    var next = book
                    next.units += entries
                    try s.write(next)
                }
                s.replacement = nil
                s.imports = []
                s.csvSource = ""
                s.page = "roll"
                s.tab = s.page
            }
        }
    }
    @ViewBuilder var paywall:some View {
        Image(systemName:"crown.fill").font(.largeTitle).foregroundStyle(gold)
        Text(s.t("free")).panel()
        Text(s.t("benefits")).panel()
        if s.pro { Text(s.t("forever")).foregroundStyle(mint) }
        else { Action(title:s.t("unlock")+" · "+(s.product?.displayPrice ?? s.t("price")),primary:true){Task{await s.buy()}}.disabled(s.busy) }
        Action(title:s.t("restore")){Task{await s.restore()}}
        Action(title:s.t("privacy")){policy = true}
    }
    @ViewBuilder var properties:some View {
        Action(title:"+ "+s.t("add"),primary:true){s.page = book.canAdd(1,pro:s.pro) ? "add":"pro"}
        ForEach(book.units) { r in
            VStack(alignment:.leading,spacing:10) {
                Text(r.title).font(.headline)
                Text(r.tenant+"   ·   "+book.money(r.rent)+" / "+s.t(r.cycle)).foregroundStyle(muted)
                reminder("lease",r.lease)
                reminder("safety",r.safety)
                HStack {
                    Button(s.t("edit")){s.selected = r.id; s.page = "edit"}
                    Spacer()
                    Button(s.t("ledger")){s.selected = r.id; s.page = "ledger"}
                }.foregroundStyle(mint)
            }.panel()
        }
    }
    @ViewBuilder func reminder(_ key:String,_ date:String) -> some View {
        if !date.isEmpty {
            HStack {
                Text(s.t(key)+" · "+book.date(date)).font(.footnote)
                Spacer()
                if date<=shift(today,days:30) {
                    Text(s.t(date<today ? "overdue":"soon")).pill(date<today ? red:gold)
                }
            }
        }
    }
    @ViewBuilder var ledger:some View {
        if let r = s.current {
            Text(r.title+" · "+r.tenant).font(.headline)
            Action(title:"+ "+s.t("payment"),primary:true){s.page = "payment"}
            Action(title:"+ "+s.t("charge")){s.page = "charge"}
            if r.rent>0 {
                Action(title:s.t("postRent")+" · "+book.date(r.next)) {
                    s.change { b in if let i = b.units.firstIndex(where:{$0.id==r.id}) {b.units[i].postRent()} }
                }
            }
            Action(title:s.t("statement")+" · Pro"){statement(r)}
            ForEach(Array(book.statement(r,s.t).dropFirst().enumerated()),id:\.offset) { _,row in
                HStack { ForEach(row.indices,id:\.self){ i in Text(row[i]).frame(maxWidth:.infinity,alignment:.leading) } }.font(.caption).compact()
                Divider()
            }
        }
    }
    func statement(_ r:Rental) {
        guard s.pro else {s.page = "pro"; return}
        s.export("Statement.pdf",pdf(book.statement(r,s.t)))
    }
    @ViewBuilder var expenses:some View {
        Action(title:"+ "+s.t("expense"),primary:true){s.editing = "";s.page = s.current==nil ? "add":"expense"}
        Action(title:s.t("post")){s.change{$0.post(s.month)}}
        ForEach(book.expenses.filter{first($0.date)==s.month}.sorted{$0.date>$1.date}) { e in
            Button {
                s.selected = e.unitId
                s.editing = e.id
                s.page = "expense"
            } label:{
                HStack {
                    VStack(alignment:.leading,spacing:4) {
                        Text(s.t(e.category)+(e.recurring ? " ↻":"")+(e.receipt.isEmpty ? "":" ◩"))
                        Text((book.units.first{$0.id==e.unitId}?.title ?? "")+" · "+book.date(e.date)).font(.caption).foregroundStyle(muted)
                    }
                    Spacer()
                    Text(book.money(e.amountCents)).foregroundStyle(gold)
                }.panel()
            }
        }
    }
    @ViewBuilder var tax:some View {
        Text("IRS Schedule E · "+year).font(.title2.bold())
        Action(title:s.t("annual")+" · Pro",primary:true){
            guard s.pro else {s.page = "pro";return}
            s.export("Schedule-E-"+year+".pdf",pdf(book.annual(year,s.t,owners:true)))
        }
        Action(title:"Schedule E · CSV"){s.export("Schedule-E-"+year+".csv",Data(csvText(book.annual(year,s.t,owners:s.pro)).utf8))}
        Action(title:s.t("csv")){s.export("RentLedger.csv",Data(book.csv().utf8))}
        ForEach(book.units){r in Action(title:s.t("statement")+" · "+r.title+" · Pro"){statement(r)}}
        ForEach(Array(book.annual(year,s.t,owners:s.pro).dropFirst().enumerated()),id:\.offset){_,row in
            HStack { ForEach(row.indices,id:\.self){i in Text(row[i]).frame(maxWidth:.infinity,alignment:.leading)} }.font(.caption).compact()
        }
    }
    @ViewBuilder var sharing:some View {
        Toggle(s.t("hide"),isOn:$hide).panel()
        let card = ShareCard(s:s,hide:hide)
        card.frame(width:540,height:675).scaleEffect(0.56).frame(width:303,height:378).frame(maxWidth:.infinity)
        Action(title:s.t("share"),primary:true) {
            let renderer = ImageRenderer(content:card.frame(width:540,height:675))
            renderer.scale = 2
            if let data = renderer.uiImage?.pngData() {s.export("RentLedger.png",data)}
        }
    }
}
struct ShareCard:View {
    @ObservedObject var s:Store
    let hide:Bool
    var body:some View {
        let values = s.book.totals(String(s.month.prefix(7)))
        VStack(alignment:.leading,spacing:26) {
            Label("RentLedger",systemImage:"checkmark.shield.fill").font(.largeTitle.bold()).foregroundStyle(mint)
            Text(formatter("MMMM yyyy",s.lang).string(from:parsed(s.month)!)).font(.title)
            Text(s.t("flow")+"    "+(hide ? "••••":s.book.money(values.flow))).font(.title.bold()).compact()
            Text("NOI    "+(hide ? "••••":s.book.money(values.noi))).font(.title.bold()).foregroundStyle(gold)
            Divider()
            Text(s.t("roll")+"    \(s.book.units.count)").font(.title2.bold())
            ForEach(Array(s.book.units.prefix(4).enumerated()),id:\.offset) { i,r in
                let key = r.through(shift(s.month,months:1)).status(today)
                HStack {
                    Text(hide ? s.t("unit")+" \(i+1)":r.title).compact()
                    Spacer()
                    Text(s.t(key)).foregroundStyle(tone(key))
                }
            }
            Spacer()
            Text(s.t("offline")).foregroundStyle(mint)
        }.padding(42).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading).foregroundStyle(ink).background(surface)
    }
}
