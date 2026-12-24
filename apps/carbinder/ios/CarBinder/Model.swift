import Foundation
import CryptoKit

let distances = ["mi","km","hr"]
let volumes = ["US gal","UK imp gal","L"]
let economies = ["US MPG","UK MPG","L/100km","km/L"]
let currencies = ["USD","CAD","GBP","EUR","AUD","JPY"]
let locales = ["en","zh-Hant","zh-Hans","ja","ko","de","fr","es","pt-BR","it"]
let languages = ["English","繁體中文","简体中文","日本語","한국어","Deutsch","Français","Español","Português (Brasil)","Italiano"]
enum Invalid: Error { case data }
enum ISO {
    static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()
    static func string(_ date: Date, _ c: Calendar = calendar) -> String {
        let p = c.dateComponents([.year,.month,.day], from: date)
        return String(format:"%04d-%02d-%02d",p.year!,p.month!,p.day!)
    }
    static var today: String { string(Date(),Calendar(identifier:.gregorian)) }
    static func parse(_ s: String) -> Date? {
        guard s.count == 10, s >= "1950-01-01" else { return nil }
        let p = s.split(separator:"-").compactMap { Int($0) }
        guard p.count == 3, let date = calendar.date(from:DateComponents(year:p[0],month:p[1],day:p[2])),
              string(date) == s else { return nil }
        return date
    }
    static func shift(_ s: String, days: Int = 0, months: Int = 0) -> String {
        guard let date = parse(s), let next = calendar.date(byAdding:DateComponents(month:months,day:days),to:date) else { return "" }
        return string(next)
    }
}
extension Double {
    func fmt(_ n: Int = 1) -> String { String(format:"%.\(n)f",locale:Locale(identifier:"en_US_POSIX"), self) }
    var reading: String { fmt(truncatingRemainder(dividingBy:1) == 0 ? 0 : 1) }
}
func economy(_ distance: Double,_ amount: Double,_ d: Int,_ u: Int,_ e: Int) -> Double {
    guard distance > 0, amount > 0 else { return 0 }
    let liters = amount * [3.785411784,4.54609,1.0][u]
    if d == 2 { return liters/distance }
    let km = d == 0 ? distance*1.609344 : distance
    switch e {
    case 0: return km/1.609344/(liters/3.785411784)
    case 1: return km/1.609344/(liters/4.54609)
    case 2: return liters/km*100
    default: return km/liters
    }
}
struct Entry: Codable, Identifiable, Equatable {
    let date: String
    var title: String
    var shop: String
    var meter: Double
    var cost: Double
    var fuel: Double
    var photo = ""
    var id = UUID().uuidString
    var valid: Bool { ISO.parse(date) != nil && !title.isEmpty && [meter,cost,fuel].allSatisfy { $0.isFinite && $0 >= 0 } }
}
struct Rule: Codable, Equatable, Identifiable {
    var kind: Int
    var due: Double
    var date: String
    var span: Double
    var months: Int
    var id: Int { kind }
    func days(_ now: String = ISO.today) -> Int {
        guard let from = ISO.parse(now), let to = ISO.parse(date) else { return 0 }
        return ISO.calendar.dateComponents([.day],from:from,to:to).day ?? 0
    }
    func state(_ meter: Double, _ now: String = ISO.today) -> Int {
        if due <= meter || days(now) <= 0 { return 2 }
        return due-meter <= span*0.1 || days(now) <= 30 ? 1 : 0
    }
    func roll(_ item: Entry) -> Rule {
        Rule(kind:kind,due:item.meter+span,date:ISO.shift(item.date,months:months),span:span,months:months)
    }
}
struct Vehicle: Codable, Equatable, Identifiable {
    var name: String
    var meter: Double
    var kind = 0, vin = "", d = 0, u = 2, e = 1, c = 0
    var start: Double
    var rules: [Rule]
    var entries: [Entry] = []
    var demo = false
    var id: String { name }
    init(_ name: String,_ meter: Double,d: Int = 0) {
        self.name = name
        self.meter = meter
        self.d = d
        start = meter
        rules = [5000.0,6000,30000,15000,12000,60000].enumerated().map { i,x in
            let span = d == 2 ? x/100 : x
            let months = [6,6,24,12,12,60][i]
            return Rule(kind:i,due:meter+span,date:ISO.shift(ISO.today,months:months),span:span,months:months)
        }
    }
    var total: Double { entries.reduce(0) { $0+$1.cost } }
    var per: Double { meter > start ? total/(meter-start) : 0 }
    var fills: [Entry] { entries.filter { $0.fuel > 0 }.sorted { $0.meter < $1.meter } }
    var trend: [Double] { zip(fills,fills.dropFirst()).map { a,b in economy(b.meter-a.meter,b.fuel,d,u,e) } }
    var average: Double {
        let f = fills
        guard let first = f.first, let last = f.last else { return 0 }
        return economy(last.meter-first.meter,f.dropFirst().reduce(0) { $0+$1.fuel },d,u,e)
    }
    var unit: String { d == 2 ? "L/hr" : economies[e] }
    mutating func log(_ item: Entry, completion: Int? = nil) {
        meter = max(meter,item.meter)
        start = min(start,item.meter)
        entries.append(item)
        rules = rules.map { $0.kind == completion ? $0.roll(item) : $0 }
    }
    var valid: Bool {
        guard !name.isEmpty,(0...5).contains(kind),distances.indices.contains(d),volumes.indices.contains(u),
              economies.indices.contains(e),currencies.indices.contains(c),meter.isFinite,start >= 0,start <= meter,
              Set(entries.map(\.id)).count == entries.count,entries.allSatisfy({ $0.valid && $0.meter <= meter }),
              rules.map(\.kind).sorted() == Array(0...5) else { return false }
        return rules.allSatisfy { ISO.parse($0.date) != nil && $0.span > 0 && $0.due >= 0 && (1...600).contains($0.months) }
    }
    static func example() -> Vehicle {
        var v = Vehicle("2021 Toyota RAV4 Hybrid",48250)
        v.demo = true
        v.vin = "DEMO-RAV4-2021"
        let t = ISO.today
        v.rules[0].due = 48700
        v.rules[0].date = ISO.shift(t,days:18)
        v.rules[1].due = 50350
        v.rules[1].date = ISO.shift(t,days:87)
        let services: [(Int,String,String,Double,Double)] = [(360,"Inspection","Oak Street Auto",38200,62),(218,"Air filter","Union Garage",41900,48.75),(164,"Oil & filter","Valley Toyota",43700,89.95),(95,"Tire rotation","Westside Tires",44350,34)]
        for (days,title,shop,meter,cost) in services {
            v.log(Entry(date:ISO.shift(t,days:-days),title:title,shop:shop,meter:meter,cost:cost,fuel:0))
        }
        for (i,x) in [36.5,37.6,35.8,38.2,35.9836].enumerated() {
            v.log(Entry(date:ISO.shift(t,days:i*12-49),title:"Fuel",shop:"Pacific Fuel",meter:46906+336*Double(i),cost:x*1.08,fuel:x))
        }
        return v
    }
}
struct Book: Codable, Equatable {
    var cars: [Vehicle]
    var version = 1
    var valid: Bool { version == 1 && cars.allSatisfy(\.valid) && Set(cars.map(\.name)).count == cars.count }
    mutating func put(_ v: Vehicle) {
        if let i = cars.firstIndex(where:{ $0.name == v.name }) { cars[i] = v }
        else { cars.append(v) }
    }
}
func allowed(_ pro: Bool, _ vehicles: Int, rows: Int = 0, imports: Int = 1) -> Bool {
    pro || (vehicles <= 1 && rows <= 20 && imports <= 1)
}
enum Archive {
    static func hash(_ data: Data) -> String { SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined() }
    static func encode(_ book: Book) throws -> Data {
        guard book.valid else { throw Invalid.data }
        let body = try JSONEncoder().encode(book)
        return Data((hash(body)+"\n").utf8)+body
    }
    static func decode(_ data: Data) throws -> Book {
        guard data.count > 65 else { throw Invalid.data }
        let body = Data(data.dropFirst(65))
        guard Data((hash(body)+"\n").utf8) == data.prefix(65) else { throw Invalid.data }
        let book = try JSONDecoder().decode(Book.self,from:body)
        guard book.valid else { throw Invalid.data }
        return book
    }
}
let sample = "Summit Auto\n2025-04-27\nOdometer: 47,182 mi\nSubtotal 80.00\nTotal: 86.50"
struct Receipt {
    var shop: String, date: String, cost: String, meter: String
    init(_ text: String) {
        func field(_ pattern: String) -> String {
            guard let re = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive),
                  let match = re.firstMatch(in:text,range:NSRange(text.startIndex...,in:text)),
                  let range = Range(match.range(at:1),in:text) else { return "" }
            return String(text[range]).replacingOccurrences(of:",",with:"")
        }
        shop = text.trimmingCharacters(in:.whitespacesAndNewlines).components(separatedBy:.newlines).first?.trimmingCharacters(in:.whitespaces) ?? ""
        date = field(#"\b(\d{4}-\d\d-\d\d)\b"#)
        if ISO.parse(date) == nil { date = "" }
        cost = field(#"\b(?:grand\s+)?total[^\d\n]*([\d,]+(?:\.\d+)?)"#)
        meter = field(#"\b(?:odo(?:meter)?|mileage|hours)[^\d\n]*([\d,]+(?:\.\d+)?)"#)
    }
}
