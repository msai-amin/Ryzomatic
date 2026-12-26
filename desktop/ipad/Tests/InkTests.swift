import PDFKit
import PencilKit
import XCTest
@testable import Ryzomatic

@MainActor
final class InkTests: XCTestCase {
    private var library: Library!
    override func setUp() async throws {
        library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        _ = try library.load()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: library.root) }

    /// A thick horizontal line from (100, 100) to (300, 100), measured from the page's top left.
    private var line: PKDrawing {
        let points = stride(from: 100.0, through: 300, by: 10).enumerated().map { i, x in
            PKStrokePoint(location: CGPoint(x: x, y: 100), timeOffset: Double(i) * 0.01, size: CGSize(width: 12, height: 12),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: .black),
                                            path: PKStrokePath(controlPoints: points, creationDate: Date()))])
    }
    private func pdf(rotation: Int = 0, text: String = "") -> Data {
        let size = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = UIGraphicsPDFRenderer(bounds: size).pdfData { context in
            context.beginPage()
            (text as NSString).draw(at: CGPoint(x: 72, y: 300), withAttributes: [.font: UIFont.systemFont(ofSize: 24)])
        }
        guard rotation != 0, let document = PDFDocument(data: data) else { return data }
        document.page(at: 0)?.rotation = rotation
        return document.dataRepresentation()!
    }
    private func add(_ data: Data) throws -> Book {
        let book = Book(name: "Test.pdf", ext: "pdf")
        try data.write(to: library.file(book))
        try library.save([book])
        return book
    }
    /// Darkness at a point measured from the top left of the page as displayed.
    private func isDark(_ page: PDFPage, x: Int, y: Int) throws -> Bool {
        let box = page.bounds(for: .cropBox)
        let size = page.rotation % 180 == 0 ? box.size : CGSize(width: box.height, height: box.width)
        var pixels = [UInt8](repeating: 255, count: Int(size.width) * Int(size.height))
        let context = try XCTUnwrap(CGContext(data: &pixels, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
            bytesPerRow: Int(size.width), space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(origin: .zero, size: size))
        page.draw(with: .cropBox, to: context)
        context.flush()
        return pixels[y * Int(size.width) + x] < 100
    }

    func testDrawingRoundTripAndErase() throws {
        let store = InkStore(library: library), id = UUID()
        XCTAssertNil(try store.load(id, page: 3))
        try store.save(line, book: id, page: 3)
        XCTAssertEqual(try store.load(id, page: 3)?.strokes.count, 1)
        XCTAssertEqual(store.pages(id), [3])
        try store.save(PKDrawing(), book: id, page: 3)
        XCTAssertEqual(store.pages(id), [])
    }

    func testDamagedDrawingIsReportedAndKept() throws {
        let book = try add(pdf())
        let store = InkStore(library: library)
        let damaged = Data("not a drawing".utf8)
        try FileManager.default.createDirectory(at: store.folder(book.id), withIntermediateDirectories: true)
        try damaged.write(to: store.file(book.id, page: 0))

        let view = PDFView(), ink = InkController(view)
        var message = ""
        ink.report = { message = $0 }
        ink.open(book.id, in: library)
        let document = try library.read(book)
        view.document = document
        let overlay = try XCTUnwrap(ink.pdfView(view, overlayViewFor: document.page(at: 0)!) as? InkOverlay)
        overlay.ink = line
        ink.canvasViewDrawingDidChange(overlay.canvas)
        ink.flush()
        XCTAssertTrue(message.contains("could not be read"))
        XCTAssertEqual(try Data(contentsOf: store.file(book.id, page: 0)), damaged)
    }

    func testExportDrawsInkInPlaceAndKeepsOriginal() throws {
        for rotation in [0, 90] {
            let original = pdf(rotation: rotation)
            let book = try add(original)
            try InkStore(library: library).save(line, book: book.id, page: 0)
            let url = library.root.appendingPathComponent("export-\(rotation).pdf")
            try InkExport.write(book, library: library, to: url)
            let page = try XCTUnwrap(PDFDocument(url: url)?.page(at: 0))
            // A quarter turn clockwise moves (200, 100) to (792 - 100, 200).
            let spot = rotation == 0 ? (200, 100) : (692, 200)
            XCTAssertTrue(try isDark(page, x: spot.0, y: spot.1), "Ink missing at rotation \(rotation)")
            XCTAssertFalse(try isDark(page, x: 400, y: 500), "Unexpected ink at rotation \(rotation)")
            XCTAssertEqual(try Data(contentsOf: library.file(book)), original)
        }
    }

    func testOverlayMatchesPageAndSavesInPagePoints() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        for rotation in [0, 90] {
            let book = try add(pdf(rotation: rotation))
            let window = UIWindow(windowScene: scene)
            let view = PDFView(frame: window.bounds)
            let ink = InkController(view)
            window.addSubview(view)
            window.isHidden = false
            defer { window.isHidden = true }
            ink.open(book.id, in: library)
            view.document = try library.read(book)
            view.autoScales = true
            for _ in 0..<50 where ink.overlays[0]?.window == nil { try await Task.sleep(for: .milliseconds(100)) }
            let overlay = try XCTUnwrap(ink.overlays[0], "PDFKit did not ask for an overlay")
            XCTAssertNotNil(overlay.window)
            overlay.layoutIfNeeded()
            print("OVERLAY rotation \(rotation) bounds \(overlay.bounds) in view \(overlay.convert(overlay.bounds, to: view))")
            XCTAssertEqual(overlay.bounds.width / overlay.bounds.height, 612 / 792, accuracy: 0.01, "rotation \(rotation)")
            XCTAssertEqual(overlay.canvas.frame.width, overlay.bounds.width, accuracy: 0.5)

            overlay.ink = line
            ink.canvasViewDrawingDidChange(overlay.canvas)
            ink.flush()
            let saved = try XCTUnwrap(InkStore(library: library).load(book.id, page: 0))
            XCTAssertEqual(saved.bounds.midX, 200, accuracy: 4)
            XCTAssertEqual(saved.bounds.midY, 100, accuracy: 4)
            // The spot shown on the overlay must be the same spot in PDF page coordinates.
            let shown = overlay.convert(CGPoint(x: 200 * overlay.bounds.width / 612, y: 100 * overlay.bounds.height / 792), to: view)
            let onPage = view.convert(shown, to: view.document!.page(at: 0)!)
            XCTAssertEqual(onPage.x, 200, accuracy: 2, "rotation \(rotation)")
            XCTAssertEqual(onPage.y, 692, accuracy: 2, "rotation \(rotation)")
        }
    }

    func testScannedPageIsRecognizedAndSearchable() async throws {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 612, height: 792)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 612, height: 792))
            ("Photosynthesis needs sunlight" as NSString).draw(at: CGPoint(x: 72, y: 300), withAttributes: [.font: UIFont.systemFont(ofSize: 28)])
        }
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData {
            $0.beginPage()
            picture.draw(at: .zero)
        }
        let book = try add(data)
        let research = Research()
        let scans = try await research.index(book, in: library)
        XCTAssertTrue(scans[0]?.contains("Photosynthesis") == true, "Recognized: \(scans)")
        let hits = await research.search("photosynthesis")
        XCTAssertEqual(hits.first?.book, book.id)
    }
}
