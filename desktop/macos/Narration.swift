import NaturalLanguage
import PDFKit

final class VoiceWorker: @unchecked Sendable {
    private let automatic: Bool
    static func detect(_ text: String) -> String {
        switch NLLanguageRecognizer.dominantLanguage(for: text) {
        case .spanish: return "ef_dora"
        case .french: return "ff_siwis"
        case .italian: return "if_sara"
        case .portuguese: return "pf_dora"
        case .hindi: return "hf_alpha"
        default: return "af_heart"
        }
    }
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let queue = DispatchQueue(label: "net.ryzomatic.narration", qos: .userInitiated)

    init(python: URL, weights: URL, voice: String, rate: Double) throws {
        automatic = voice == "auto"
        process.executableURL = python
        process.arguments = ["-I", "-B", Offline.root.appendingPathComponent("narrate.py").path,
                             voice, String(rate), weights.path]
        process.standardInput = input
        process.standardOutput = output
        signal(SIGPIPE, SIG_IGN)
        try OwnedWorkers.shared.run(process)
    }
    func stop() {
        if process.isRunning { process.terminate() }
    }
    private func receive(_ count: Int) throws -> Data {
        var bytes = Data()
        while bytes.count < count {
            guard let block = try output.fileHandleForReading.read(upToCount: count - bytes.count),
                  !block.isEmpty else { throw LocalError("Neural voice stopped. Try another voice.") }
            bytes.append(block)
        }
        return bytes
    }
    func render(_ text: String, original: String? = nil) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                do {
                    var request = try automatic
                        ? JSONEncoder().encode(["text": text, "voice": Self.detect(original ?? text)])
                        : JSONEncoder().encode(text)
                    request.append(10)
                    try input.fileHandleForWriting.write(contentsOf: request)
                    let size = try receive(4).reduce(0) { $0 * 256 + Int($1) }
                    guard (44...32_000_000).contains(size) else { throw LocalError("Invalid speech data.") }
                    continuation.resume(returning: try receive(size))
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}

struct Sentence {
    let text: String
    let page: Int
    let range: NSRange
    let scanned: Bool
}

struct ListeningMark: Codable, Hashable, Identifiable {
    var id = UUID()
    let page: Int
    let offset: Int
    var title: String
}

struct Pronunciations {
    private let entries: [String:String]
    private let pattern: NSRegularExpression?
    init(_ entries: [String:String] = [:], ignoreCase: Bool = false) {
        self.entries = ignoreCase ? Dictionary(entries.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first }) : entries
        let terms = entries.keys.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
            .map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        pattern = terms.isEmpty ? nil : try? NSRegularExpression(pattern: #"(?<![\p{L}\p{M}\p{N}_])(?:"# + terms + #")(?![\p{L}\p{M}\p{N}_])"#, options: ignoreCase ? .caseInsensitive : [])
    }
    func apply(_ source: String) -> String {
        guard let pattern else { return source }
        let result = NSMutableString(string: source)
        // Replace right to left, once: pronunciation hints cannot trigger other rules.
        for match in pattern.matches(in: source, range: NSRange(location: 0, length: result.length)).reversed() {
            let key = result.substring(with: match.range)
            if let value = entries[pattern.options.contains(.caseInsensitive) ? key.lowercased() : key] {
                result.replaceCharacters(in: match.range, with: value)
            }
        }
        return result as String
    }
}

extension Pronunciations {
    func spoken(_ line: String) -> String {
        var output = apply(line)
        for (symbol, phrase) in [("≤"," less than or equal to "),("≥"," greater than or equal to "),("±"," plus or minus "),("×"," times "),("²"," squared "),("³"," cubed ")] {
            output = output.replacingOccurrences(of: symbol, with: phrase)
        }
        return output.replacingOccurrences(of: #"\bFig\.\s*(?=\d)"#, with: "Figure ", options: .regularExpression)
            .replacingOccurrences(of: #"\[(\d+)\]"#, with: " reference $1 ", options: .regularExpression)
    }
}

struct AcademicCleanup {
    var layout = false
    var citations = false
    var references = false

    static func edges(_ text: String) -> [String] {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard lines.count >= 2 else { return [] }
        return [lines[0], lines[lines.count - 1]]
    }
    private static func runningTitle(_ line: String) -> String {
        line.replacingOccurrences(of: #"^\d{1,4}\s+|\s+\d{1,4}$"#, with: "", options: .regularExpression)
    }

    // Mask in UTF-16 units before tokenization so PDFKit highlights and bookmarks
    // still point into the original page, including after non-BMP characters.
    func prepare(_ text: String, adjacent: Set<String> = [], fullPage: Bool = true) -> (String, Bool) {
        let result = NSMutableString(string: text)
        let all = NSRange(location: 0, length: result.length)
        func mask(_ range: NSRange, with character: Character = " ") {
            result.replaceCharacters(in: range, with: String(repeating: String(character), count: range.length))
        }
        var terminal = false
        if references && fullPage {
            let heading = result.range(of: #"(?im)^[ \t]*(references|bibliography|works cited)[ \t]*$"#, options: .regularExpression)
            if heading.location != NSNotFound {
                terminal = true
                mask(NSRange(location: heading.location, length: result.length - heading.location))
            }
        }
        if layout && fullPage {
            let edges = Self.edges(text)
            for (i, line) in edges.enumerated() {
                let number = line.range(of: #"(?i)^(page\s*)?\d{1,4}(\s*(of|/)\s*\d+)?$"#, options: .regularExpression) != nil
                let repeated = line.count <= 120 && adjacent.contains { Self.runningTitle($0) == Self.runningTitle(line) }
                guard number || repeated else { continue }
                mask((text as NSString).range(of: line, options: i == 0 ? [] : .backwards))
            }
        }
        if citations {
            let pattern = #"\[\d+(?:\s*[,;–-]\s*\d+)*\]|\(\p{Lu}[\p{L}'’\-]+(?: et al\.| (?:&|and) \p{Lu}[\p{L}'’\-]+)?,? (?:19|20)\d\d[a-z]?\)"#
            for match in try! NSRegularExpression(pattern: pattern).matches(in: text, range: all) { mask(match.range) }
        }
        if layout {
            let breaks = try! NSRegularExpression(pattern: #"(?<=\p{L})[-\u00AD][ \t]*\R[ \t]*(?=\p{Ll})"#)
            for match in breaks.matches(in: result as String, range: all) { mask(match.range, with: "\u{AD}") }
        }
        return (result as String, terminal)
    }
}

@MainActor
final class Narration {
    private let document: PDFDocument
    private var page: Int
    private let selection: PDFSelection?
    private var end: Int
    private let cleanup: AcademicCleanup
    private var startOffset: Int
    private let nearby: (Int) -> String?
    private let ocr: (Int) async throws -> String?
    private var pending: ArraySlice<Sentence> = []

    init(document: PDFDocument, page: Int, selection: PDFSelection?, continuous: Bool,
         cleanup: AcademicCleanup = AcademicCleanup(), startOffset: Int = 0, endPage: Int? = nil,
         nearby: @escaping (Int) -> String? = { _ in nil },
         ocr: @escaping (Int) async throws -> String?) {
        self.cleanup = cleanup
        self.startOffset = startOffset
        self.nearby = nearby
        self.document = document
        self.selection = selection?.copy() as? PDFSelection
        self.page = selection?.pages.first.map { document.index(for: $0) } ?? page
        end = selection?.pages.last.map { document.index(for: $0) + 1 }
            ?? (continuous ? min(document.pageCount, endPage ?? document.pageCount) : page + 1)
        self.ocr = ocr
    }

    static func sentences(_ text: String, page: Int = 0, offset: Int = 0, scanned: Bool = false) -> [Sentence] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var result: [Sentence] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            // Bound inference latency even for unpunctuated OCR or very long sentences.
            var slice = text[range]
            while !slice.isEmpty {
                let prefix = slice.prefix(320)
                var end = prefix.endIndex
                if end != slice.endIndex, let space = prefix.dropFirst(160).lastIndex(where: \.isWhitespace) {
                    end = text.index(after: space)
                }
                let part = slice[..<end]
                let spoken = part.split(whereSeparator: \.isWhitespace).joined(separator: " ")
                    .replacingOccurrences(of: "\u{AD}", with: "")
                    .replacingOccurrences(of: #" +(?=[.,;:!?])"#, with: "", options: .regularExpression)
                if spoken.contains(where: { $0.isLetter || $0.isNumber }) {
                    var span = NSRange(part.startIndex..<end, in: text)
                    span.location += offset
                    result.append(Sentence(text: spoken, page: page, range: span, scanned: scanned))
                }
                slice = slice[end...]
            }
            return true
        }
        return result
    }
    func next() async throws -> Sentence? {
        while pending.isEmpty && page < end {
            try Task.checkCancellation()
            let n = page
            page += 1
            guard let p = document.page(at: n) else { continue }
            let text = p.string ?? ""
            if let selection {
                for i in 0..<selection.numberOfTextRanges(on: p) {
                    let span = selection.range(at: i, on: p)
                    if let range = Range(span, in: text) {
                        let cleaned = cleanup.prepare(String(text[range]), fullPage: false).0
                        pending.append(contentsOf: Self.sentences(cleaned, page: n, offset: span.location))
                    }
                }
            } else {
                let scan = try await ocr(n)
                let scanned = scan?.isEmpty == false
                let raw = scanned ? (scan ?? text) : text
                var adjacent = Set<String>()
                if cleanup.layout {
                    for j in [n - 1, n + 1] where j >= 0 && j < document.pageCount {
                        adjacent.formUnion(AcademicCleanup.edges(nearby(j) ?? document.page(at: j)?.string ?? ""))
                    }
                }
                let (cleaned, terminal) = cleanup.prepare(raw, adjacent: adjacent)
                if terminal { end = page }
                let source = cleaned as NSString
                let offset = (0..<source.length).contains(startOffset) ? startOffset : 0
                startOffset = 0
                pending = Self.sentences(source.substring(from: offset), page: n, offset: offset, scanned: scanned)[...]
            }
            await Task.yield()
        }
        return pending.popFirst()
    }
    func highlight(_ sentence: Sentence, in view: PDFView) {
        guard view.document === document, let p = document.page(at: sentence.page) else { return }
        view.highlightedSelections = []
        if sentence.scanned { if view.currentPage !== p { view.go(to: p) }; return }
        guard let mark = p.selection(for: sentence.range) else { return }
        mark.color = NSColor.systemYellow.withAlphaComponent(0.48)
        view.highlightedSelections = [mark]
        let bounds = mark.bounds(for: p)
        if !view.bounds.contains(view.convert(bounds, from: p)) {
            view.go(to: bounds.insetBy(dx: -4, dy: -12), on: p)
        }
    }
}
