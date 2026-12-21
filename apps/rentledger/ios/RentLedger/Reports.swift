import UIKit

struct ExpenseReceiptParser {
    static let pattern = #"(?i)(?<![a-z])(?:grand\s*total|amount\s*due|total|合計|總計|总计|합계|gesamt|totale|importe|valor)\s*[:：]?\s*[A-Z$€£¥ ]*([0-9][0-9.,]*[.,][0-9]{2})"#
    static func parse(_ text:String) -> Int? {
        let regex = try! NSRegularExpression(pattern:pattern)
        let s = text as NSString
        guard let m = regex.matches(in:text,range:NSRange(location:0,length:s.length)).last else { return nil }
        return cents(s.substring(with:m.range(at:1)).replacingOccurrences(of:#"[.,](?=\d{3}[.,])"#,with:"",options:.regularExpression))
    }
}
struct LegacyCSV {
    static let aliases = [["property","propertyname","address","propertyaddress","building"],["unit","unitname","unitnumber","apartment","rentalunit"],["tenant","tenantname","lessee","renter"],["openingbalance","balance","amountdue","balancedue","outstanding"],["date","asof","balancedate","openingdate","openingbalancedate","startdate"],["rent","monthlyrent","rentamount","rentalamount"]]
    static func rows(_ raw:String) throws -> [[String]] {
        let text = raw.replacingOccurrences(of:"\r\n",with:"\n").replacingOccurrences(of:"\r",with:"\n")
        let sep:Character = text.prefix(while:{$0 != "\n"}).contains(";") ? ";" : ","
        var result = [[String]](), row = [String](), field = "", quoted = false
        var it = (text+"\n").makeIterator()
        while let ch = it.next() {
            if ch=="\"" {
                var probe = it
                if quoted && probe.next()=="\"" { field.append(ch); it = probe }
                else { quoted.toggle() }
            } else if !quoted && (ch==sep || ch=="\n") {
                row.append(field.trimmingCharacters(in:.whitespacesAndNewlines))
                field = ""
                if ch=="\n" {
                    if row.contains(where:{!$0.isEmpty}) { result.append(row) }
                    row = []
                }
            } else { field.append(ch) }
        }
        try requireValid(!quoted && result.count>1)
        return result
    }
    static func suggest(_ raw:[String]) -> [Int] {
        let header = raw.map{$0.lowercased().filter{$0.isLetter}}
        return aliases.map{ names in header.firstIndex{names.contains($0)} ?? -1 }
    }
    static func read(_ raw:String, _ book:Book, mapping:[Int]? = nil) throws -> [Rental] {
        let lines = try rows(raw)
        let columns = mapping ?? suggest(lines[0])
        try requireValid(columns.count==6 && columns[0]>=0 && columns[1]>=0)
        let chosen = columns.filter{$0>=0}
        try requireValid(Set(chosen).count==chosen.count)
        return try lines.dropFirst().map { row in
            func get(_ i:Int) -> String {
                let j = columns[i]
                guard row.indices.contains(j) else { return "" }
                return row[j]
            }
            func amount(_ i:Int) throws -> Int {
                let s = get(i).filter{"0123456789.,-".contains($0)}
                if get(i).isEmpty { return 0 }
                guard let n = cents(s.replacingOccurrences(of:#"[.,](?=\d{3}($|[.,]))"#,with:"",options:.regularExpression)) else { throw Invalid.data }
                return n
            }
            let balance = try amount(3)
            guard !get(0).isEmpty,!get(1).isEmpty, let d = book.readDate(get(4).isEmpty && balance==0 ? today:get(4)) else { throw Invalid.data }
            var r = Rental(property:get(0),unit:get(1),tenant:get(2),rent:try amount(5),owner:book.units.first{$0.property==get(0)}?.owner ?? 100,start:d)
            if balance>0 { r.charge(Charge(date:d,kind:"opening",amountCents:balance)) }
            if balance<0 { r.pay(-balance,d,"opening") }
            return r
        }
    }
}
extension Book {
    func csv() -> String {
        var rows = [["property","unit","tenant","record","id","date","kind","amount","chargeId","currency","deductible","recurring","note","lease","safety","cycle","ownerPercent","series"]]
        for r in units {
            let base = [r.property,r.unit,r.tenant]
            rows.append(base+["unit",r.id,r.start,"rent",decimal(r.rent),"",currency,"","","",r.lease,r.safety,r.cycle,String(r.owner)])
            for c in r.charges { rows.append(base+["charge",c.id,c.date,c.kind,decimal(c.amountCents),"",currency]) }
            for p in r.payments {
                rows.append(base+["payment",p.id,p.date,p.method,decimal(p.amountCents),"",currency])
                for x in p.allocations { rows.append(base+["allocation",p.id,p.date,p.method,decimal(x.amountCents),x.chargeId,currency]) }
                if p.credit>0 { rows.append(base+["credit",p.id,p.date,p.method,decimal(p.credit),"",currency]) }
            }
            for e in expenses where e.unitId==r.id {
                rows.append(base+["expense",e.id,e.date,e.category,decimal(e.amountCents),"",currency,String(e.deductible),String(e.recurring),e.note,"","","","",e.series])
            }
        }
        return csvText(rows)
    }
    func statement(_ r:Rental,_ t:(String)->String) -> [[String]] {
        var rows = [[t("statement"),r.title,r.tenant],[t("date"),t("charge"),t("amount"),t("due")]]
        var labels = [String:String]()
        for (i,c) in r.charges.enumerated() {
            let label = "#\(i+1) " + t(c.kind)
            labels[c.id] = label
            rows.append([date(c.date),label,money(c.amountCents),money(r.open(c))])
        }
        rows.append([t("date"),t("payment"),t("amount"),t("credit")])
        for p in r.payments {
            rows.append([date(p.date),t(p.method),money(p.amountCents),money(p.credit)])
            for x in p.allocations { rows.append(["→",labels[x.chargeId] ?? x.chargeId,money(x.amountCents)]) }
        }
        rows.append([t("credit"),money(r.credit),t("balance"),money(r.balance)])
        return rows
    }
    func annual(_ year:String,_ t:(String)->String,owners:Bool) -> [[String]] {
        var rows = [["IRS Schedule E",year,currency]]
        for property in Set(units.map(\.property)).sorted() {
            let group = units.filter{$0.property==property}
            let ids = Set(group.map(\.id)), share = group[0].owner
            let costs = expenses.filter{ids.contains($0.unitId) && $0.date.hasPrefix(year)}
            let income = group.flatMap(\.payments).filter{$0.date.hasPrefix(year) && $0.method != "opening"}.reduce(0){$0+$1.amountCents}
            rows.append([property,t("total")] + (owners ? ["\(share)%","\(100-share)%"] : []))
            func line(_ key:String,_ value:Int) {
                let part = split(value,share)
                rows.append([t(key),money(value)] + (owners ? [money(part),money(value-part)] : []))
            }
            line("income",income)
            var net = income
            for key in categories.dropLast() {
                let value = costs.filter{$0.deductible && ($0.category==key || (key=="other" && $0.category=="hoa"))}.reduce(0){$0+$1.amountCents}
                line(key,value)
                net -= value
            }
            line("nonTax",costs.filter{!$0.deductible}.reduce(0){$0+$1.amountCents})
            line("net",net)
            for e in costs.sorted(by:{$0.date<$1.date}) {
                rows.append([date(e.date),t(e.category),money(e.amountCents),e.deductible ? e.note : t("nonTax")+" "+e.note])
            }
        }
        return rows
    }
}
func csvText(_ rows:[[String]]) -> String {
    rows.map { row in row.map { cell in
        let guardPrefix = "=+-@\t\r".contains(cell.first ?? " ") && cents(cell)==nil ? "'" : ""
        return "\"" + guardPrefix + cell.replacingOccurrences(of:"\"",with:"\"\"") + "\""
    }.joined(separator:",") }.joined(separator:"\r\n")
}
func pdf(_ rows:[[String]]) -> Data {
    let bounds = CGRect(x:0,y:0,width:792,height:612)
    return UIGraphicsPDFRenderer(bounds:bounds).pdfData { ctx in
        var page = 0, y:CGFloat = 612
        let ink = UIColor(red:0.06,green:0.19,blue:0.14,alpha:1)
        let font = UIFont.systemFont(ofSize:11)
        for row in rows {
            let width = 728 / CGFloat(max(1,row.count))
            var lines = [[String]]()
            for cell in row {
                var col = [""]
                for ch in cell {
                    let last = col.count-1
                    if ch=="\n" || (col[last]+String(ch) as NSString).size(withAttributes:[.font:font]).width>width-10 { col.append("") }
                    if ch != "\n" { col[col.count-1].append(ch) }
                }
                lines.append(col)
            }
            for i in 0..<(lines.map(\.count).max() ?? 1) {
                if y>560 {
                    ctx.beginPage()
                    page += 1
                    ("RentLedger   /   " + (rows.first?.first ?? "") + "     ·     \(page)" as NSString).draw(at:CGPoint(x:32,y:24),withAttributes:[.font:UIFont.boldSystemFont(ofSize:17),.foregroundColor:ink])
                    y = 62
                }
                for (j,col) in lines.enumerated() where i<col.count {
                    (col[i] as NSString).draw(at:CGPoint(x:32+CGFloat(j)*width,y:y),withAttributes:[.font:font,.foregroundColor:ink])
                }
                y += 16
            }
            y += 5
            ctx.cgContext.setFillColor(ink.withAlphaComponent(0.16).cgColor)
            ctx.cgContext.fill(CGRect(x:32,y:y-3,width:728,height:0.5))
        }
    }
}
