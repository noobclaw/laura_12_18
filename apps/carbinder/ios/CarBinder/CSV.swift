import Foundation

struct Row {
    var name: String, raw: String
    var item: Entry
    var d: Int, u: Int, c: Int
    var broken: Bool { ISO.parse(item.date) == nil }
}
struct Import {
    var source: String
    var rows: [Row]
    mutating func repair(_ date: String) {
        for i in rows.indices where rows[i].broken {
            let e = rows[i].item
            rows[i].item = Entry(date:date,title:e.title,shop:e.shop,meter:e.meter,cost:e.cost,fuel:e.fuel)
        }
    }
    func merge(_ book: Book) throws -> Book {
        var result = book
        for r in rows {
            let existing = result.cars.first { $0.name == r.name }
            var v = existing ?? Vehicle(r.name,r.item.meter,d:r.d)
            if existing == nil { v.u = r.u; v.c = r.c }
            guard v.d == r.d,v.c == r.c,r.item.valid else { throw Invalid.data }
            var item = r.item
            let factor = [3.785411784,4.54609,1.0]
            item.fuel = item.fuel*factor[r.u]/factor[v.u]
            v.log(item)
            result.put(v)
        }
        return result
    }
    func permitted(_ book: Book,_ pro: Bool) -> Bool {
        let names = Set(rows.map(\.name))
        return allowed(pro,names.union(book.cars.map(\.name)).count,rows:rows.count,imports:names.count)
    }
}
enum CSV {
    static func date(_ raw: String) -> String {
        let p = raw.prefix { $0 != " " && $0 != "T" }.split { "-/.".contains($0) }
        let n = p.compactMap { Int($0) }
        guard n.count == 3,p.count == 3 else { return raw }
        let dayFirst = n[0] > 12 || raw.contains(".")
        let a = p[0].count == 4 ? n : [n[2],n[dayFirst ? 1 : 0],n[dayFirst ? 0 : 1]]
        return String(format:"%04d-%02d-%02d",a[0],a[1],a[2])
    }
    static func table(_ text: String) throws -> [[String]] {
        let head = text.prefix { !$0.isNewline }
        let delim: Character = head.contains(";") && !head.contains(",") ? ";" : ","
        var grid: [[String]] = [], line: [String] = [], word = "", quoted = false
        let s = Array(text.replacingOccurrences(of:"\u{FEFF}",with:"")+"\n")
        var i = 0
        while i < s.count {
            let ch = s[i]
            i += 1
            if ch == "\"" {
                if quoted && i < s.count && s[i] == "\"" { word.append(ch); i += 1 }
                else { quoted.toggle() }
            } else if !quoted && (ch == delim || ch.isNewline) {
                line.append(word.trimmingCharacters(in:.whitespaces))
                word = ""
                if ch.isNewline {
                    if line.contains(where:{ !$0.isEmpty }) { grid.append(line) }
                    line = []
                }
            } else { word.append(ch) }
        }
        guard !quoted,grid.count > 1 else { throw Invalid.data }
        return grid
    }
    static func read(_ text: String,_ current: Vehicle?) throws -> Import {
        let grid = try table(text)
        let h = grid[0].map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }
        let fuelly = h.contains { ["gallons","fuelupdate","pricepergallon","fuelup","litres","liters","fuelamount"].contains($0) }
        let vmt = h.contains { ["servicedate","maintenance","servicetype","servicename","maintenancedate"].contains($0) }
        let src = fuelly ? "Fuelly" : (vmt ? "Vehicle Maintenance Tracker" : "Excel CSV")
        var rows: [Row] = []
        for r in grid.dropFirst() {
            func get(_ options: String...) -> String {
                for key in options {
                    if let i = h.firstIndex(of:key),r.indices.contains(i),!r[i].isEmpty { return r[i] }
                }
                return ""
            }
            func number(_ s: String) throws -> Double {
                if s.isEmpty { return 0 }
                guard let x = Double(s.replacingOccurrences(of:",",with:"")) else { throw Invalid.data }
                return x
            }
            func unit(_ list: [String],_ s: String,_ fallback: Int) throws -> Int {
                if s.isEmpty { return fallback }
                guard let i = list.firstIndex(of:s) else { throw Invalid.data }
                return i
            }
            let raw = get("date","servicedate","maintenancedate","fuelupdate","fuelup","datetime","dateperformed")
            let iso = date(raw)
            guard ISO.parse(iso) != nil || ["1900-01-01","0001-01-01"].contains(iso) else { throw Invalid.data }
            let name = get("vehicle","vehiclename","car","carname")
            let fuel = try number(get("fuel","gallons","liters","litres","volume","fuelamount","quantity"))
            let price = get("cost","total","totalcost","amountpaid","price","amount","totalprice")
            let cost = try price.isEmpty ? fuel*number(get("pricepergallon","priceperliter","priceperlitre","priceperunit")) : number(price)
            let title = get("title","service","servicename","maintenance","servicetype","description","type","notes")
            let shop = get("shop","vendor","station","location","provider","garage","servicedby")
            let meter = try number(get("meter","odometer","mileage","odometerreading","hours","kilometers","miles"))
            let item = Entry(date:iso,title:title.isEmpty ? (fuel>0 ? "Fuel" : src) : title,shop:shop,meter:meter,cost:cost,fuel:fuel)
            let vol = h.contains("gallons") ? 0 : (h.contains("liters") || h.contains("litres") ? 2 : current?.u ?? 2)
            rows.append(try Row(name:name.isEmpty ? current?.name ?? src : name,raw:raw,item:item,
                d:unit(distances,get("distanceunit"),current?.d ?? 0),u:unit(volumes,get("volumeunit"),vol),
                c:unit(currencies,get("currency"),current?.c ?? 0)))
        }
        return Import(source:src,rows:rows)
    }
    static func export(_ book: Book) -> String {
        var result = "Vehicle,Date,Title,Shop,Meter,Cost,Fuel,DistanceUnit,VolumeUnit,Currency,VIN,Receipt\r\n"
        for v in book.cars {
            for a in v.entries {
                let fields = [v.name,a.date,a.title,a.shop,String(a.meter),String(a.cost),String(a.fuel),distances[v.d],volumes[v.u],currencies[v.c],v.vin,a.photo.isEmpty ? "" : a.id]
                result += fields.map { "\""+$0.replacingOccurrences(of:"\"",with:"\"\"")+"\"" }.joined(separator:",")+"\r\n"
            }
        }
        return result
    }
}
