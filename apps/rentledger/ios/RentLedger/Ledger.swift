import Foundation
import CryptoKit

let categories = ["advertising","insurance","interest","repairs","supplies","taxes","utilities","management","other","hoa"]
let kinds = ["rent","water","late","opening"]
let methods = ["Zelle","bank","check","cash"]
let cycles = ["weekly","fortnightly","monthly"]
let currencies = ["USD","AUD","GBP","CAD","EUR"]
let formats = ["MM/DD/YYYY","DD/MM/YYYY","YYYY-MM-DD"]

enum Invalid: Error { case data }
func requireValid(_ ok: Bool) throws { if !ok { throw Invalid.data } }
func formatter(_ pattern: String, _ language: String = "en_US_POSIX") -> DateFormatter {
    let f = DateFormatter()
    f.locale = Locale(identifier:language)
    f.calendar = Calendar(identifier:.gregorian)
    f.dateFormat = pattern
    return f
}
func iso(_ date: Date) -> String { formatter("yyyy-MM-dd").string(from:date) }
var today: String { iso(Date()) }
func parsed(_ date:String) -> Date? { formatter("yyyy-MM-dd").date(from:date) }
func shift(_ date:String, days:Int = 0, months:Int = 0) -> String {
    let calendar = Calendar(identifier:.gregorian)
    guard let d = parsed(date), let result = calendar.date(byAdding:DateComponents(month:months,day:days),to:d) else { return date }
    return iso(result)
}
func first(_ date:String) -> String { String(date.prefix(7)) + "-01" }
func nextRent(_ date:String,_ cycle:String, _ index:Int = 1) -> String {
    cycle == "monthly" ? shift(date,months:index) : shift(date,days:index * (cycle == "weekly" ? 7 : 14))
}
func cents(_ raw:String) -> Int? {
    let v = raw.trimmingCharacters(in:.whitespacesAndNewlines).replacingOccurrences(of:",",with:".")
    guard v.range(of:#"^-?\d{1,10}(\.\d{1,2})?$"#,options:.regularExpression) != nil,
          let d = Decimal(string:v,locale:Locale(identifier:"en_US_POSIX")) else { return nil }
    return NSDecimalNumber(decimal:d * 100).intValue
}
func decimal(_ n:Int) -> String { String(format:"%.2f",Double(n)/100) }
func split(_ n:Int,_ percent:Int) -> Int {
    (n / 100) * percent + (n % 100 * percent + (n < 0 ? -50 : 50))/100
}
struct Charge: Codable, Identifiable {
    var id = UUID().uuidString
    var date:String, kind:String, amountCents:Int
}
struct PaymentAllocation: Codable {
    var chargeId:String, amountCents:Int
}
struct Payment: Codable, Identifiable {
    var id = UUID().uuidString
    var date:String, method:String, amountCents:Int
    var allocations = [PaymentAllocation]()
    var credit:Int { amountCents - allocations.reduce(0){ $0 + $1.amountCents } }
}
struct Rental: Codable, Identifiable {
    var id = UUID().uuidString
    var property:String, unit:String, tenant:String
    var rent = 0, owner = 100
    var cycle = "monthly", start = today, lease = "", safety = ""
    var charges = [Charge]()
    var payments = [Payment]()
    var demo = false
    var title:String { property + " · " + unit }
    func open(_ c:Charge) -> Int {
        c.amountCents - payments.flatMap(\.allocations).filter{$0.chargeId == c.id}.reduce(0){$0 + $1.amountCents}
    }
    var credit:Int { payments.reduce(0){$0 + $1.credit} }
    var balance:Int { charges.reduce(0){$0 + $1.amountCents} - payments.reduce(0){$0 + $1.amountCents} }
    func status(_ day:String) -> String {
        if balance < 0 { return "prepaid" }
        if balance == 0 { return "paid" }
        let pending = charges.filter{open($0)>0}
        if pending.contains(where:{open($0)<$0.amountCents}) { return "partial" }
        if pending.contains(where:{$0.date<day}) { return "overdue" }
        return "due"
    }
    func through(_ end:String) -> Rental {
        var r = self
        r.charges = charges.filter{$0.date<end}
        let ids = Set(r.charges.map(\.id))
        r.payments = payments.filter{$0.date<end}.map { p in
            var item = p
            item.allocations = p.allocations.filter{ids.contains($0.chargeId)}
            return item
        }
        return r
    }
    mutating func charge(_ c:Charge) {
        charges.append(c)
        var due = c.amountCents
        for i in payments.indices where due > 0 {
            let paid = min(due,payments[i].credit)
            if paid > 0 {
                payments[i].allocations.append(PaymentAllocation(chargeId:c.id,amountCents:paid))
                due -= paid
            }
        }
    }
    mutating func pay(_ amount:Int, _ date:String, _ method:String, priority:String = "") {
        var p = Payment(date:date,method:method,amountCents:amount)
        let ordered = charges.sorted{ ($0.id != priority ? 1 : 0, $0.date) < ($1.id != priority ? 1 : 0, $1.date) }
        for c in ordered where p.credit > 0 {
            let paid = min(open(c),p.credit)
            if paid > 0 { p.allocations.append(PaymentAllocation(chargeId:c.id,amountCents:paid)) }
        }
        payments.append(p)
    }
    var next:String {
        let posted = Set(charges.filter{$0.kind=="rent"}.map(\.date))
        var n = 0
        while posted.contains(nextRent(start,cycle,n)) { n += 1 }
        return nextRent(start,cycle,n)
    }
    mutating func postRent() {
        if rent > 0 { charge(Charge(date:next,kind:"rent",amountCents:rent)) }
    }
}
struct Expense: Codable, Identifiable {
    var id = UUID().uuidString
    var unitId:String, date:String, category:String, amountCents:Int
    var deductible = true, recurring = false, series = "", note = "", receipt = ""
}
struct Totals {
    var income = 0, spent = 0, interest = 0
    var flow:Int { income - spent }
    var noi:Int { flow + interest }
}
struct Book: Codable {
    var units = [Rental]()
    var expenses = [Expense]()
    var currency = "USD", format = formats[0]
    func canAdd(_ count:Int, pro:Bool) -> Bool { pro || units.count + count <= 2 }
    func money(_ n:Int, compact:Bool = false) -> String {
        let mark = ["USD":"$","AUD":"A$","CAD":"C$","GBP":"£","EUR":"€"][currency] ?? currency
        let number = String(abs(n)/100)
        var s = ""
        for (i,d) in number.reversed().enumerated() {
            if i>0 && i%3==0 { s = "," + s }
            s = String(d) + s
        }
        return (n<0 ? "−":"") + mark + s + (compact && n%100==0 ? "" : String(format:".%02d",abs(n)%100))
    }
    func date(_ d:String) -> String {
        let a = d.components(separatedBy:"-")
        guard a.count==3 else { return d }
        if format==formats[0] { return a[1]+"/"+a[2]+"/"+a[0] }
        if format==formats[1] { return a[2]+"/"+a[1]+"/"+a[0] }
        return d
    }
    func readDate(_ raw:String) -> String? {
        let a = raw.components(separatedBy:"/")
        func padded(_ value:String) -> String { value.count==1 ? "0"+value : value }
        let d = a.count==3 ? a[2]+"-"+padded(a[format==formats[1] ? 1:0])+"-"+padded(a[format==formats[1] ? 0:1]) : raw
        guard d.count==10, let value = parsed(d), iso(value)==d else { return nil }
        return d
    }
    func totals(_ prefix:String) -> Totals {
        var t = Totals()
        for p in units.flatMap(\.payments) where p.method != "opening" && p.date.hasPrefix(prefix) { t.income += p.amountCents }
        for e in expenses where e.date.hasPrefix(prefix) {
            t.spent += e.amountCents
            if e.category=="interest" { t.interest += e.amountCents }
        }
        return t
    }
    mutating func post(_ month:String) {
        for e in expenses.filter({$0.recurring && first($0.date)<first(month)}) {
            if expenses.contains(where:{ $0.series==e.id && first($0.date)==first(month) }) { continue }
            var copy = e
            copy.id = UUID().uuidString
            copy.recurring = false
            copy.series = e.id
            copy.receipt = ""
            copy.date = min(String(first(month).prefix(8)) + String(e.date.suffix(2)),shift(first(month),days:-1,months:1))
            expenses.append(copy)
        }
    }
    mutating func clearDemo() {
        let ids = Set(units.filter(\.demo).map(\.id))
        units.removeAll{$0.demo}
        expenses.removeAll{ids.contains($0.unitId)}
    }
    static func sample(_ day:String = today) -> Book {
        let m = first(day)
        var a = Rental(property:"Maple Duplex",unit:"Unit A",tenant:"J. Rivera",rent:260000,owner:60,start:shift(m,months:-5),lease:shift(day,days:24),safety:shift(day,days:62),demo:true)
        var b = Rental(property:"Oak Condo",unit:"#204",tenant:"A. Chen",rent:240000,owner:50,start:a.start,lease:shift(day,days:180),safety:shift(day,days:-4),demo:true)
        var result = Book()
        for i in 0..<6 {
            let d = shift(m,months:i-5)
            a.postRent()
            b.postRent()
            a.pay(i==5 ? 285000:260000,d,"Zelle")
            b.pay(240000,d,"bank")
            if i==5 {
                b.charge(Charge(date:d,kind:"water",amountCents:13500))
                b.pay(5000,d,"check")
            }
            let items = [("insurance",18000),("utilities",9000),("taxes",21000),("repairs",[67000,8000,47000,2000,18000,14000][i]),("interest",[140000,154000,143000,144000,145000,144000][i])]
            for (j,item) in items.enumerated() {
                result.expenses.append(Expense(unitId:j%2==0 ? a.id:b.id,date:d,category:item.0,amountCents:item.1,recurring:i==5 && (j==0 || j==4)))
            }
        }
        result.units = [a,b]
        return result
    }
    func validated() throws -> Book {
        try requireValid(currencies.contains(currency) && formats.contains(format))
        var ids = Set<String>()
        func unique(_ key:String) throws { try requireValid(!key.isEmpty && ids.insert(key).inserted) }
        func amount(_ n:Int) throws { try requireValid((1...999999999999).contains(n)) }
        for r in units {
            try unique(r.id)
            try requireValid(!r.property.isEmpty && !r.unit.isEmpty && cycles.contains(r.cycle) && (0...100).contains(r.owner) && (0...999999999999).contains(r.rent))
            try requireValid(readDate(r.start)==r.start && [r.lease,r.safety].allSatisfy{$0.isEmpty || readDate($0)==$0})
            try requireValid(units.allSatisfy{$0.property != r.property || $0.owner==r.owner})
            var remaining = [String:Int]()
            for c in r.charges {
                try unique(c.id)
                try amount(c.amountCents)
                try requireValid(readDate(c.date)==c.date && kinds.contains(c.kind))
                remaining[c.id] = c.amountCents
            }
            for p in r.payments {
                try unique(p.id)
                try amount(p.amountCents)
                try requireValid(readDate(p.date)==p.date && (methods+["opening"]).contains(p.method))
                var left = p.amountCents
                for x in p.allocations {
                    try amount(x.amountCents)
                    try requireValid(x.amountCents<=left && (remaining[x.chargeId] ?? 0)>=x.amountCents)
                    remaining[x.chargeId,default:0] -= x.amountCents
                    left -= x.amountCents
                }
            }
            try requireValid(r.credit==0 || remaining.values.allSatisfy{$0==0})
        }
        for e in expenses {
            try unique(e.id)
            try amount(e.amountCents)
            try requireValid(readDate(e.date)==e.date && categories.contains(e.category) && units.contains{$0.id==e.unitId})
        }
        return self
    }
    struct Archive:Codable { let version:Int, payload:String, sha256:String }
    static func digest(_ data:Data) -> String { SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined() }
    func backup() throws -> Data {
        let bytes = try JSONEncoder().encode(self)
        return try JSONEncoder().encode(Archive(version:1,payload:bytes.base64EncodedString(),sha256:Self.digest(bytes)))
    }
    static func restore(_ data:Data) throws -> Book {
        let a = try JSONDecoder().decode(Archive.self,from:data)
        guard a.version==1, let bytes = Data(base64Encoded:a.payload), digest(bytes)==a.sha256 else { throw Invalid.data }
        return try JSONDecoder().decode(Book.self,from:bytes).validated()
    }
}
