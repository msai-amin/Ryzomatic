import PDFKit
import PencilKit

/// Handwriting for one library, one file per page: Ink/<book id>/<page index>.drawing.
/// Strokes are in page points with the origin at the top left of the unrotated crop box, so
/// they do not depend on zoom or screen size. The Mac app ignores this folder.
struct InkStore {
    let root: URL
    init(library: Library) { root = library.root.appendingPathComponent("Ink") }

    func folder(_ book: UUID) -> URL { root.appendingPathComponent(book.uuidString) }
    func file(_ book: UUID, page: Int) -> URL {
        folder(book).appendingPathComponent(String(page)).appendingPathExtension("drawing")
    }
    /// Returns nil for a page without ink, and throws for a file that cannot be read,
    /// so that a damaged file is never mistaken for an empty page and overwritten.
    func load(_ book: UUID, page: Int) throws -> PKDrawing? {
        let url = file(book, page: page)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try PKDrawing(data: Data(contentsOf: url))
    }
    func save(_ drawing: PKDrawing, book: UUID, page: Int) throws {
        let url = file(book, page: page)
        if drawing.strokes.isEmpty {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return
        }
        try FileManager.default.createDirectory(at: folder(book), withIntermediateDirectories: true)
        try drawing.dataRepresentation().write(to: url, options: .atomic)
    }
    func pages(_ book: UUID) -> [Int] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder(book).path)) ?? []
        return names.filter { $0.hasSuffix(".drawing") }.compactMap { Int($0.dropLast(8)) }.sorted()
    }
    func remove(_ book: UUID) throws {
        let url = folder(book)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

/// Draws a page's handwriting into an exported PDF.
final class InkAnnotation: PDFAnnotation {
    private let ink: PKDrawing
    private let area: CGRect

    init(_ ink: PKDrawing, page: PDFPage) {
        self.ink = ink
        area = page.bounds(for: .cropBox)
        super.init(bounds: area, forType: .stamp, withProperties: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func draw(with box: PDFDisplayBox, in context: CGContext) {
        let frame = ink.bounds.intersection(CGRect(origin: .zero, size: area.size))
        guard !frame.isEmpty else { return }
        var image = UIImage()
        // Pages are white paper. Without this, black ink turns white when the iPad is in dark mode.
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            image = ink.image(from: frame, scale: 3)
        }
        context.saveGState()
        context.translateBy(x: area.minX, y: area.maxY)
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        image.draw(in: frame)
        UIGraphicsPopContext()
        context.restoreGState()
    }
}

enum InkExport {
    /// Writes a copy of the document with highlights and handwriting drawn into the pages.
    static func write(_ book: Book, library: Library, to url: URL) throws {
        let document = try library.read(book)
        let store = InkStore(library: library)
        for mark in book.highlights ?? [] { _ = mark.draw(in: document) }
        for n in store.pages(book.id) {
            guard let page = document.page(at: n), let ink = try store.load(book.id, page: n) else { continue }
            page.addAnnotation(InkAnnotation(ink, page: page))
        }
        guard document.write(to: url, withOptions: [.burnInAnnotationsOption: true]) else {
            throw LocalError("The annotated PDF could not be written.")
        }
    }
}
