import Foundation

// Coordinates normalized to a top-left origin, including OCR input.
struct Line: Codable {
    let page: Int
    let text: String
    let x, y, width: Double
    init(_ page: Int, _ text: String, _ x: Double = 0.05, _ y: Double = 0.5, _ width: Double = 0.9) {
        self.page = page; self.text = text; self.x = x; self.y = y; self.width = width
    }
}
enum SkipReason: String, Codable { case header, footer, pageNumber, citation, manual }
struct Filters: Codable, Equatable {
    var margins = true, numbers = true, citations = true
    static let off = Filters(margins: false, numbers: false, citations: false)
    func skips(_ reason: SkipReason?) -> Bool {
        switch reason {
        case .header, .footer: return margins
        case .pageNumber: return numbers
        case .citation: return citations
        default: return false
        }
    }
}
struct Block: Codable {
    let page, column: Int
    let original: String
    let detected: SkipReason?
    var skipReason: SkipReason?
    var isSkipped = false
    var overrideSkip: Bool?
    var text: String {
        guard original.contains("-"), original.contains("\n") else { return original }
        return original.replacingOccurrences(of: #"(?<=\p{L})-\s*\n\s*(?=\p{L})"#, with: "", options: .regularExpression)
    }
    var sentences: [NSRange] {
        let s = text
        return DocumentLayoutParser.sentences.matches(in: s, range: NSRange(s.startIndex..., in: s)).map(\.range)
    }
    mutating func apply(_ filters: Filters) {
        isSkipped = overrideSkip ?? filters.skips(detected)
        skipReason = isSkipped ? (overrideSkip == true ? .manual : detected) : nil
    }
}
enum DocumentLayoutParser {
    static let sentences = try! NSRegularExpression(pattern: #"[^.!?。！？]+[.!?。！？]*|[.!?。！？]+"#)
    private static let citation = try! NSRegularExpression(pattern: #"\[\s*\d+(?:\s*,\s*\d+)*\s*\]|\([\p{L}][^()\n]{0,70},\s*\d{4}[a-z]?\)"#)
    private static func band(_ l: Line) -> String? {
        guard l.y <= 0.1 || l.y >= 0.9 else { return nil }
        return (l.y <= 0.1 ? "h" : "f") + l.text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
    static func gutter(_ lines: [Line]) -> Double? {
        let body = lines.filter { band($0) == nil && $0.width < 0.64 }
        var bins = [Int](repeating: 0, count: 100)
        for l in body {
            for i in bins.indices where Double(i)/100 >= l.x && Double(i)/100 <= l.x+l.width { bins[i] += 1 }
        }
        guard let i = (32...68).filter({ bins[$0] == 0 }).min(by: { abs($0-50) < abs($1-50) }) else { return nil }
        let split = Double(i)/100
        return body.contains { $0.x+$0.width <= split } && body.contains { $0.x >= split } ? split : nil
    }
    static func parse(_ input: [Line], filters: Filters = Filters()) -> [Block] {
        let pages = Dictionary(grouping: input, by: \.page)
        var frequency = [String:Int]()
        for page in pages.values {
            for key in Set(page.compactMap(band)) { frequency[key, default: 0] += 1 }
        }
        var result = [Block]()
        for page in pages.keys.sorted() {
            let lines = pages[page]!
            let split = gutter(lines)
            func column(_ l: Line) -> Int {
                guard let split, band(l) == nil else { return 0 }
                if l.x < split && l.x+l.width > split { return 0 }
                return l.x < split ? 1 : 2
            }
            func rank(_ l: Line) -> Int { l.y >= 0.9 ? 3 : column(l) }
            let ordered = lines.sorted {
                (rank($0), $0.y, $0.x) < (rank($1), $1.y, $1.x)
            }
            var i = 0
            while i < ordered.count {
                let l = ordered[i], col = column(l)
                var raw = l.text
                i += 1
                var reason: SkipReason?
                if raw.range(of: #"(?i)^\s*(?:page\s+)?\d+\s*$"#, options: .regularExpression) != nil {
                    reason = .pageNumber
                } else if let key = band(l), let count = frequency[key], count >= 2, count*5 >= pages.count*2 {
                    reason = l.y <= 0.1 ? .header : .footer
                }
                while reason == nil && raw.trimmingCharacters(in: .whitespaces).hasSuffix("-") && i < ordered.count &&
                        column(ordered[i]) == col && band(ordered[i]) == nil {
                    raw += "\n" + ordered[i].text; i += 1
                }
                func emit(_ value: String, _ why: SkipReason?) {
                    guard !value.isEmpty else { return }
                    var b = Block(page: page, column: col, original: value, detected: why)
                    b.apply(filters); result.append(b)
                }
                if let reason { emit(raw, reason); continue }
                let ns = raw as NSString
                var start = 0
                for match in citation.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
                    emit(ns.substring(with: NSRange(location: start, length: match.range.location-start)), nil)
                    emit(ns.substring(with: match.range), .citation)
                    start = NSMaxRange(match.range)
                }
                emit(ns.substring(from: start), nil)
            }
        }
        return result
    }
}
