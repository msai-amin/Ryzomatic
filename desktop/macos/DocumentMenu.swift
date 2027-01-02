import AppKit
import PDFKit

@MainActor
final class DocumentMenu:NSMenu {
    private var actions:[() -> Void]=[]
    func command(_ title:String,_ icon:String,enabled:Bool=true,action:@escaping () -> Void) {
        let item=addItem(withTitle:title,action:#selector(invoke(_:)),keyEquivalent:"")
        item.target=self
        item.tag=actions.count
        actions.append(action)
        item.image=NSImage(systemSymbolName:icon,accessibilityDescription:nil)
        item.isEnabled=enabled
    }
    @objc private func invoke(_ item:NSMenuItem) {
        guard item.isEnabled, actions.indices.contains(item.tag) else { return }
        actions[item.tag]()
    }
    static func copy(_ text:String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text,forType:.string)
    }
    func citations(_ target:PageTarget,marker:String) {
        if target.singlePage {
            command("Copy Quote with Citation","text.quote") { DocumentMenu.copy(target.quotation(marker)) }
        }
        command("Copy Page Citation","book.closed") { DocumentMenu.copy(marker) }
    }
}

struct PageTarget {
    let page:PDFPage
    let index:Int
    let selection:PDFSelection?
    var line: String? = nil
    var text:String { selection?.string?.trimmingCharacters(in:.whitespacesAndNewlines) ?? "" }
    var singlePage:Bool { selection?.pages.count == 1 && !text.isEmpty }
    func quotation(_ marker:String) -> String {
        "\u{201c}"+text.split(whereSeparator:\.isWhitespace).joined(separator:" ")+"\u{201d} "+marker
    }
}

// Only the plotter gets this projection. Keep quotations and citation offsets
// in PDFKit's original text, even when the PDF draws exponents as small digits.
enum FormulaText {
    static func read(_ page:PDFPage, selection:PDFSelection? = nil) -> String {
        let fallback = selection?.string ?? page.string ?? ""
        guard page.rotation == 0, let text=page.string as NSString?,
              text.length == page.numberOfCharacters else { return fallback }
        var range=NSRange(location:0,length:text.length)
        if let selection {
            guard selection.pages.count == 1, selection.numberOfTextRanges(on:page) == 1 else { return fallback }
            range=selection.range(at:0,on:page)
            guard range.location != NSNotFound, NSMaxRange(range)<=text.length else { return fallback }
            let raw=text.substring(with:range)
            guard raw.hasPrefix(fallback), raw.dropFirst(fallback.count).allSatisfy(\.isNewline) else { return fallback }
            range.length=(fallback as NSString).length
        }
        // PDFKit may include newlines in selection ranges but skip them in
        // characterBounds. Hit-test the selected glyph before measuring it.
        func glyph(_ offset:Int) -> CGRect? {
            let position=NSRange(location:range.location+offset,length:1)
            guard let selected=page.selection(for:position), selected.string==text.substring(with:position) else { return nil }
            let area=selected.bounds(for:page)
            guard !area.isEmpty else { return nil }
            let index=page.characterIndex(at:CGPoint(x:area.midX,y:area.midY))
            guard index>=0, index<page.numberOfCharacters else { return nil }
            let box=page.characterBounds(at:index)
            return box.intersects(area) ? box : nil
        }
        let digits=Array("⁰¹²³⁴⁵⁶⁷⁸⁹")
        let result=NSMutableString(string:fallback)
        let limit=min(range.length,24000)
        guard limit>1 else { return fallback }
        // Work backwards so earlier source indices remain valid.
        let matches = try! NSRegularExpression(pattern:#"[xt)]\h*[0-9]+"#,options:[.caseInsensitive])
        for match in matches.matches(in:fallback,range:NSRange(location:0,length:limit)).prefix(300).reversed() {
            let start = match.range.location
            guard let base=glyph(start), base.height > 0 else { continue }
            var power = ""
            for j in (start+1)..<NSMaxRange(match.range) {
                let c=result.character(at:j)
                guard (48...57).contains(c) else { continue }
                guard let box=glyph(j), box.height > 0, box.height < 0.9*base.height,
                      box.minY > base.minY+0.2*base.height,
                      box.minY < base.maxY, box.minX >= base.midX,
                      box.minX < base.maxX+base.height else { power=""; break }
                power.append(digits[Int(c-48)])
            }
            if !power.isEmpty {
                result.replaceCharacters(in:NSRange(location:start+1,length:match.range.length-1),with:power)
            }
        }
        return result as String
    }
}

// PDFKit routes clicks to private document subviews. Only intercept clicks
// whose actual hit view is on this PDF, never the inspector or an overlay.
@MainActor
final class PageMenuController {
    typealias Customize = (DocumentMenu, PageTarget) -> Void
    private var monitor:Any?
    var customize:Customize?

    func install(on view:PDFView) {
        remove()
        monitor=NSEvent.addLocalMonitorForEvents(matching:[.rightMouseDown,.leftMouseDown]) { [weak self,weak view] event in
            guard let self, let view, let menu=self.menu(for:event,in:view) else { return event }
            NSMenu.popUpContextMenu(menu,with:event,for:view)
            return nil
        }
    }
    func remove() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor=nil
    }
    func menu(for event:NSEvent,in view:PDFView) -> DocumentMenu? {
        guard event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)),
              let window=view.window, event.window===window, let content=window.contentView,
              let hit=content.hitTest(content.superview?.convert(event.locationInWindow,from:nil) ?? event.locationInWindow),
              (hit===view || hit.isDescendant(of:view)), !(hit is NSScroller), !(hit is NSTextView),
              let doc=view.document else { return nil }
        let point=view.convert(event.locationInWindow,from:nil)
        guard let page=view.page(for:point,nearest:false) else { return nil }
        let n=doc.index(for:page)
        guard n<doc.pageCount else { return nil }
        let location=view.convert(point,to:page)
        let selected=view.currentSelection.flatMap { selection -> PDFSelection? in
            guard selection.pages.contains(page), selection.selectionsByLine().contains(where:{
                $0.pages.contains(page) && $0.bounds(for:page).insetBy(dx:-3,dy:-3).contains(location)
            }) else { return nil }
            return selection
        }
        let line = page.selectionForLine(at:location).flatMap { line -> String? in
            guard line.bounds(for:page).insetBy(dx:-4,dy:-3).contains(location) else { return nil }
            return FormulaText.read(page,selection:line).trimmingCharacters(in:.whitespacesAndNewlines)
        }
        let target=PageTarget(page:page,index:n,selection:selected,line:line)
        let menu=DocumentMenu(title:"Ryzomatic")
        menu.autoenablesItems=false
        customize?(menu,target)
        if !target.text.isEmpty {
            menu.command("Copy Selection","doc.on.doc") { DocumentMenu.copy(target.text) }
        }
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        menu.command("Fit Page","arrow.up.left.and.arrow.down.right") { view.autoScales=true }
        menu.command("Zoom In","plus.magnifyingglass",enabled:view.canZoomIn) { view.zoomIn(nil) }
        menu.command("Zoom Out","minus.magnifyingglass",enabled:view.canZoomOut) { view.zoomOut(nil) }
        return menu
    }
}
