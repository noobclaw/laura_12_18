import Foundation

enum SrtVttCodec {
    static func timestamp(_ ms: Int, vtt: Bool) -> String {
        String(format: "%02d:%02d:%02d%@%03d", ms/3600000, ms/60000%60, ms/1000%60, vtt ? "." : ",", ms%1000)
    }
    static func serialize(_ cues: [CaptionCue], vtt: Bool) -> String {
        (vtt ? "WEBVTT\n\n" : "") + cues.enumerated().map { i, c in
            let body = vtt ? c.text.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;") : c.text
            return "\(i+1)\n\(timestamp(c.startMs, vtt: vtt)) --> \(timestamp(c.endMs, vtt: vtt))\n\(body)\n"
        }.joined(separator: "\n")
    }
    static func parse(_ input: String) throws -> [CaptionCue] {
        let source = input.trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}"))
            .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: #"\n[ \t]*\n+"#, with: "\n\n", options: .regularExpression)
        let vtt = source.hasPrefix("WEBVTT")
        func time(_ s: String) throws -> Int {
            let pattern = vtt ? #"^(?:[0-9]{2,6}:)?[0-5][0-9]:[0-5][0-9]\.[0-9]{3}$"# :
                #"^[0-9]{2,6}:[0-5][0-9]:[0-5][0-9],[0-9]{3}$"#
            guard s.range(of: pattern, options: .regularExpression) != nil else { throw StudioError.invalid }
            let n = s.components(separatedBy: CharacterSet(charactersIn: ":.,")).compactMap(Int.init)
            return n.dropLast().reduce(0) { $0 * 60 + $1 } * 1000 + (n.last ?? 0)
        }
        var result: [CaptionCue] = []
        for (index, block) in source.components(separatedBy: "\n\n").enumerated() {
            let lines = block.split(separator: "\n").map(String.init)
            guard let first = lines.first else { continue }
            if vtt && (index == 0 || first.hasPrefix("NOTE") || ["STYLE","REGION"].contains(first)) { continue }
            let i = first.contains("-->") ? 0 : 1
            guard lines.count > i+1, vtt || (i == 1 && Int(first) != nil) else { throw StudioError.invalid }
            let fields = lines[i].split(whereSeparator: \.isWhitespace).map(String.init)
            guard fields.count >= 3, fields[1] == "-->" else { throw StudioError.invalid }
            let a = try time(fields[0]), b = try time(fields[2])
            guard a >= (result.last?.endMs ?? 0) else { throw StudioError.invalid }
            var body = lines.dropFirst(i+1).joined(separator: "\n")
            if vtt {
                body = body.replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
                    .replacingOccurrences(of: "&amp;", with: "&")
            }
            result.append(CaptionCue(words: try WordLockedTimelineEngine.distribute(body, from: a, to: b)))
        }
        guard !result.isEmpty else { throw StudioError.invalid }
        return result
    }
}
