import SwiftUI
import PhotosUI

struct Editor:View {
    @ObservedObject var s:Store
    @State private var fields = [String:String]()
    @State private var category = "repairs"
    @State private var kind = "rent"
    @State private var method = "Zelle"
    @State private var priority = ""
    @State private var cycle = "monthly"
    @State private var deductible = true
    @State private var recurring = false
    @State private var receipt = ""
    @State private var photo:PhotosPickerItem?
    @State private var scanning = false
    @State private var loaded = false
    func field(_ key:String,_ numeric:Bool = false) -> some View {
        VStack(alignment:.leading,spacing:5) {
            Text(s.t(key)).font(.caption).foregroundStyle(muted)
            TextField(key=="date" || key=="start" || key=="lease" || key=="safety" ? s.book.format:s.t(key),text:Binding(get:{fields[key] ?? ""},set:{fields[key] = $0}))
                .keyboardType(numeric ? .decimalPad:.default).padding(12).background(raised,in:RoundedRectangle(cornerRadius:12))
        }
    }
    func select(_ choices:[String],_ binding:Binding<String>) -> some View {
        Menu {
            ForEach(choices,id:\.self){ item in Button(s.t(item)){binding.wrappedValue = item} }
        } label:{ HStack {Text(s.t(binding.wrappedValue)); Spacer(); Image(systemName:"chevron.down")}.panel() }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            if ["add","edit"].contains(s.page) {
                field("property")
                field("unit")
                field("tenant")
                field("rent",true)
                select(cycles,$cycle)
                field("start")
                field("lease")
                field("safety")
                if s.pro {field("owner",true)}
                else { Action(title:s.t("owner")+" · Pro"){s.page = "pro"} }
            } else {
                Menu {
                    ForEach(s.book.units) { r in Button(r.title){s.selected = r.id; priority = ""} }
                } label:{HStack{Text(s.current?.title ?? "");Spacer();Image(systemName:"chevron.down")}.panel()}
                field("date")
                field("amount",true)
                switch s.page {
                case "charge": select(kinds,$kind)
                case "payment": payment
                default: expense
                }
            }
            Action(title:s.t("save"),primary:true){s.run{try save()}}.disabled(scanning)
        }.onAppear {
            if !loaded { load();loaded = true }
        }
    }
    @ViewBuilder var payment:some View {
        select(methods,$method)
        if let r = s.current {
            Text(s.t("priority")).font(.footnote).foregroundStyle(muted)
            Menu {
                Button(s.t("auto")){priority = ""}
                ForEach(r.charges.filter{r.open($0)>0}) { c in
                    Button(line(r,c)){priority = c.id}
                }
            } label:{
                HStack {
                    Text(r.charges.first{$0.id==priority}.map{line(r,$0)} ?? s.t("auto"))
                    Spacer()
                    Image(systemName:"chevron.down")
                }.panel()
            }
        }
    }
    func line(_ r:Rental,_ c:Charge) -> String {
        s.t(c.kind)+" · "+s.book.date(c.date)+" · "+s.book.money(r.open(c))
    }
    @ViewBuilder var expense:some View {
        select(categories,$category)
        field("note")
        Toggle(s.t(deductible ? "deduct":"nonTax"),isOn:$deductible)
        Toggle(s.t("recurring"),isOn:$recurring)
        PhotosPicker(selection:$photo,matching:.images) { Label(s.t("photo"),systemImage:"photo").foregroundStyle(mint).padding(.vertical,8) }
            .onChange(of:photo) { _,item in
                guard let item else {return}
                scanning = true
                Task {
                    defer { scanning = false }
                    do {
                        guard let data = try await item.loadTransferable(type:Data.self) else {throw Invalid.data}
                        let scan = try await Task.detached{try Scan.read(data)}.value
                        receipt = scan.image
                        if let value = scan.amount {fields["amount"] = decimal(value)}
                        else {s.notice = "manual"}
                    } catch {s.notice = "fileerror"}
                }
            }
        if scanning { ProgressView() }
        if let bytes = Data(base64Encoded:receipt),let image = UIImage(data:bytes) {
            Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:320)
        }
        Action(title:s.t("sample")) {
            if let amount = ExpenseReceiptParser.parse("Maple Hardware\nSupplies 42.00\nTax 3.50\nTOTAL 45.50") {
                fields["amount"] = decimal(amount)
                fields["note"] = "Maple Hardware"
                category = "supplies"
            }
        }
    }
    func load() {
        fields["date"] = s.book.date(first(today)==s.month ? today:s.month)
        fields["start"] = s.book.date(s.month)
        fields["owner"] = "100"
        if s.page=="edit",let r = s.current {
            fields = ["property":r.property,"unit":r.unit,"tenant":r.tenant,"rent":decimal(r.rent),"owner":String(r.owner),
                      "start":s.book.date(r.start),"lease":s.book.date(r.lease),"safety":s.book.date(r.safety)]
            cycle = r.cycle
        }
        if s.page=="expense",let e = s.book.expenses.first(where:{$0.id==s.editing}) {
            fields = ["date":s.book.date(e.date),"amount":decimal(e.amountCents),"note":e.note]
            category = e.category
            recurring = e.recurring
            deductible = e.deductible
            receipt = e.receipt
        }
    }
    func save() throws {
        var b = s.book
        func value(_ key:String) -> String { (fields[key] ?? "").trimmingCharacters(in:.whitespacesAndNewlines) }
        func date(_ key:String) throws -> String {
            if value(key).isEmpty && ["lease","safety"].contains(key) { return "" }
            guard let d = b.readDate(value(key)) else {throw Invalid.data}
            return d
        }
        if ["add","edit"].contains(s.page) {
            let adding = s.page=="add"
            guard !adding || b.canAdd(1,pro:s.pro) else {s.page = "pro";return}
            var r = adding ? Rental(property:"",unit:"",tenant:""):s.current!
            r.property = value("property")
            r.unit = value("unit")
            r.tenant = value("tenant")
            r.cycle = cycle
            r.start = try date("start")
            r.lease = try date("lease")
            r.safety = try date("safety")
            guard let n = cents(value("rent")), n>0 else {throw Invalid.data}
            r.rent = n
            if let peer = b.units.first(where:{$0.property==r.property && $0.id != r.id}), adding || !s.pro {r.owner = peer.owner}
            else if s.pro {r.owner = Int(value("owner")) ?? -1}
            for i in b.units.indices where b.units[i].property==r.property {b.units[i].owner = r.owner}
            if adding { r.postRent(); b.units.append(r) }
            else if let i = b.units.firstIndex(where:{$0.id==r.id}) {b.units[i] = r}
            try s.write(b)
            s.selected = r.id
            s.page = "ledger"
        } else {
            guard let i = b.units.firstIndex(where:{$0.id==s.current?.id}),let n = cents(value("amount")),n>0 else {throw Invalid.data}
            let d = try date("date")
            if s.page=="charge" {b.units[i].charge(Charge(date:d,kind:kind,amountCents:n))}
            else if s.page=="payment" {b.units[i].pay(n,d,method,priority:priority)}
            else {
                var e = Expense(unitId:b.units[i].id,date:d,category:category,amountCents:n,deductible:deductible,recurring:recurring,note:value("note"),receipt:receipt)
                if let j = b.expenses.firstIndex(where:{$0.id==s.editing}) {
                    e.id = b.expenses[j].id
                    e.series = b.expenses[j].series
                    b.expenses[j] = e
                } else {b.expenses.append(e)}
            }
            try s.write(b)
            s.month = first(d)
            s.page = s.page=="expense" ? "expenses":"ledger"
            let defaults = UserDefaults.standard
            let count = defaults.integer(forKey:"savedRecords")+1
            defaults.set(count,forKey:"savedRecords")
            if count==3 { s.page = "rate" }
        }
    }
}
