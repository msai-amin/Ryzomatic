#if NATIVE_QUIT_TEST
import AppKit

// Built only into the instrumentation executable; no UI hooks ship in the DMGs.
@MainActor enum NativeQuitProbe {
    static func schedule() {
        guard let request = ProcessInfo.processInfo.environment["RYZOMATIC_TEST_REQUEST"] else { return }
        Task {
            for _ in 0..<500 {
                try await Task.sleep(for:.milliseconds(50))
                guard let key = try? String(contentsOfFile:request,encoding:.utf8),
                      key=="q" || key=="w",
                      let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width >= 1000 }) else { continue }
                NSApp.activate(ignoringOtherApps:true)
                window.makeKeyAndOrderFront(nil)
                try await Task.sleep(for:.milliseconds(100))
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
