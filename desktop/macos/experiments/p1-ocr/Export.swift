import AppKit
import PDFKit

// A separate executable. No reference annotations are opened during export.
@main struct Export {
    struct Token: Encodable {
        let text: String
        let start, end: Int
        let box: [CGFloat]
    }

    struct Input: Encodable {
        let digest, text: String
        let tokens: [Token]
        let regions: [[CGFloat]]
    }

    struct Baseline: Encodable {
        let digest: String
        let math: [String]
        let grids: [[[Token?]]]
    }

    @MainActor static func main() async throws {
        _ = NSApplication.shared
        let fm = FileManager.default
        let base = URL(fileURLWithPath: ".build/930")
        let natural = CommandLine.arguments.contains("--natural")
        let blind = CommandLine.arguments.contains("--math-blind")
        let nativeWords = CommandLine.arguments.contains("--native-words")
        guard !nativeWords || natural else { throw LocalError("Native verification is a separate natural-table control") }
        guard !(natural && blind) else { throw LocalError("Choose one evaluation cohort") }
        let selected = Set(CommandLine.arguments.filter { $0.hasSuffix(".pdf") })
        if natural && selected.isEmpty { throw LocalError("Specify natural table PDFs") }
        let groups = blind ? ["math-blind"] : natural ? ["natural"] : ["tables", "old_scans_math", "arxiv_math"]
        for group in groups {
            let folder = base.appendingPathComponent("independent/\(group)")
            let output = base.appendingPathComponent(nativeWords ? "p1-eval/native-words" : "p1-eval/input/\(group)")
            try fm.createDirectory(at: output, withIntermediateDirectories: true)
            let files = try fm.contentsOfDirectory(atPath: folder.path).sorted()
            if natural && !selected.isSubset(of: files) { throw LocalError("Missing natural table PDF") }
            for name in files where name.hasSuffix(".pdf") {
                if natural && !selected.contains(name) { continue }
                let url = folder.appendingPathComponent(name)
                let path = output.appendingPathComponent(name)
                if CommandLine.arguments.contains("--only-new"),
                   fm.fileExists(atPath:path.appendingPathExtension("json").path) { continue }
                guard let doc = PDFDocument(url: url), doc.pageCount == 1,
                      let page = doc.page(at: 0) else { throw LocalError("Invalid PDF: \(name)") }
                if nativeWords {
                    guard page.rotation == 0, let text = page.string, !text.isEmpty else {
                        throw LocalError("No native word stream: \(name)")
                    }
                    let frame = page.bounds(for:.cropBox)
                    let size = try NSBitmapImageRep(data:Data(contentsOf:base.appendingPathComponent(
                        "p1-eval/input/natural/\(name).png")))
                    guard let size else { throw LocalError("Missing original raster") }
                    let sx = CGFloat(size.pixelsWide)/frame.width, sy = CGFloat(size.pixelsHigh)/frame.height
                    let words = TableGeometry.tokens(page,text:text,ocr:nil).map { word in
                        Token(text:word.text,start:word.start,end:word.end,box:[
                            (word.rect.minX-frame.minX)*sx,(frame.maxY-word.rect.maxY)*sy,
                            (word.rect.maxX-frame.minX)*sx,(frame.maxY-word.rect.minY)*sy])
                    }
                    let input = Input(digest:try Maintenance.hash(url),text:text,tokens:words,regions:[])
                    try JSONEncoder().encode(input).write(to:path.appendingPathExtension("json"),options:.atomic)
                    continue
                }
                let hints = await TableGeometry.hints(page, forceOCR: true)
                try autoreleasepool {
                    let digest = try Maintenance.hash(url)
                    var section = "Body"
                    let sheet = try PaperPage.read(page, number: 0, digest: digest, section: &section,
                                                   forceOCR: true, hints: hints)
                    guard let raw = sheet.ocrText as NSString? else { throw LocalError("No OCR: \(name)") }
                    let frame = page.bounds(for: .cropBox)
                    let factor = 2600 / max(1, frame.width, frame.height)
                    let size = CGSize(width: frame.width * factor, height: frame.height * factor)
                    let image = page.thumbnail(of: size, for: .cropBox)
                    guard let pixels = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                          let png = NSBitmapImageRep(cgImage: pixels).representation(using: .png, properties: [:])
                    else { throw LocalError("Cannot render \(name)") }
                    func box(_ rect: CGRect) -> [CGFloat] {
                        let sx = CGFloat(pixels.width) / frame.width, sy = CGFloat(pixels.height) / frame.height
                        return [(rect.minX-frame.minX)*sx, (frame.maxY-rect.maxY)*sy,
                                (rect.maxX-frame.minX)*sx, (frame.maxY-rect.minY)*sy]
                    }
                    func token(_ span: PaperSpan) throws -> Token {
                        guard span.start >= 0, span.end <= raw.length, !span.rect.isEmpty,
                              raw.substring(with: span.range).utf16.elementsEqual(span.text.utf16)
                        else { throw LocalError("Invalid OCR evidence: \(name)") }
                        return Token(text: span.text, start: span.start, end: span.end, box: box(span.rect))
                    }
                    var words: [Token] = []
                    if group == "tables" || natural {
                        let scan = try Research.scan(page)
                        guard scan.text.utf16.elementsEqual((raw as String).utf16)
                        else { throw LocalError("OCR changed: \(name)") }
                        words = try scan.tokens.map(token)
                    }
                    let equations = sheet.equations ?? []
                    let regions = equations.map { equation in
                        var region = equation.region.rect
                        // Omit separately located equation numbers, never use a reference crop.
                        if let mark = equation.imageOnly ? equation.source : equation.marker {
                            region.size.width = max(0, mark.rect.minX - region.minX)
                        }
                        return box(region)
                    }
                    let input = Input(digest: digest, text: raw as String, tokens: words, regions: regions)
                    let grids = try sheet.tables.map { grid in
                        try grid.rows.map { row in try row.map { try $0.map(token) } }
                    }
                    let native = Baseline(digest: digest, math: equations.compactMap(\.latex), grids: grids)
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = [.sortedKeys]
                    try png.write(to: path.appendingPathExtension("png"), options: .atomic)
                    try encoder.encode(native).write(to: path.appendingPathExtension("native"), options: .atomic)
                    try encoder.encode(input).write(to: path.appendingPathExtension("json"), options: .atomic)
                    print(group, name, words.count, regions.count)
                    fflush(stdout)
                }
            }
        }
    }
}
