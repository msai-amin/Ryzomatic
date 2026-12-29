import PDFKit

enum Extraction {
    static func classify(_ text: String) -> String {
        let sample = text.prefix(6000).lowercased()
        if sample.contains("systematic review") || sample.contains("meta-analysis") { return "Evidence synthesis" }
        if sample.contains("methods") && sample.contains("results") { return "Empirical study" }
        if sample.contains("chapter") { return "Book or chapter" }
        if sample.contains("abstract") { return "Article" }
        return "Unclassified"
    }
    static func csv(_ line: String) -> String? {
        let cells = line.replacingOccurrences(of: #"\t+| {2,}|\|"#, with: "\t", options: .regularExpression)
            .split(separator: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
        guard cells.count > 1 else { return nil }
        return cells.map { value in
            let prefix = value.first.map { "=+-@".contains($0) } == true ? "'" : ""
            return "\"" + prefix + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }.joined(separator: ",")
    }
    static func process(_ book: Book, library: Library, output: URL) throws -> String {
        let doc = try library.read(book)
        let folder = output.appendingPathComponent(book.id.uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var kind = "Unclassified", scans = 0, figures = 0, tables = 0
        var references = false
        for n in 0..<doc.pageCount {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let page = doc.page(at: n) else { throw LocalError("Unreadable page") }
                let box = page.bounds(for: .cropBox)
                let base = folder.appendingPathComponent("page-\(n+1)")
                let native = page.string ?? ""
                var lines: [(String, CGRect)] = []
                var header = "Page \(n+1)"
                if native.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let (text, score, _) = try Research.scan(page)
                    header += " · Vision confidence \(Int(score * 100))%"
                    scans += 1
                    lines = text.components(separatedBy: .newlines).map { ($0, .zero) }
                } else {
                    let selected = page.selection(for: box)?.selectionsByLine() ?? []
                    lines = selected.compactMap { line in line.string.map { ($0, line.bounds(for: page)) } }
                    if lines.isEmpty { lines = native.components(separatedBy: .newlines).map { ($0, .zero) } }
                    let left = lines.filter { $0.1.maxX <= box.midX + 3 }
                    let right = lines.filter { $0.1.minX >= box.midX - 3 }
                    if left.count >= 4, right.count >= 4, left.count + right.count > lines.count * 2 / 3 {
                        header += " · two-column candidate"
                        func region(_ r: CGRect) -> Int {
                            if r.maxX <= box.midX + 3 { return 1 }
                            if r.minX >= box.midX - 3 { return 2 }
                            return r.midY > box.midY ? 0 : 3
                        }
                        lines.sort { a, b in
                            region(a.1) == region(b.1) ? a.1.midY > b.1.midY : region(a.1) < region(b.1)
                        }
                    }
                    try native.write(to: base.appendingPathExtension("original.txt"), atomically: true, encoding: .utf8)
                }
                if kind == "Unclassified" { kind = classify(lines.map(\.0).joined(separator: "\n")) }
                var body = [header], rows: [String] = [], notes: [String] = [], refs: [String] = []
                for (line, bounds) in lines {
                    let text = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if ["references","bibliography","works cited"].contains(text.lowercased()) { references = true }
                    if references { refs.append(line); continue }
                    if let row = csv(line) { rows.append(row) }
                    if text.range(of: #"(?i)^fig(?:ure)?\.?\s*\d+"#, options: .regularExpression) != nil {
                        figures += 1
                        let path = folder.appendingPathComponent("figure-\(figures)")
                        try text.write(to: path.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
                        let crop = bounds == .zero ? box : CGRect(x: box.minX, y: bounds.minY, width: box.width, height: min(box.height * 0.45, box.maxY - bounds.minY))
                        if let image = page.pageRef, crop.height > 0, crop.width > 0 {
                            let scale = min(2, 2000 / max(crop.width, crop.height))
                            if let ctx = CGContext(data: nil, width: Int(crop.width*scale), height: Int(crop.height*scale),
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
                                ctx.scaleBy(x: scale, y: scale)
                                ctx.translateBy(x: -crop.minX, y: -crop.minY)
                                ctx.setFillColor(gray: 1, alpha: 1)
                                ctx.fill(crop)
                                ctx.drawPDFPage(image)
                                if let cg = ctx.makeImage(), let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:]) {
                                    try png.write(to: path.appendingPathExtension("png"))
                                }
                            }
                        }
                    }
                    if bounds != .zero && bounds.midY < box.minY + 0.14 * box.height &&
                        text.range(of: #"^[\d*†]+\s"#, options: .regularExpression) != nil { notes.append(line) }
                    else { body.append(line) }
                }
                if !notes.isEmpty { body += ["\nFootnote candidates"] + notes }
                if !refs.isEmpty { body += ["\nReferences"] + refs }
                if !rows.isEmpty {
                    tables += rows.count
                    try rows.joined(separator: "\r\n").write(to: base.appendingPathExtension("csv"), atomically: true, encoding: .utf8)
                }
                try body.joined(separator: "\n").write(to: base.appendingPathExtension("txt"), atomically: true, encoding: .utf8)
            }
        }
        let summary = "\(book.title) · \(kind) · \(doc.pageCount) pages · \(scans) OCR · \(figures) figure candidates · \(tables) candidate rows"
        try summary.write(to: folder.appendingPathComponent("Summary.txt"), atomically: true, encoding: .utf8)
        return summary
    }
}

extension Research {
    func extract(_ book: Book, library: Library, output: URL) throws -> String {
        try Extraction.process(book, library: library, output: output)
    }
}
