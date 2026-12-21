import Foundation

// A single STORED entry keeps both platforms interoperable without a ZIP dependency.
// Never extract file paths. Verify the outer CRC and inner SHA-256 before restoring.
enum PortableZIP {
    static let name = Data("VaultHome.vhbackup".utf8)
    static let table: [UInt32] = (0..<256).map { i in
        var x = UInt32(i)
        for _ in 0..<8 { x = (x >> 1) ^ ((x & 1) == 0 ? 0 : 0xEDB88320) }
        return x
    }
    static func crc(_ data:Data) -> UInt32 {
        ~data.reduce(UInt32.max) { ($0 >> 8) ^ table[Int(($0 ^ UInt32($1)) & 255)] }
    }
    static func export(_ home:Home) throws -> Data {
        let body = try Backup.export(home)
        guard body.count < Int(UInt32.max)-256 else { throw VaultError.invalid }
        var data = Data()
        func put(_ n:Int,_ width:Int = 2) {
            for i in 0..<width { data.append(UInt8(truncatingIfNeeded:n >> (8*i))) }
        }
        let checksum = Int(crc(body))
        func header() {
            put(20); put(0x800); put(0); put(0); put(33)
            put(checksum,4); put(body.count,4); put(body.count,4); put(name.count); put(0)
        }
        put(0x04034b50,4); header(); data.append(name); data.append(body)
        let start = data.count
        put(0x02014b50,4); put(20); header()
        put(0); put(0); put(0); put(0,4); put(0,4); data.append(name)
        let length = data.count-start
        put(0x06054b50,4); put(0); put(0); put(1); put(1); put(length,4); put(start,4); put(0)
        return data
    }
    static func restore(_ data:Data) throws -> Home {
        if !data.starts(with:[0x50,0x4b,3,4]) { return try Backup.restore(data) }
        func get(_ i:Int,_ width:Int=2) -> Int {
            (0..<width).reduce(0) { $0 | (Int(data[i+$1]) << (8*$1)) }
        }
        guard data.count >= 30+name.count, get(8) == 0, get(26) == name.count,
              data[30..<(30+name.count)] == name else { throw VaultError.invalid }
        let offset = 30+name.count+get(28), end = offset+get(18,4)
        guard end+46+name.count+22 <= data.count, get(end,4) == 0x02014b50,
              get(data.count-22,4) == 0x06054b50, get(data.count-12) == 1 else { throw VaultError.invalid }
        let body = data.subdata(in:offset..<end)
        guard Int(crc(body)) == get(14,4) else { throw VaultError.invalid }
        return try Backup.restore(body)
    }
}
