#if NATIVE_QUIT_TEST
import AppKit
import PDFKit

// Built only into the instrumentation executable; no UI hooks ship in the DMGs.
@MainActor enum NativeQuitProbe {
    static var ready = false
    private static func workload(_ name:String, home:URL) async throws {
        let source = home.appendingPathComponent("fixture.pdf")
        guard let doc=PDFDocument(url:source), let page=doc.page(at:0) else { throw LocalError("Bad fixture") }
        print("Work started",name)
        fflush(stdout)
        switch name {
        case "inference":
            for i in 0..<100 {
                _ = try await CrossEncoder.verifier.classify("The reader indexes \(i) documents", evidence:page.string ?? "A library")
            }
        case "narration":
            let worker = try Speech.makeWorker(voice:"kokoro:auto",rate:1)
            defer { worker.stop() }
            for _ in 0..<20 { _ = try await worker.render("The library contains twenty documents.") }
        case "export":
            let reader = Narration(document:doc,page:0,selection:nil,continuous:true,ocr:{ _ in nil })
            try await Audiobook.export(reader,to:home.appendingPathComponent("test.m4a"),voice:"kokoro:auto",
                                       rate:1,dictionary:Pronunciations(),progress:{ _ in })
        case "OCR":
            try await Task.detached {
                guard let document=PDFDocument(url:source) else { throw LocalError("No fixture") }
                for n in 0..<document.pageCount {
                    if let p=document.page(at:n) { _ = try Research.scan(p) }
                }
            }.value
        case "indexing":
            let library = Library(root:home.appendingPathComponent("index"))
            _ = try library.load()
            let book = Book(name:"fixture.pdf",ext:"pdf")
            try FileManager.default.copyItem(at:source,to:library.file(book))
            _ = try await Research().index(book,in:library)
        default: throw LocalError("Unknown workload")
        }
        print("Work finished",name)
        fflush(stdout)
    }

    static func schedule() {
        guard let request = ProcessInfo.processInfo.environment["RYZOMATIC_TEST_REQUEST"] else { return }
        Task {
            for _ in 0..<500 {
                try await Task.sleep(for:.milliseconds(50))
                guard ready, let key = try? String(contentsOfFile:request,encoding:.utf8),
                      ["q","w","close","terminate"].contains(key),
                      let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width >= 1000 }) else { continue }
                if let name=ProcessInfo.processInfo.environment["RYZOMATIC_WORK"] {
                    let home=URL(fileURLWithPath:request).deletingLastPathComponent()
                    Task {
                        do { try await workload(name,home:home) }
                        catch { print("Work stopped",name,error.localizedDescription); fflush(stdout) }
                    }
                    try await Task.sleep(for:.milliseconds(300))
                    print("Worker live",OwnedWorkers.shared.hasRunningChildren)
                }
                NSApp.activate(ignoringOtherApps:true)
                window.makeKeyAndOrderFront(nil)
                try await Task.sleep(for:.milliseconds(100))
                if key == "close" || key == "terminate" {
                    print("Menu dispatch",key)
                    fflush(stdout)
                    if key == "close" { window.performClose(nil) } else { NSApp.terminate(nil) }
                    return
                }
                guard let event=NSEvent.keyEvent(with:.keyDown, location:.zero, modifierFlags:.command,
                      timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:window.windowNumber,context:nil,
                      characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:key=="q" ? 12 : 13) else { return }
                print("Menu dispatch",key)
                fflush(stdout)
                if NSApp.mainMenu?.performKeyEquivalent(with:event) != true {
                    print("Unhandled key",key)
                    fflush(stdout)
                }
                return
            }
        }
    }
}
#endif
