import Foundation
import CryptoKit

let currencies = ["USD","EUR","GBP","CAD","AUD","JPY","CNY"]
enum VaultError: Error { case invalid, limit }
struct Room: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
}
struct Bin: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var room: String
    var name: String
    var code: String { "VaultHome:" + id }
}
struct Item: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var box: String
    var name: String
    var cents: Int64 = 0
    var qty = 1
    var serial = "", purchase = "", warranty = "", notes = "", photo = "", merchant = ""
    var value: Int64 { cents * Int64(qty) }
    var price: String { NSDecimalNumber(value: cents).dividing(by: 100).stringValue }
    func matches(_ q: String) -> Bool {
        [name,serial,purchase,warranty,notes,merchant].contains { $0.localizedCaseInsensitiveContains(q) }
    }
}
func parsePrice(_ input: String) throws -> Int64 {
    var s = input.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return 0 }
    s = s.replacingOccurrences(of: #"^(?:[A-Za-z]{3}|[$€£¥])\s*"#, with: "", options: .regularExpression)
    if s.range(of: #"^[0-9]+,[0-9]{1,2}$"#, options: .regularExpression) != nil {
        s = s.replacingOccurrences(of: ",", with: ".")
    }
    guard s.range(of: #"^[0-9]+(?:,[0-9]{3})*(?:\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
          let number = Decimal(string: s.replacingOccurrences(of: ",", with: ""), locale: Locale(identifier:"en_US_POSIX")),
          number <= 9999999999 else { throw VaultError.invalid }
    return NSDecimalNumber(decimal: number * 100).int64Value
}
struct Home: Codable, Equatable {
    var rooms: [Room] = []
    var boxes: [Bin] = []
    var items: [Item] = []
    var currency = "USD"
    static func demo(_ photo: (String) -> String = { _ in "" }) -> Home {
        Home(rooms: [Room(id:"room1",name:"Living Room"),Room(id:"room2",name:"Garage")],
             boxes: [Bin(id:"bin1",room:"room1",name:"Electronics Bin #1"),Bin(id:"bin2",room:"room2",name:"Power Tools Tote")],
             items: [
            Item(id: "demo-0", box: "bin1", name: "Sony α7 IV", cents: 250000, serial: "ILCE7M4-836201", purchase: "2025-03-15", warranty: "2027-03-15", notes: "Mirrorless camera", photo: photo("camera")),
            Item(id: "demo-1", box: "bin1", name: "AirPods Max", cents: 54000, serial: "H0YQ82KWP3", purchase: "2025-09-07", warranty: "2026-09-07", notes: "Headphones", photo: photo("headset")),
            Item(id: "demo-2", box: "bin1", name: "MacBook Air 13″", cents: 95000, serial: "C02X8MKQ7J", purchase: "2025-12-10", warranty: "2028-12-10", notes: "Laptop", photo: photo("laptop")),
            Item(id: "demo-3", box: "bin2", name: "DeWalt DWS780", cents: 65000, serial: "DW780-98752", purchase: "2024-06-21", warranty: "2027-06-21", notes: "12″ sliding miter saw", photo: ""),
            Item(id: "demo-4", box: "bin2", name: "Milwaukee M18 Fuel", cents: 90000, serial: "M18-655447", purchase: "2025-01-04", warranty: "2030-01-04", notes: "Hammer drill and impact kit", photo: ""),
            Item(id: "demo-5", box: "bin2", name: "Makita XGT", cents: 70000, serial: "GT001-48211", purchase: "2026-02-18", warranty: "2029-02-18", notes: "Cordless circular saw kit", photo: "")
        ])
    }
    mutating func clearDemo() {
        items.removeAll { $0.id.hasPrefix("demo-") }
        let used = Set(items.map(\.box))
        boxes.removeAll { ["bin1","bin2"].contains($0.id) && !used.contains($0.id) }
        let occupied = Set(boxes.map(\.room))
        rooms.removeAll { ["room1","room2"].contains($0.id) && !occupied.contains($0.id) }
    }
    var total: Int64 { items.reduce(0) { $0 + $1.value } }
    func subtotal(_ room: String) -> Int64 {
        let ids = Set(boxes.filter { $0.room == room }.map(\.id))
        return items.filter { ids.contains($0.box) }.reduce(0) { $0 + $1.value }
    }
    func money(_ amount: Int64) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier:"en_US")
        f.numberStyle = .currency
        f.currencyCode = currency
        f.minimumFractionDigits = amount % 100 == 0 ? 0 : 2
        f.maximumFractionDigits = 2
        return f.string(from: NSDecimalNumber(value:amount).dividing(by:100)) ?? currency
    }
    // Children reference only their bin. One parent change moves them all.
    mutating func move(_ box: String, to room: String) {
        if let i = boxes.firstIndex(where: { $0.id == box }), rooms.contains(where: { $0.id == room }) {
            boxes[i].room = room
        }
    }
    func checked() throws -> Home {
        let r = Set(rooms.map(\.id)), b = Set(boxes.map(\.id))
        guard currencies.contains(currency), r.count == rooms.count, b.count == boxes.count,
              Set(items.map(\.id)).count == items.count,
              rooms.allSatisfy({ !$0.name.isEmpty && !$0.id.isEmpty }),
              boxes.allSatisfy({ r.contains($0.room) && !$0.name.isEmpty && !$0.id.isEmpty && $0.id.utf8.count <= 64 }) else { throw VaultError.invalid }
        var sum: Int64 = 0
        for item in items {
            guard b.contains(item.box), !item.name.isEmpty, !item.id.isEmpty,
                  (1...999999).contains(item.qty), (0...999999999900).contains(item.cents),
                  item.photo.isEmpty || Data(base64Encoded:item.photo) != nil,
                  sum <= Int64.max - item.value else { throw VaultError.invalid }
            sum += item.value
        }
        return self
    }
    func permitted(from count: Int, pro: Bool) throws -> Home {
        if !pro && items.count > max(30,count) { throw VaultError.limit }
        return try checked()
    }
}
struct Backup: Codable {
    struct Manifest: Codable { let version: Int; let sha256: String }
    let manifest: Manifest
    let inventory: String
    static func digest(_ data: Data) -> String {
        SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
    }
    static func export(_ home: Home) throws -> Data {
        let data = try JSONEncoder().encode(home.checked())
        return try JSONEncoder().encode(Backup(manifest: Manifest(version:1,sha256:digest(data)), inventory:String(decoding:data,as:UTF8.self)))
    }
    static func restore(_ data: Data) throws -> Home {
        let archive = try JSONDecoder().decode(Backup.self,from:data)
        let payload = Data(archive.inventory.utf8)
        guard archive.manifest.version == 1, digest(payload) == archive.manifest.sha256 else { throw VaultError.invalid }
        return try JSONDecoder().decode(Home.self,from:payload).checked()
    }
}
