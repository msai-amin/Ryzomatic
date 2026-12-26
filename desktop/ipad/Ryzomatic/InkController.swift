import PDFKit
import PencilKit

/// One page's canvas. PDFKit scales the overlay as a bitmap when zooming, so the canvas is laid
/// out larger than the page and shrunk to fit, which keeps ink sharp up to that factor.
final class InkOverlay: UIView {
    let canvas = PKCanvasView()
    let index: Int
    let factor: CGFloat
    private let pageSize: CGSize
    var readable = true

    init(index: Int, pageSize: CGSize) {
        self.index = index
        self.pageSize = pageSize
        // Large posters would need huge canvases, and PDFKit is already memory-hungry on older iPads.
        factor = max(1, min(2, 2400 / max(1, pageSize.width, pageSize.height)))
        super.init(frame: CGRect(origin: .zero, size: pageSize))
        backgroundColor = .clear
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.accessibilityIdentifier = "ink-page-\(index + 1)"
        addSubview(canvas)
    }
    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        canvas.transform = .identity
        canvas.bounds = CGRect(x: 0, y: 0, width: pageSize.width * factor, height: pageSize.height * factor)
        canvas.contentSize = canvas.bounds.size
        canvas.center = CGPoint(x: bounds.midX, y: bounds.midY)
        canvas.transform = CGAffineTransform(scaleX: bounds.width / canvas.bounds.width,
                                             y: bounds.height / canvas.bounds.height)
    }
    /// The drawing in page points.
    var ink: PKDrawing {
        get { canvas.drawing.transformed(using: CGAffineTransform(scaleX: 1 / factor, y: 1 / factor)) }
        set { canvas.drawing = newValue.transformed(using: CGAffineTransform(scaleX: factor, y: factor)) }
    }
}

@MainActor
final class InkController: NSObject, ObservableObject, PDFPageOverlayViewProvider, PKCanvasViewDelegate {
    @Published private(set) var writing = false
    @Published private(set) var strokes = 0
    /// Off by default, so a finger or resting palm scrolls and only the Pencil writes.
    @Published var fingers = UserDefaults.standard.bool(forKey: "fingerInk") {
        didSet { UserDefaults.standard.set(fingers, forKey: "fingerInk"); refresh() }
    }
    var report: (String) -> Void = { _ in }

    private let pdf: PDFView
    private let picker = PKToolPicker()
    private var store: InkStore?
    private var book: UUID?
    private(set) var overlays: [Int:InkOverlay] = [:]
    private var unsaved: Set<Int> = []
    private var saving: Task<Void, Never>?

    init(_ pdf: PDFView) {
        self.pdf = pdf
        super.init()
        pdf.pageOverlayViewProvider = self
    }

    /// Call before giving the PDF view a new document.
    func open(_ book: UUID?, in library: Library) {
        flush()
        overlays.values.forEach(release)
        overlays = [:]
        self.book = book
        store = InkStore(library: library)
        strokes = 0
        if book == nil { write(false) }
    }
    func write(_ on: Bool) {
        writing = on && book != nil
        // In markup mode PDFKit hands touches to the canvases instead of selecting text.
        pdf.isInMarkupMode = writing
        if writing { pdf.clearSelection() }
        refresh()
    }
    /// Keeps the tool picker attached to the page being read.
    func focus() {
        guard let overlay = current else { strokes = 0; return }
        strokes = overlay.canvas.drawing.strokes.count
        if writing && overlay.readable { overlay.canvas.becomeFirstResponder() }
    }
    func undo() { current?.canvas.undoManager?.undo() }
    func redo() { current?.canvas.undoManager?.redo() }

    func flush() {
        saving?.cancel()
        saving = nil
        for n in unsaved.sorted() { persist(n) }
    }

    private var current: InkOverlay? {
        guard let page = pdf.currentPage, let document = pdf.document else { return nil }
        return overlays[document.index(for: page)]
    }
    private func persist(_ n: Int) {
        guard let overlay = overlays[n], overlay.readable, let book, let store else { return }
        do {
            try store.save(overlay.ink, book: book, page: n)
            unsaved.remove(n)
        } catch { report("Handwriting on page \(n + 1) was not saved: " + error.localizedDescription) }
    }
    private func refresh() {
        overlays.values.forEach(configure)
        if writing { focus() } else { overlays.values.forEach { $0.canvas.resignFirstResponder() } }
    }
    private func configure(_ overlay: InkOverlay) {
        let active = writing && overlay.readable
        overlay.isUserInteractionEnabled = active
        overlay.canvas.drawingPolicy = fingers ? .anyInput : .pencilOnly
        picker.setVisible(active, forFirstResponder: overlay.canvas)
    }
    private func release(_ overlay: InkOverlay) {
        picker.setVisible(false, forFirstResponder: overlay.canvas)
        picker.removeObserver(overlay.canvas)
        overlay.canvas.delegate = nil
    }

    // MARK: PDFKit

    func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
        guard let document = view.document, let book, let store else { return nil }
        let n = document.index(for: page)
        if let existing = overlays[n] { return existing }
        let overlay = InkOverlay(index: n, pageSize: page.bounds(for: view.displayBox).size)
        do {
            if let ink = try store.load(book, page: n) { overlay.ink = ink }
        } catch {
            overlay.readable = false
            report("Handwriting on page \(n + 1) could not be read. The file was left unchanged.")
        }
        overlay.canvas.tool = picker.selectedTool
        picker.addObserver(overlay.canvas)
        overlay.canvas.delegate = self
        overlays[n] = overlay
        configure(overlay)
        return overlay
    }
    func pdfView(_ pdfView: PDFView, willDisplayOverlayView overlayView: UIView, for page: PDFPage) {
        // PDFKit's page view can arrive with touches disabled, which would silently block the Pencil.
        DispatchQueue.main.async { [weak self, weak overlayView] in
            overlayView?.superview?.isUserInteractionEnabled = true
            self?.focus()
        }
    }
    func pdfView(_ pdfView: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
        guard let overlay = overlayView as? InkOverlay, overlays[overlay.index] === overlay else { return }
        if unsaved.contains(overlay.index) { persist(overlay.index) }
        // Keep a page whose save failed, so its strokes can be saved again.
        guard !unsaved.contains(overlay.index) else { return }
        release(overlay)
        overlays[overlay.index] = nil
    }

    // MARK: PencilKit

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard let overlay = overlays.values.first(where: { $0.canvas === canvasView }) else { return }
        unsaved.insert(overlay.index)
        if overlay === current { strokes = canvasView.drawing.strokes.count }
        saving?.cancel()
        saving = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(600)) } catch { return }
            self?.flush()
        }
    }
}
