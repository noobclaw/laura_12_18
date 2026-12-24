import Foundation

let fields = ["job","date","start","end","rate","pause","tips"]
let aliases = [["job","job name","client","project"],["date","work date","start date"],
               ["start","time in","clock in","start time","in"],["end","time out","clock out","end time","out"],
               ["rate","hourly rate","wage"],["break","break minutes","pause","break (min)"],["tips","tip"]]
func number(_ v:Double) -> String { String(format:"%.2f",v) }
func clock(_ m:Int) -> String { String(format:"%02d:%02d",m/60,m%60) }
func parseTime(_ raw:String) throws -> Int {
    let text = raw.trimmingCharacters(in:.whitespaces).uppercased()
    let pm = text.hasSuffix("PM"), meridian = pm || text.hasSuffix("AM")
    let parts = (meridian ? String(text.dropLast(2)) : text).trimmingCharacters(in:.whitespaces).split(separator:":")
    guard parts.count>=2,let h = Int(parts[0]),let m = Int(parts[1]),(0...59).contains(m),
          (meridian ? (1...12) : (0...23)).contains(h) else { throw LedgerError.invalid }
    return (meridian ? h%12+(pm ? 12 : 0) : h)*60+m
}
func csvRow(_ values:[String]) -> String {
    values.map { "\""+$0.replacingOccurrences(of:"\"",with:"\"\"")+"\"" }.joined(separator:",")+"\r\n"
}
extension Ledger {
    func csv() -> String {
        var text = csvRow(["Job","Date","Start","End","Rate","Break minutes","Tips","Regular","OT","Night Diff",
            "Weekend Premium","Hours","Gross","Withheld","Net","Currency","End Date","Planned","Start UTC","End UTC"])
        func amounts(_ p:Pay) -> [String] {
            [p.tips,p.regular,p.overtime,p.night,p.weekend,p.hours,p.gross,p.gross-p.net,p.net].map(number)+[currency]
        }
        let date = DateFormatter()
        date.locale = Locale(identifier:"en_US_POSIX")
        date.timeZone = cal.timeZone
        date.dateFormat = "yyyy-MM-dd"
        let rows = entries(true), empty = Array(repeating:"",count:4)
        for j in jobs {
            let group = rows.filter { $0.job.id == j.id }
            for e in group {
                let s = e.shift, a = e.shift.start.date, b = e.shift.end.date
                let first = [j.name,date.string(from:a),clock(cal.minute(a)),clock(cal.minute(b)),number(j.rate),String(s.pause)]
                let last = [date.string(from:b),String(s.planned),String(s.start),String(s.end)]
                text += csvRow(first+amounts(e.pay)+last)
            }
            if group.isEmpty { text += csvRow([j.name,"","","",number(j.rate),""]+amounts(Pay())+empty) }
        }
        return text+csvRow(["TOTAL","","","","",""]+amounts(rows.total)+empty)
    }
}
func parseCSV(_ text:String) throws -> [[String]] {
    var result = [[String]](), row = [String](), field = "", quoted = false
    let src = Array(text.trimmingCharacters(in:CharacterSet(charactersIn:"\u{feff}"))
        .replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")+"\n")
    let top = src.prefix { $0 != "\n" }
    let delimiter:Character = top.filter { $0 == ";" }.count > top.filter { $0 == "," }.count ? ";" : ","
    var i = 0
    while i<src.count {
        let ch = src[i]
        i += 1
        if ch == "\"" {
            if quoted && i<src.count && src[i] == "\"" { field.append(ch); i += 1 }
            else { quoted.toggle() }
        } else if !quoted && (ch == delimiter || ch == "\n") {
            row.append(field)
            field = ""
            if ch == "\n" {
                if row.contains(where:{ !$0.isEmpty }) { result.append(row) }
                row = []
            }
        } else { field.append(ch) }
    }
    guard !quoted,result.count>1 else { throw LedgerError.invalid }
    return result
}
struct Importer {
    let rows:[[String]]
    var headers:[String] { rows[0] }
    var suggested:[Int] {
        aliases.map { names in headers.firstIndex { names.contains($0.trimmingCharacters(in:.whitespaces).lowercased()) } ?? -1 }
    }
    init(_ text:String) throws { rows = try parseCSV(text) }
    func merge(_ original:Ledger,_ map:[Int],_ dayFirst:Bool = false) throws -> Ledger {
        guard map.count == fields.count,map.prefix(4).allSatisfy({ $0>=0 }),Set(map.prefix(4)).count == 4 else { throw LedgerError.invalid }
        var book = original
        let c = book.cal
        for row in rows.dropFirst() {
            func cell(_ i:Int) -> String { row.indices.contains(map[i]) ? row[map[i]].trimmingCharacters(in:.whitespaces) : "" }
            func extra(_ key:String) -> String {
                guard let i = headers.firstIndex(of:key),row.indices.contains(i) else { return "" }
                return row[i]
            }
            func amount(_ i:Int,_ fallback:Double) throws -> Double {
                if cell(i).isEmpty { return fallback }
                guard let n = Double(cell(i).replacingOccurrences(of:",",with:".")),(0...1e9).contains(n) else { throw LedgerError.invalid }
                return n
            }
            let name = cell(0)
            if name == "TOTAL" && cell(1).isEmpty { continue }
            guard !name.isEmpty else { throw LedgerError.invalid }
            if !book.jobs.contains(where:{ $0.name == name }) {
                book.jobs.append(Job(name:name,rate:try amount(4,0),pause:0))
            }
            let j = book.jobs.first { $0.name == name }!
            if cell(1).isEmpty && cell(2).isEmpty && cell(3).isEmpty { continue }
            let parts = cell(1).components(separatedBy:CharacterSet(charactersIn:"/.-")).compactMap { Int($0) }
            guard parts.count == 3,parts.allSatisfy({ (1...9999).contains($0) }) else { throw LedgerError.invalid }
            let iso = parts[0]>999
            let dc = DateComponents(year:iso ? parts[0] : parts[2],month:iso || dayFirst ? parts[1] : parts[0],
                                    day:iso ? parts[2] : dayFirst ? parts[0] : parts[1])
            guard dc.isValidDate(in:c),let day = c.date(from:dc) else { throw LedgerError.invalid }
            let a = try parseTime(cell(2)), b = try parseTime(cell(3))
            let start = Int(extra("Start UTC")) ?? c.at(day,a)
            let end = Int(extra("End UTC")) ?? c.at(c.plus(day,b<=a ? 1 : 0),b)
            let pause:Int
            if cell(5).contains(":") { pause = try parseTime(cell(5)) }
            else { pause = Int(try amount(5,Double(j.pause))) }
            if !book.shifts.contains(where:{ $0.job == j.id && $0.start == start && $0.end == end }) {
                book.shifts.append(Shift(job:j.id,start:start,end:end,pause:pause,tips:try amount(6,0),planned:extra("Planned") == "true"))
            }
        }
        try book.validate()
        return book
    }
}
