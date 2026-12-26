import Foundation
import PDFKit
import Vision
import VisionKit
import SwiftUI
import Compression
import UniformTypeIdentifiers

enum ImportFailure: Error { case invalid }
enum DocumentImporter {
    static let types = ["pdf","epub","txt","md","markdown","docx"].compactMap { UTType(filenameExtension:$0) }
    static func make(_ name: String, _ format: String, _ lines: [Line]) throws -> Document {
        guard lines.contains(where:{ !$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else {
            throw ImportFailure.invalid
        }
        return Document(title:name,format:format,blocks:DocumentLayoutParser.parse(lines))
    }
    static func scan(_ images: [CGImage], title: String) throws -> Document {
        var lines = [Line]()
        for (i,image) in images.enumerated() { lines += try ocr(image,i+1) }
        return try make(title,"OCR",lines)
    }
    static func ocr(_ image: CGImage, _ page: Int) throws -> [Line] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage:image,options:[:]).perform([request])
        return (request.results ?? []).compactMap { item in
            guard let text = item.topCandidates(1).first?.string else { return nil }
            let box = item.boundingBox
            return Line(page,text,box.minX,1-box.midY,box.width)
        }
    }
    // PDFKit sometimes returns both columns as one line when their baselines align.
    // Split only at large gaps between actual glyphs, preserving selected whitespace.
    private static func fragments(_ selection: PDFSelection, on page: PDFPage,
                                  bounds rect: CGRect, number: Int) -> [Line] {
        guard let text = selection.string, !text.isEmpty else { return [] }
        let box = selection.bounds(for:page)
        func line(_ value: String,_ b: CGRect) -> Line {
            Line(number,value,(b.minX-rect.minX)/rect.width,(rect.maxY-b.midY)/rect.height,b.width/rect.width)
        }
        let fallback = [line(text,box)]
        guard box.width > rect.width*0.58, selection.numberOfTextRanges(on:page) == 1 else { return fallback }
        let range = selection.range(at:0,on:page)
        let ns = text as NSString
        guard range.location != NSNotFound, range.length == ns.length, NSMaxRange(range) <= page.numberOfCharacters else {
            return fallback
        }
        var result = [Line]()
        var start = 0, running = CGRect.null
        for offset in 0..<range.length {
            if let scalar = UnicodeScalar(ns.character(at:offset)), CharacterSet.whitespacesAndNewlines.contains(scalar) { continue }
            let glyph = page.characterBounds(at:range.location+offset)
            guard !glyph.isEmpty && !glyph.isInfinite else { continue }
            if !running.isNull && glyph.minX-running.maxX > max(rect.width*0.035,box.height*1.4) {
                result.append(line(ns.substring(with:NSRange(location:start,length:offset-start)),running))
                start = offset
                running = .null
            }
            running = running.union(glyph)
        }
        guard !result.isEmpty else { return fallback }
        result.append(line(ns.substring(from:start),running))
        return result
    }
    static func read(_ url: URL) throws -> Document {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let title = url.deletingPathExtension().lastPathComponent
        let ext = url.pathExtension.lowercased()
        if ext == "pdf" {
            guard let pdf = PDFDocument(url:url), !pdf.isLocked else { throw ImportFailure.invalid }
            var lines = [Line](), scanned = false
            for i in 0..<pdf.pageCount {
                guard let page = pdf.page(at:i) else { throw ImportFailure.invalid }
                let rect = page.bounds(for:.cropBox)
                guard rect.width > 0, rect.height > 0 else { throw ImportFailure.invalid }
                let selections = page.selection(for:rect)?.selectionsByLine() ?? []
                let pageLines = selections.flatMap { part in
                    fragments(part,on:page,bounds:rect,number:i+1)
                }
                if pageLines.reduce(0, { $0+$1.text.count }) < 20 {
                    let size = rect.size.applying(CGAffineTransform(scaleX:1800/max(rect.width,rect.height), y:1800/max(rect.width,rect.height)))
                    guard let image = page.thumbnail(of:size,for:.cropBox).cgImage else { throw ImportFailure.invalid }
                    let recognized = try ocr(image,i+1)
                    lines += recognized.isEmpty ? pageLines : recognized
                    scanned = true
                } else { lines += pageLines }
            }
            return try make(title,scanned ? "OCR" : "PDF",lines)
        }
        let data = try Data(contentsOf:url,options:.mappedIfSafe)
        if ext == "epub" || ext == "docx" {
            let book = try BookArchive(data)
            return try make(title,ext.uppercased(),book.chapters(docx:ext == "docx"))
        }
        guard let text = String(data:data,encoding:.utf8) ?? String(data:data,encoding:.utf16) else { throw ImportFailure.invalid }
        return try make(title,"TXT",paragraphs(text,1))
    }
    static func paragraphs(_ text: String,_ page: Int) -> [Line] {
        text.components(separatedBy:"\n\n").filter { !$0.isEmpty }.map { Line(page,$0) }
    }
}

// Read only requested spine entries. Never extract archive paths to disk.
private final class BookArchive {
    let data: Data
    var index = [String:Int]()
    var budget = 64 << 20
    init(_ data: Data) throws {
        self.data = data
        guard data.count >= 22,
              let end = data.range(of:Data([80,75,5,6]),options:.backwards,in:max(0,data.count-65557)..<data.count)?.lowerBound
        else { throw ImportFailure.invalid }
        var p = try number(end+16,4)
        let count = try number(end+10)
        for _ in 0..<count {
            guard try number(p,4) == 0x02014b50 else { throw ImportFailure.invalid }
            let n = try number(p+28)
            guard p+46+n <= data.count else { throw ImportFailure.invalid }
            index[String(decoding:data[(p+46)..<(p+46+n)],as:UTF8.self)] = p
            p += try 46+n+number(p+30)+number(p+32)
        }
    }
    func number(_ offset: Int,_ size: Int = 2) throws -> Int {
        guard offset >= 0, offset+size <= data.count else { throw ImportFailure.invalid }
        var value = 0
        for j in 0..<size { value |= Int(data[offset+j]) << (8*j) }
        return value
    }
    func read(_ key: String) throws -> Data {
        guard let p = index[key], try number(p+8) & 1 == 0 else { throw ImportFailure.invalid }
        let packed = try number(p+20,4), size = try number(p+24,4), local = try number(p+42,4)
        let start = try local+30+number(local+26)+number(local+28)
        guard start+packed <= data.count, size > 0, size <= budget, packed > 0 else { throw ImportFailure.invalid }
        budget -= size
        let method = try number(p+10)
        if method == 0 && packed == size { return data.subdata(in:start..<(start+size)) }
        guard method == 8 else { throw ImportFailure.invalid }
        var out = Data(count:size)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) in
            data.withUnsafeBytes { (src: UnsafeRawBufferPointer) in
                compression_decode_buffer(dst.bindMemory(to:UInt8.self).baseAddress!,size,
                    src.bindMemory(to:UInt8.self).baseAddress!+start,packed,nil,COMPRESSION_ZLIB)
            }
        }
        guard written == size else { throw ImportFailure.invalid }
        return out
    }
    func chapters(docx: Bool) throws -> [Line] {
        if docx { return try DocumentImporter.paragraphs(Markup(read("word/document.xml")).text,1) }
        guard let path = try Markup(read("META-INF/container.xml")).root else { throw ImportFailure.invalid }
        let opf = try Markup(read(path))
        var lines = [Line]()
        for (i,id) in opf.spine.enumerated() {
            guard let href = opf.items[id]?.components(separatedBy:"#").first?.removingPercentEncoding else { throw ImportFailure.invalid }
            let file = URL(fileURLWithPath:"/"+path).deletingLastPathComponent().appendingPathComponent(href).standardizedFileURL
            let body = try Markup(read(String(file.path.dropFirst())))
            lines += DocumentImporter.paragraphs(body.text,i+1)
        }
        return lines
    }
}
private final class Markup: NSObject, XMLParserDelegate {
    var root: String?, items = [String:String](), spine = [String](), text = ""
    var ignored = 0
    init(_ data: Data) throws {
        super.init()
        let xml = XMLParser(data:data)
        xml.shouldResolveExternalEntities = false
        xml.delegate = self
        guard xml.parse() else { throw ImportFailure.invalid }
    }
    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes a: [String:String]) {
        switch elementName.components(separatedBy:":").last ?? "" {
        case "rootfile": root = a["full-path"]
        case "item": if let id = a["id"] { items[id] = a["href"] }
        case "itemref": if let id = a["idref"] { spine.append(id) }
        case "head","style","script": ignored += 1
        case "br": text += "\n"
        default: break
        }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if ignored == 0 { text += string } }
    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        switch elementName.components(separatedBy:":").last ?? "" {
        case "head","style","script": ignored -= 1
        case "p","h1","h2","h3","li": text += "\n\n"
        default: break
        }
    }
}
struct CameraScan: UIViewControllerRepresentable {
    let finish: @MainActor ([CGImage]) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}
    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let completion: @MainActor ([CGImage]) -> Void
        init(_ finish: @escaping @MainActor ([CGImage]) -> Void) { completion = finish }
        private func finish(_ images: [CGImage]) {
            Task { @MainActor [completion] in completion(images) }
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { finish([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { finish([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            finish((0..<scan.pageCount).compactMap { scan.imageOfPage(at:$0).cgImage })
        }
    }
}
