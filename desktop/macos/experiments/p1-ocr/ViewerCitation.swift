import PDFKit

// A saved citation belongs to its original transcript. Only the selection
// belongs to the currently displayed PDFKit stream.
struct ViewerCitation {
    let saved: Evidence
    let liveRange: NSRange
    let selection: PDFSelection

    // Reuse only a document opened for a verified citation in this window.
    // The caller checks the current file hash before every jump.
    struct Session {
        weak var document: PDFDocument?
        let book: UUID
        let digest: String

        @MainActor func matches(_ evidence: Evidence, in view: PDFView) -> Bool {
            guard let document else { return false }
            return !digest.isEmpty && view.document === document && book == evidence.book &&
                !evidence.scanned && evidence.origin?.method == "PDFKit" && evidence.origin?.digest == digest
        }
    }

    @MainActor static func reveal(_ citation: Evidence, digest: String, in view: PDFView) -> Self? {
        view.clearSelection()
        guard !citation.scanned, citation.origin?.digest == digest, let document = view.document, citation.page >= 0,
              citation.page < document.pageCount, let page = document.page(at:citation.page),
              let id = citation.anchorID, let original = citation.offset, original >= 0 else { return nil }
        // Navigation may itself cause a different native reading order.
        view.go(to:page)
        guard let current = citation.reanchored(on:page,digest:digest),
              current.anchorID == id, let start = current.offset else { return nil }
        let range = NSRange(location:start,length:citation.quote.utf16.count)
        guard let selection = citation.selection(on:page,range:range),
              let target = selection.string, selection.pages.count == 1, selection.pages.first === page,
              let raw = page.string as NSString?,
              raw.substring(with:range).utf16.elementsEqual(citation.quote.utf16),
              target.utf16.elementsEqual(raw.substring(with:citation.focus(in:range)).utf16) else { return nil }
        view.setCurrentSelection(selection,animate:false)
        view.go(to:selection.bounds(for:page),on:page)
        guard view.document === document, let shown = view.currentSelection,
              shown.pages.count == 1, shown.pages.first === page,
              shown.bounds(for:page) == selection.bounds(for:page),
              shown.string?.utf16.elementsEqual(target.utf16) == true,
              citation.locate(on:page) == range else {
            view.clearSelection()
            return nil
        }
        return Self(saved:citation,liveRange:range,selection:shown)
    }
}
