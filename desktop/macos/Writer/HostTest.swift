import WebKit
import PDFKit

struct LocalError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

@main struct WriterCheck {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                // --bundle opens the page as the app does, from its own resources.
                let bundled = CommandLine.arguments[1] == "--bundle"
                if bundled {
                    let url = Bundle.main.resourceURL!.appendingPathComponent("Writer/writer.html")
                    print("Bundle URL equals its absolute URL:",url == url.absoluteURL,"base",url.baseURL?.path ?? "none")
                }
                let host = bundled ? WriterHost() : WriterHost(file:URL(fileURLWithPath:CommandLine.arguments[1]).standardizedFileURL)
                let window = NSWindow(contentRect:NSRect(x:0,y:0,width:900,height:600),
                                      styleMask:[.titled],backing:.buffered,defer:false)
                window.contentView = host.web
                @MainActor func load(_ bytes: Data?,template:String = "") async throws {
                    host.open(data:bytes,text:"# Research\nA test document.",title:"Test",template:template)
                    for _ in 0..<300 {
                        if host.ready || !host.error.isEmpty { break }
                        try await Task.sleep(for:.milliseconds(50))
                    }
                    guard host.ready else { throw LocalError("Load failed: "+host.error) }
                }
                try await load(nil)
                let first = try await host.flush()
                guard first.text.contains("Research") else { throw LocalError("Missing body") }
                var review=""
                host.reviseSelection={ review=$0 }
                let handled=try await host.web.callAsyncJavaScript("""
                    const line=[...document.querySelectorAll('[data-dxw-item-kind="text"]')]
                        .find(e=>e.textContent.includes('Research'))
                    const rect=line.getBoundingClientRect()
                    const event=new MouseEvent('contextmenu',{bubbles:true,cancelable:true,button:2,
                        clientX:rect.x+rect.width/2,clientY:rect.y+rect.height/2})
                    line.dispatchEvent(event)
                    const button=document.querySelector('[data-dxw-text-context-menu] button')
                    if (!event.defaultPrevented || !button?.textContent.startsWith('Revise Selection')) return false
                    button.click()
                    return true
                    """,arguments:[:],in:nil,contentWorld:.page)
                for _ in 0..<20 where review.isEmpty { try await Task.sleep(for:.milliseconds(25)) }
                guard handled as? Bool == true,review=="Research" else { throw LocalError("Wrong menu selection: "+review) }
                print("Writer WebKit: custom menu delivered the selected word for review")
                try await load(first.data)
                let second = try await host.flush()
                guard second.text == first.text else { throw LocalError("Save/reopen failed") }
                let pdf = try await host.pdf()
                guard let doc = PDFDocument(data:pdf), doc.string?.contains("Research") == true else {
                    throw LocalError("Missing PDF text")
                }
                print("Writer WebKit: saved, reopened, PDF text verified",doc.pageCount)
                try await load(nil,template:"Dissertation")
                let dissertation = try await host.flush()
                let thesisPDF = try await host.pdf()
                guard let thesis = PDFDocument(data:thesisPDF), thesis.pageCount == dissertation.pages,
                      thesis.pageCount >= 8, thesis.page(at:0)?.string?.contains("Abstract") == true,
                      thesis.page(at:thesis.pageCount-1)?.string?.contains("Appendices") == true else {
                    throw LocalError("Incomplete dissertation PDF")
                }
                print("Writer WebKit: dissertation PDF page count and first/last text verified",thesis.pageCount)
                if CommandLine.arguments.count>2 {
                    let fixture=URL(fileURLWithPath:CommandLine.arguments[2])
                    try await load(Data(contentsOf:fixture))
                    let draft=try await host.flush()
                    guard draft.text.contains("experiments were repeated twice [@smith2020]"),
                          let uris=try await host.perform("zoteroURIs") as? [String],
                          uris==["http://zotero.org/users/12345/items/ABCDEFGH"] else {
                        throw LocalError("Missing linked reference or accepted text")
                    }
                    try await load(draft.data)
                    let proof=try await host.pdf()
                    guard let output=PDFDocument(data:proof)?.string, output.contains("Smith"),
                          output.contains("2021"), !output.contains("ZOTERO_ITEM") else {
                        throw LocalError("Missing display result or exposed field code in PDF")
                    }
                    print("Writer WebKit: linked field, tracked revision and rendered citation verified")
                }
                host.closePage()
                exit(0)
            } catch {
                print(error)
                exit(1)
            }
        }
        app.run()
    }
}
