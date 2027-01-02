import AppKit
import PDFKit

@main @MainActor struct MenuTest {
    static func main() {
        _ = NSApplication.shared
        var box=CGRect(x:0,y:0,width:400,height:480)
        let data=NSMutableData()
        let context=CGContext(consumer:CGDataConsumer(data:data)!,mediaBox:&box,nil)!
        for n in 1...2 {
            context.beginPDFPage(nil)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current=NSGraphicsContext(cgContext:context,flipped:false)
            ("Passage on page \(n)" as NSString).draw(at:CGPoint(x:70,y:310),
                withAttributes:[.font:NSFont.systemFont(ofSize:17)])
            let face=NSFont.systemFont(ofSize:20)
            let lhs="y = x" as NSString
            lhs.draw(at:CGPoint(x:70,y:200),withAttributes:[.font:face])
            let offset=lhs.size(withAttributes:[.font:face]).width
            ("2" as NSString).draw(at:CGPoint(x:70+offset,y:211),
                                     withAttributes:[.font:NSFont.systemFont(ofSize:12)])
            ("x2" as NSString).draw(at:CGPoint(x:70,y:150),withAttributes:[.font:face])
            NSGraphicsContext.restoreGraphicsState()
            context.endPDFPage()
        }
        context.closePDF()
        let doc=PDFDocument(data:data as Data)!
        let window=NSWindow(contentRect:box,styleMask:.borderless,backing:.buffered,defer:false)
        let view=PDFView(frame:box)
        window.contentView!.addSubview(view)
        view.displayMode = .singlePage
        view.document=doc
        view.autoScales=true
        let page=doc.page(at:1)!
        let projected=FormulaText.read(page)
        print("PDF formula projection:", projected)
        precondition(projected.contains("x²") && projected.contains("x2"))
        let formula=page.selectionForLine(at:CGPoint(x:105,y:210))!
        precondition(FormulaText.read(page,selection:formula).contains("x²"))
        precondition(formula.string?.contains("x2")==true)
        view.go(to:page)
        view.layoutDocumentView()
        window.contentView!.layoutSubtreeIfNeeded()
        let selection=page.selection(for:NSRange(location:0,length:7))!
        view.setCurrentSelection(selection,animate:false)
        let bounds=selection.bounds(for:page)
        let point=CGPoint(x:bounds.midX,y:bounds.midY)
        let controller=PageMenuController()
        var called=""
        controller.customize={ menu,target in
            precondition(target.index==1 && target.page===page)
            if target.singlePage {
                menu.command("Quote","text.quote") { called=target.quotation("[2]") }
            }
            menu.command("Page","book.closed") { called="page" }
            menu.citations(target,marker:"[2]")
        }
        func menu(_ point:CGPoint,_ type:NSEvent.EventType = .rightMouseDown,
                  _ flags:NSEvent.ModifierFlags = []) -> NSMenu? {
            let location=view.convert(view.convert(point,from:page),to:nil)
            let event=NSEvent.mouseEvent(with:type,location:location,modifierFlags:flags,timestamp:0,
                windowNumber:window.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
            return controller.menu(for:event,in:view)
        }
        precondition(menu(point,.leftMouseDown)==nil)
        let selected=menu(point)!
        precondition(selected.item(withTitle:"Copy Quote with Citation") != nil)
        precondition(selected.item(at:0)?.title=="Quote" && selected.item(withTitle:"Copy Selection") != nil)
        selected.performActionForItem(at:0)
        precondition(called=="\u{201c}Passage\u{201d} [2]")
        let blank=menu(CGPoint(x:220,y:120),.leftMouseDown,.control)!
        precondition(blank.item(withTitle:"Copy Quote with Citation")==nil && blank.item(withTitle:"Copy Page Citation") != nil)
        precondition(blank.item(at:0)?.title=="Page" && blank.item(withTitle:"Copy Selection")==nil)
        blank.performActionForItem(at:0)
        precondition(called=="page")
        precondition(menu(CGPoint(x:-100,y:120))==nil)
        print("PASS PDF secondary clicks, Control-click, selection bounds, clicked page and action dispatch")
    }
}
