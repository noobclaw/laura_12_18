import Foundation
import CryptoKit

let currencies = ["USD","CAD","GBP","EUR","AUD","MXN","JPY"]
let cycles = ["weekly","biweekly","semi","monthly"]
func now() -> Int { Int(Date().timeIntervalSince1970) }
extension Int {
    var date:Date { Date(timeIntervalSince1970:Double(self)) }
}
extension Date {
    var epoch:Int { Int(timeIntervalSince1970) }
}
extension Calendar {
    func plus(_ day:Date,_ n:Int) -> Date { date(byAdding:.day,value:n,to:day)! }
    func weekday(_ day:Date) -> Int { (component(.weekday,from:day)+5)%7+1 }
    func week(_ day:Date,_ first:Int) -> Date { plus(startOfDay(for:day),-((weekday(day)-first+7)%7)) }
    func at(_ day:Date,_ minutes:Int) -> Int {
        date(bySettingHour:minutes/60,minute:minutes%60,second:0,of:day,
             matchingPolicy:.nextTimePreservingSmallerComponents)!.epoch
    }
    func minute(_ day:Date) -> Int { component(.hour,from:day)*60+component(.minute,from:day) }
}
struct Job:Codable,Identifiable,Equatable {
    var id = UUID().uuidString, name = "", rate = 24.0, pause = 30
    var weekly = false, threshold = 8.0, multiplier = 1.5
    var flat = 0.0, night = 0.0, nightFrom = 1320, nightTo = 360, weekend = 0.0, demo = false
}
struct Shift:Codable,Identifiable,Equatable {
    var job:String, start:Int, end:Int, pause = 0, tips = 0.0, planned = false, demo = false
    var id = UUID().uuidString
}
struct Block {
    var start:Int, end:Int, kind:Int, night:Bool
}
struct Pay {
    var regular = 0.0, overtime = 0.0, night = 0.0, weekend = 0.0, tips = 0.0, gross = 0.0, net = 0.0
    var hours:Double { regular+overtime }
    static func + (a:Pay,b:Pay) -> Pay {
        Pay(regular:a.regular+b.regular,overtime:a.overtime+b.overtime,night:a.night+b.night,
            weekend:a.weekend+b.weekend,tips:a.tips+b.tips,gross:a.gross+b.gross,net:a.net+b.net)
    }
}
struct Entry:Identifiable {
    let shift:Shift, job:Job, pay:Pay, blocks:[Block]
    var id:String { shift.id }
}
extension Array where Element == Entry {
    var total:Pay { reduce(Pay()) { $0+$1.pay } }
}
private struct Archive:Codable {
    let version:Int, payload:Data, sha256:String
}
private func digest(_ data:Data) -> String {
    SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
}
enum LedgerError:Error { case invalid }

struct Ledger:Codable,Equatable {
    var jobs = [Job](), shifts = [Shift]()
    var zoneName = TimeZone.current.identifier, first = 1, cycle = 0
    var currency = "USD", tax = 18.0, deduction = 0.0
    var punchStartEpochSeconds = 0, punchJob = ""
    var cal:Calendar {
        var c = Calendar(identifier:.gregorian)
        c.timeZone = TimeZone(identifier:zoneName) ?? .current
        return c
    }
    func canAdd(_ pro:Bool) -> Bool { pro || jobs.count<2 }
    func period(_ day:Date) -> Range<Date> {
        let c = cal, w = c.week(day,first)
        let m = c.dateInterval(of:.month,for:day)!
        switch cycle {
        case 3: return m.start..<m.end
        case 2:
            let mid = c.plus(m.start,15)
            return day<mid ? m.start..<mid : mid..<m.end
        case 1:
            let anchor = c.week(c.date(from:DateComponents(year:1970,month:1,day:5))!,first)
            let days = c.dateComponents([.day],from:anchor,to:w).day!
            let begin = days%14 == 0 ? w : c.plus(w,-7)
            return begin..<c.plus(begin,14)
        default: return w..<c.plus(w,7)
        }
    }
    func elapsed(_ at:Int = now()) -> Int { punchStartEpochSeconds == 0 ? 0 : max(0,at-punchStartEpochSeconds) }
    mutating func punchIn(_ id:String,_ at:Int = now()) {
        guard punchJob.isEmpty, jobs.contains(where:{ $0.id == id }) else { return }
        punchStartEpochSeconds = at
        punchJob = id
    }
    func live(_ at:Int = now()) -> Shift {
        let pause = jobs.first { $0.id == punchJob }?.pause ?? 0
        return Shift(job:punchJob,start:punchStartEpochSeconds,end:max(at,punchStartEpochSeconds+1),
                     pause:elapsed(at)>pause*60 ? pause : 0,id:"active")
    }
    mutating func punchOut(_ at:Int = now()) {
        guard !punchJob.isEmpty else { return }
        var s = live(at)
        s.id = UUID().uuidString
        shifts.append(s)
        punchJob = ""
        punchStartEpochSeconds = 0
    }
    func duplicate(_ s:Shift) -> Shift {
        let start = cal.plus(s.start.date,1).epoch
        return Shift(job:s.job,start:start,end:cal.plus(s.end.date,1).epoch,pause:s.pause,tips:s.tips,planned:start>now())
    }
    mutating func clearDemo() {
        shifts.removeAll { $0.demo }
        let keep = Set(shifts.map { $0.job } + [punchJob])
        jobs.removeAll { $0.demo && !keep.contains($0.id) }
    }
    func validate() throws {
        let ids = Set(jobs.map { $0.id })
        guard TimeZone(identifier:zoneName) != nil, (1...7).contains(first),cycles.indices.contains(cycle),
              currencies.contains(currency),tax>=0,deduction>=0,tax+deduction<=100,
              ids.count == jobs.count, Set(shifts.map { $0.id }).count == shifts.count,
              (punchJob.isEmpty && punchStartEpochSeconds == 0) ||
                (ids.contains(punchJob) && (1...253402300799).contains(punchStartEpochSeconds))
        else { throw LedgerError.invalid }
        for j in jobs {
            guard !j.id.isEmpty,!j.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  [j.pause,j.nightFrom,j.nightTo].allSatisfy({ (0...1439).contains($0) }),
                  [1.5,2].contains(j.multiplier),
                  [j.rate,j.threshold,j.flat,j.night,j.weekend].allSatisfy({ (0...1e9).contains($0) })
            else { throw LedgerError.invalid }
        }
        for s in shifts {
            guard !s.id.isEmpty,ids.contains(s.job),s.start>0,s.end>s.start,s.end<=253402300799,
                  (0...1439).contains(s.pause),s.pause*60<s.end-s.start,(0...1e9).contains(s.tips)
            else { throw LedgerError.invalid }
        }
    }
    func backup() throws -> Data {
        let data = try JSONEncoder().encode(self)
        return try JSONEncoder().encode(Archive(version:1,payload:data,sha256:digest(data)))
    }
    static func restore(_ bytes:Data) throws -> Ledger {
        let a = try JSONDecoder().decode(Archive.self,from:bytes)
        guard a.version == 1, a.sha256 == digest(a.payload) else { throw LedgerError.invalid }
        let book = try JSONDecoder().decode(Self.self,from:a.payload)
        try book.validate()
        return book
    }
    static func sample(_ day:Date = Date(),zone:TimeZone = .current) -> Ledger {
        let a = Job(name:"Night Warehouse",weekly:true,threshold:31,flat:30,night:2.5,demo:true)
        let b = Job(name:"Weekend Freelance",rate:35,demo:true)
        var book = Ledger(jobs:[a,b],zoneName:zone.identifier)
        let c = book.cal
        book.first = c.weekday(c.plus(day,1))
        for n in [-5,-4,-3,-2] {
            let d = c.plus(day,n)
            book.shifts.append(Shift(job:a.id,start:c.at(d,1140),end:c.at(c.plus(d,1),210),
                                     pause:30,tips:n == -2 ? 6 : 0,demo:true))
        }
        book.shifts.append(Shift(job:b.id,start:c.at(day,540),end:c.at(day,1050),pause:30,tips:18,demo:true))
        return book
    }
    // Skip whole intervals between changes in rate. Explicitly include clock
    // transitions so repeated and missing local minutes keep their true length.
    private func nextBoundary(_ stamp:Int,_ m:Int,_ second:Int,_ j:Job,_ transition:Int) -> Int {
        var stop = 1440
        if j.night>0 {
            if j.nightFrom>m { stop = min(stop,j.nightFrom) }
            if j.nightTo>m { stop = min(stop,j.nightTo) }
        }
        return min(stamp+(stop-m)*60-second,transition)
    }

    func entries(_ forecast:Bool = false) -> [Entry] {
        var used = [String:[Date:Int]]()
        let lookup = Dictionary(uniqueKeysWithValues:jobs.map { ($0.id,$0) })
        let c = cal
        return shifts.filter { forecast || !$0.planned }.sorted { $0.start<$1.start }.compactMap { s in
            guard let j = lookup[s.job] else { return nil }
            let day = j.weekly ? c.week(s.start.date,first) : c.startOfDay(for:s.start.date)
            let prior = used[j.id]?[day] ?? 0
            let paid = s.end-s.start-s.pause*60
            let regular = min(paid,max(0,Int((j.threshold*3600).rounded())-prior))
            used[j.id,default:[:]][day] = prior+paid
            let pauseAt = s.start+paid/2, resume = pauseAt+s.pause*60
            var blocks = [Block]()
            var cursor = s.start, work = 0, night = 0, weekend = 0
            var transition = c.timeZone.nextDaylightSavingTimeTransition(after:s.start.date)?.epoch ?? Int.max
            while cursor<s.end {
                if cursor>=transition {
                    transition = c.timeZone.nextDaylightSavingTimeTransition(after:cursor.date.addingTimeInterval(1))?.epoch ?? Int.max
                }
                let local = c.dateComponents([.hour,.minute,.second,.weekday],from:cursor.date)
                let m = local.hour! * 60 + local.minute!
                let resting = cursor>=pauseAt && cursor<resume
                let kind = resting ? 2 : work>=regular ? 1 : 0
                let diff = !resting && j.night>0 && (j.nightFrom<=j.nightTo
                    ? (m>=j.nightFrom && m<j.nightTo) : (m>=j.nightFrom || m<j.nightTo))
                var next = min(s.end,nextBoundary(cursor,m,local.second!,j,transition))
                if cursor<pauseAt { next = min(next,pauseAt) }
                if resting { next = min(next,resume) }
                if kind == 0 { next = min(next,cursor+regular-work) }
                if !resting {
                    work += next-cursor
                    if diff { night += next-cursor }
                    if local.weekday == 1 || local.weekday == 7 { weekend += next-cursor }
                }
                if let last = blocks.last,last.kind == kind,last.night == diff,!(m == 0 && local.second == 0) {
                    blocks[blocks.count-1].end = next
                } else { blocks.append(Block(start:cursor,end:next,kind:kind,night:diff)) }
                cursor = next
            }
            let ot = paid-regular, otRate = j.flat>0 ? j.flat : j.rate*j.multiplier
            let factor = currency == "JPY" ? 1.0 : 100.0
            func money(_ x:Double) -> Double { floor(x*factor+0.50000001)/factor }
            let base = Double(regular)*j.rate+Double(ot)*otRate
            let premiums = Double(night)*j.night+Double(weekend)*j.weekend
            let gross = money((base+premiums)/3600+s.tips)
            let p = Pay(regular:Double(regular)/3600,overtime:Double(ot)/3600,night:Double(night)/3600,
                        weekend:Double(weekend)/3600,tips:s.tips,gross:gross,net:money(gross*(100-tax-deduction)/100))
            return Entry(shift:s,job:j,pay:p,blocks:blocks)
        }
    }
}
