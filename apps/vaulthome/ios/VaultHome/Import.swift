import Foundation

struct ReceiptOCRParser {
    let merchant, amount, date, serial: String
    static let sample = """
Northstar Camera
2026-03-17
S/N: XQ-3481-BC
Subtotal 1150.00
Grand Total USD 1,249.95
"""
    static func parse(_ text: String) -> Self {
        func capture(_ pattern: String) -> String? {
            guard let m = try? NSRegularExpression(pattern:pattern).firstMatch(in:text, range:NSRange(text.startIndex...,in:text)),
                  let r = Range(m.range(at:1),in:text) else { return nil }
            return String(text[r]).trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let first = text.components(separatedBy:.newlines).map { $0.trimmingCharacters(in:.whitespaces) }.first { !$0.isEmpty } ?? ""
        return Self(merchant: capture(#"(?im)^\s*(?:merchant|store|vendor)\s*[:#-]\s*([^\r\n]+)"#) ?? first,
                    amount: capture(#"(?im)^\s*(?:grand\s+total|total(?:\s+due)?|amount\s*(?:paid|due)?|balance\s+due)\b[^\d\r\n]*([0-9]+(?:,[0-9]{3})*(?:[.,][0-9]{1,2})?)"#) ?? "",
                    date: capture(#"(?i)\b([0-9]{4}[-/.][0-9]{1,2}[-/.][0-9]{1,2}|[0-9]{1,2}[-/.][0-9]{1,2}[-/.][0-9]{2,4})\b"#) ?? "",
                    serial: capture(#"(?i)\b(?:serial(?:[ \t]*(?:number|no\.?))?|s/?n)\b[ \t.:#-]*([A-Z0-9][A-Z0-9_./-]{2,})"#) ?? "")
    }
}

struct CSV {
    static let fields = ["name","room","box","qty","price","serial","warranty","notes","purchase","merchant"]
    static let aliases = ["name|item|item name|product|title","room|folder|folder/room|room/folder|folder name|location","box|bin|box/bin|bin/box|container","qty|quantity|count","price|value|price/value|replacement value|unit price|cost","serial|serial number|serial #|s/n","warranty|warranty date|warranty expiry","notes|note|description","purchase|purchase date|purchased","merchant|store"]
    let headers: [String]
    let rows: [[String]]
    var mapping: [Int]
    init(_ text: String) throws {
        var records = [[String]](), row = [String](), field = ""
        var quoted = false, closed = false
        func finish() {
            row.append(field)
            if row.contains(where:{ !$0.isEmpty }) { records.append(row) }
            row = []; field = ""; closed = false
        }
        for c in text.drop(while: { $0 == "\u{FEFF}" }) {
            if quoted {
                if c == "\"" { quoted = false; closed = true } else { field.append(c) }
            } else if c == "\"" {
                guard closed || field.isEmpty else { throw VaultError.invalid }
                if closed { field.append(c) }
                quoted = true; closed = false
            } else if c == "," {
                row.append(field); field = ""; closed = false
            } else if c.isNewline { finish() }
            else if closed { throw VaultError.invalid }
            else { field.append(c) }
        }
        guard !quoted else { throw VaultError.invalid }
        finish()
        guard records.count > 1 else { throw VaultError.invalid }
        let h = records[0]
        headers = h; rows = Array(records.dropFirst())
        mapping = Self.aliases.map { aliases in
            let names = aliases.components(separatedBy:"|")
            return h.firstIndex { names.contains($0.lowercased().trimmingCharacters(in:.whitespaces)) } ?? -1
        }
    }
    func applying(to original: Home, room fallbackRoom: String, box fallbackBox: String) throws -> Home {
        var home = original
        for row in rows {
            func get(_ i: Int, _ fallback: String = "") -> String {
                guard row.indices.contains(mapping[i]) else { return fallback }
                let s = row[mapping[i]].trimmingCharacters(in:.whitespacesAndNewlines)
                return s.isEmpty ? fallback : s
            }
            let rn = get(1,fallbackRoom), bn = get(2,fallbackBox)
            let room = home.rooms.first { $0.name == rn } ?? Room(name:rn)
            if !home.rooms.contains(room) { home.rooms.append(room) }
            let bin = home.boxes.first { $0.room == room.id && $0.name == bn } ?? Bin(room:room.id,name:bn)
            if !home.boxes.contains(bin) { home.boxes.append(bin) }
            guard !get(0).isEmpty, let qty = Int(get(3,"1")) else { throw VaultError.invalid }
            home.items.append(Item(box:bin.id,name:get(0),cents:try parsePrice(get(4)),qty:qty,
                                   serial:get(5),purchase:get(8),warranty:get(6),notes:get(7),merchant:get(9)))
        }
        return try home.checked()
    }
    static func export(_ home: Home) -> Data {
        var lines = ["Name,Room,Box,Qty,Price,Serial,Warranty,Notes,Purchase Date,Merchant"]
        for item in home.items {
            let box = home.boxes.first { $0.id == item.box }
            let room = home.rooms.first { $0.id == box?.room }
            let row = [item.name,room?.name ?? "",box?.name ?? "",String(item.qty),item.price,item.serial,item.warranty,item.notes,item.purchase,item.merchant]
            lines.append(row.map { "\"" + $0.replacingOccurrences(of:"\"",with:"\"\"") + "\"" }.joined(separator:","))
        }
        return Data(("\u{FEFF}" + lines.joined(separator:"\r\n")).utf8)
    }
}
