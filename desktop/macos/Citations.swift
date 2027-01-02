import PDFKit

struct Paper: Identifiable, Codable, Equatable {
    var id = UUID()
    var book: UUID?
    var zotero: String?
    var zoteroURI: String?
    var key = "", kind = "article-journal", title = "", authors = "", year = ""
    var container = "", publisher = "", volume = "", issue = "", pages = "", doi = "", url = ""

    static func suggest(_ book: Book, document: PDFDocument, scan: String? = nil) -> Paper {
        let attributes = document.documentAttributes
        let title = attributes?[PDFDocumentAttribute.titleAttribute] as? String ?? ""
        let authors = attributes?[PDFDocumentAttribute.authorAttribute] as? String ?? ""
        let text = String((scan ?? document.page(at: 0)?.string ?? "").prefix(4000))
        func first(_ pattern: String) -> String {
            guard let range = text.range(of: pattern, options: .regularExpression) else { return "" }
            return String(text[range])
        }
        var paper = Paper(book: book.id, title: title.isEmpty ? book.title : title, authors: authors)
        paper.doi = first(#"(?i)\b10\.\d{4,9}/[-._;()/:a-z0-9]+"#)
        paper.year = first(#"\b(?:19|20)\d{2}\b"#)
        paper.normalize()
        return paper
    }

    mutating func normalize() {
        for path in [\Paper.title, \.authors, \.year, \.container, \.publisher, \.volume, \.issue, \.pages, \.doi, \.url] {
            self[keyPath: path] = self[keyPath: path].split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }
        doi = doi.replacingOccurrences(of: #"(?i)^(https?://(dx\.)?doi\.org/|doi:\s*)"#, with: "", options: .regularExpression)
        while let c = doi.last, ".,;:".contains(c) { doi.removeLast() }
        let stem = authors.split(separator: ";").first.map(String.init) ?? title
        let last = stem.contains(",") ? stem.split(separator: ",").first : stem.split(separator: " ").last
        if key.isEmpty { key = String(last ?? "paper") + year }
        key = String(key.filter { $0.isLetter || $0.isNumber || "_-.:".contains($0) }.prefix(80))
        if key.isEmpty { key = "paper" + id.uuidString.prefix(8) }
    }
    var zoteroURL: URL? {
        guard let zotero, zotero.range(of: #"^[A-Z0-9]{8}$"#, options: .regularExpression) != nil else { return nil }
        return URL(string: "zotero://select/library/items/" + zotero)
    }
    func matches(_ other: Paper) -> Bool {
        if let a=zoteroURI, let b=other.zoteroURI { return a == b }
        if let zotero, !zotero.isEmpty, zotero == other.zotero { return true }
        if !doi.isEmpty && !other.doi.isEmpty { return doi.lowercased() == other.doi.lowercased() }
        return title.localizedCaseInsensitiveCompare(other.title) == .orderedSame &&
            (year == other.year || year.isEmpty || other.year.isEmpty) &&
            (authors.isEmpty || other.authors.isEmpty || authors.localizedCaseInsensitiveCompare(other.authors) == .orderedSame)
    }
}

extension Workspace {
    mutating func importReferences(_ incoming: [Paper]) -> Int {
        var records = references ?? []
        let initial = records.count
        var keys = Set(records.map { $0.key.lowercased() })
        for var record in incoming {
            record.normalize()
            guard !record.title.isEmpty else { continue }
            if let i = records.firstIndex(where: { $0.matches(record) }) {
                if records[i].zotero?.isEmpty != false { records[i].zotero = record.zotero }
                if let uri=record.zoteroURI, records[i].zotero == record.zotero {
                    records[i].zoteroURI = uri
                }
                continue
            }
            let base = record.key
            var n = 1
            while !keys.insert(record.key.lowercased()).inserted { n += 1; record.key = base + String(n) }
            records.append(record)
        }
        references = records
        return records.count - initial
    }
}

enum CitationEngine {
    struct Request: Encodable {
        let format: String
        var records: [Paper]?
        var text: String?
    }
    struct Output: Decodable {
        var inline: String?
        var text: String
    }
    static let script = Offline.root.appendingPathComponent("citations.py")
    static func parse(_ text: String, format: String) async throws -> [Paper] {
        let bytes = try await run(Request(format: format, text: text))
        let papers = try JSONDecoder().decode([Paper].self, from: bytes)
        guard !papers.isEmpty else { throw LocalError("No titled references found.") }
        return papers
    }
    static func format(_ papers: [Paper], as style: String) async throws -> Output {
        let bytes = try await run(Request(format: style, records: papers))
        return try JSONDecoder().decode(Output.self, from: bytes)
    }
    private static func run(_ request: Request) async throws -> Data {
        let python = await Speech.python
        return try await Task.detached(priority: .userInitiated) {
            let worker = Process(), input = Pipe(), output = Pipe()
            worker.executableURL = python
            worker.arguments = ["-I", "-B", script.path]
            worker.standardInput = input
            worker.standardOutput = output
            let payload = try JSONEncoder().encode(request)
            signal(SIGPIPE, SIG_IGN)
            try worker.run()
            do {
                try input.fileHandleForWriting.write(contentsOf: payload)
                try input.fileHandleForWriting.close()
            } catch {
                if worker.isRunning { worker.terminate() }
                throw error
            }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            worker.waitUntilExit()
            guard worker.terminationStatus == 0 else {
                throw LocalError("Citation processing failed. Check the reference fields or file format.")
            }
            return data
        }.value
    }
}

final class ZoteroReader: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    // /users/0 is a local API alias, not an identity that Word can resolve.
    static func itemURI(_ row: [String:Any]) -> String? {
        guard let key=row["key"] as? String, key.wholeMatch(of:#/[A-Z0-9]{8}/#) != nil else { return nil }
        if let library=row["library"] as? [String:Any], let id=library["id"] as? Int,
           id>0, let kind=library["type"] as? String, ["user","group"].contains(kind) {
            return "http://zotero.org/\(kind)s/\(id)/items/\(key)"
        }
        let links=row["links"] as? [String:[String:Any]]
        guard let href=links?["alternate"]?["href"] as? String, let url=URL(string:href),
              ["zotero.org","www.zotero.org"].contains(url.host ?? ""),
              url.path.wholeMatch(of:#//(?:users/(?:[1-9]\d*|local/[A-Za-z0-9]+)|groups/[1-9]\d*)/items/[A-Z0-9]{8}/#) != nil,
              url.lastPathComponent==key else { return nil }
        return "http://zotero.org"+url.path
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
    func fetch() async throws -> [Paper] {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        var rows: [[String:Any]] = []
        var seen = Set<String>()
        while true {
            try Task.checkCancellation()
            let url = URL(string: "http://127.0.0.1:23119/api/users/0/items/top?format=json&limit=100&start=\(rows.count)")!
            var request = URLRequest(url: url, timeoutInterval: 12)
            request.setValue("3", forHTTPHeaderField: "Zotero-API-Version")
            let (data, response) = try await session.data(for: request, delegate: self)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let batch = try JSONSerialization.jsonObject(with: data) as? [[String:Any]] else {
                throw LocalError("Enable Zotero's local API in Settings → Advanced, then retry.")
            }
            guard !batch.isEmpty else { break }
            guard let key = batch.first?["key"] as? String, seen.insert(key).inserted else {
                throw LocalError("Zotero returned a repeated page. Use a BibTeX or RIS export instead.")
            }
            rows += batch
            if let total = Int(http.value(forHTTPHeaderField: "Total-Results") ?? ""), rows.count >= total { break }
        }
        let data = try JSONSerialization.data(withJSONObject: rows)
        var papers=try await CitationEngine.parse(String(decoding: data, as: UTF8.self), format: "zotero")
        var identities=[String:String]()
        for row in rows {
            if let key=row["key"] as? String, let uri=Self.itemURI(row) { identities[key]=uri }
        }
        for i in papers.indices { papers[i].zoteroURI=identities[papers[i].zotero ?? ""] }
        return papers
    }
}

enum Vault {
    static func write(_ paper: Paper, book: Book?, citation: String, folder: URL) throws -> URL {
        let fm = FileManager.default
        let directory = folder.appendingPathComponent("Ryzomatic", isDirectory: true)
        if !fm.fileExists(atPath: directory.path) { try fm.createDirectory(at: directory, withIntermediateDirectories: false) }
        guard try directory.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
            throw LocalError("Choose a vault without a symbolic link at Ryzomatic.")
        }
        let file = directory.appendingPathComponent("Reference-\(paper.id.uuidString).md")
        let start = "<!-- ryzomatic:\(paper.id):start -->", end = "<!-- ryzomatic:\(paper.id):end -->"
        var body = "# \(paper.title)\n\n\(citation)\n\nCitation key: @\(paper.key)"
        if let link = paper.zoteroURL { body += "\n\n[Open in Zotero](\(link.absoluteString))" }
        if let book {
            if !book.notes.isEmpty { body += "\n\n## Document notes\n\n" + book.notes }
            for item in book.highlights ?? [] { body += "\n\n" + item.markdown(title: book.title) }
            for mark in book.bookmarks ?? [] { body += "\n\n- p. \(mark.page + 1): \(mark.title)" }
        }
        guard !body.contains(start), !body.contains(end) else { throw LocalError("Note contains a reserved marker.") }
        let block = start + "\n" + body + "\n" + end
        if fm.fileExists(atPath: file.path) {
            let properties = try file.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey])
            guard properties.isSymbolicLink != true, properties.isRegularFile == true else { throw LocalError("Unsafe note path.") }
            var note = try String(contentsOf: file, encoding: .utf8)
            guard note.components(separatedBy: start).count == 2, note.components(separatedBy: end).count == 2,
                  let a = note.range(of: start), let b = note.range(of: end), a.upperBound <= b.lowerBound else {
                throw LocalError("Existing note has missing or changed markers. Nothing was overwritten.")
            }
            note.replaceSubrange(a.lowerBound..<b.upperBound, with: block)
            try note.write(to: file, atomically: true, encoding: .utf8)
        } else {
            try Data((block + "\n\n## My notes\n\n").utf8).write(to: file, options: .withoutOverwriting)
        }
        return file
    }
}
