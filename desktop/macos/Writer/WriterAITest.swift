import WebKit

// Opt-in macOS integration test. Only the synthetic manuscript reaches Apple.
@main @MainActor struct WriterAITest {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task {
            do { try await check(); exit(0) }
            catch { print(error); exit(1) }
        }
        app.run()
    }
    static func check() async throws {
        let host = WriterHost(file:URL(fileURLWithPath:CommandLine.arguments[1]).standardizedFileURL)
        let window = NSWindow(contentRect:NSRect(x:0,y:0,width:940,height:580),styleMask:[.titled],backing:.buffered,defer:false)
        window.contentView = host.web
        defer { host.closePage() }
        let original = "The experiments was repeated twice [@smith2020, p. 2]."
        func load(_ bytes:Data? = nil) async throws {
            host.open(data:bytes,text:original,title:"Example")
            for _ in 0..<300 where !host.ready && host.error.isEmpty {
                try await Task.sleep(for:.milliseconds(50))
            }
            guard host.ready else { throw LocalError("WebKit not ready: "+host.error) }
        }
        try await load()
        _ = try await host.web.callAsyncJavaScript("""
            const word = document.querySelector('article [data-dxw-item-kind="text"]')
            const rect = word.getBoundingClientRect()
            word.dispatchEvent(new MouseEvent('contextmenu',{bubbles:true,cancelable:true,button:2,
                clientX:rect.x+rect.width/2,clientY:rect.y+rect.height/2}))
            const buttons = document.querySelectorAll('[data-dxw-text-context-menu] button')
            Array.from(buttons).find(b=>b.textContent.startsWith('Select all')).click()
            """,arguments:[:],in:nil,contentWorld:.page)
        let target = try await host.revisionTarget()
        guard target.ticket != nil, target.text == original else { throw LocalError("Incorrect selection: "+target.text) }
        try await host.flush()
        let generator = AppleGenerator()
        let client = Ollama(native:generator)
        let edit = try await client.revisePassage(target.text,action:"Proofread",model:generator.name)
        try WriterPassage(original).validate(edit)
        guard edit == "The experiments were repeated twice [@smith2020, p. 2]." else {
            throw LocalError("Unexpected proposal: "+edit)
        }
        try await host.replace(original,with:edit,ticket:target.ticket)
        let saved = try await host.flush()
        guard saved.revisions > 0, saved.text==edit else { throw LocalError("Missing tracked correction") }
        try await load(saved.data)
        let reopened = try await host.flush()
        guard reopened.text==edit else { throw LocalError("Lost correction after reopening") }
        print("PASS WebKit selection, Apple proofreading, protected citation, tracked replacement, DOCX reopen")
    }
}
