import NaturalLanguage
import PDFKit

final class VoiceWorker: @unchecked Sendable {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let queue = DispatchQueue(label: "net.ryzomatic.narration", qos: .userInitiated)

    init(python: URL, weights: URL, voice: String, rate: Double) throws {
        process.executableURL = python
        process.arguments = ["-I", "-B", Offline.root.appendingPathComponent("narrate.py").path,
                             voice, String(rate), weights.path]
        process.standardInput = input
        process.standardOutput = output
        signal(SIGPIPE, SIG_IGN)
        try process.run()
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
    func render(_ text: String) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { [self] in
                do {
                    var request = try JSONEncoder().encode(text)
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

@MainActor
final class Narration {
    private let document: PDFDocument
    private var page: Int
    private let selection: PDFSelection?
    private let end: Int
    private let ocr: (Int) async throws -> String?
    private var pending: ArraySlice<Sentence> = []

    init(document: PDFDocument, page: Int, selection: PDFSelection?, continuous: Bool,
         ocr: @escaping (Int) async throws -> String?) {
        self.document = document
        self.selection = selection?.copy() as? PDFSelection
        self.page = selection?.pages.first.map { document.index(for: $0) } ?? page
        end = selection?.pages.last.map { document.index(for: $0) + 1 }
            ?? (continuous ? document.pageCount : page + 1)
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
                        pending.append(contentsOf: Self.sentences(String(text[range]), page: n, offset: span.location))
                    }
                }
            } else if let scan = try await ocr(n), !scan.isEmpty {
                pending = Self.sentences(scan, page: n, scanned: true)[...]
            } else {
                pending = Self.sentences(text, page: n)[...]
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
