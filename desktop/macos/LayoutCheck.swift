import SwiftUI

@main struct LayoutCheck {
    @MainActor static func main() async throws {
        let app = NSApplication.shared
        guard let home = ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"],
              Maintenance.base.path.contains(home), !FileManager.default.fileExists(atPath: Maintenance.base.path)
        else { throw LocalError("A fresh disposable home is required.") }
        let library = Maintenance.active
        _ = try library.load()
        let book = Book(name: "Reading and recall.txt", ext: "txt")
        try "Daily reading improved recall.".write(to: library.file(book), atomically: true, encoding: .utf8)
        try library.save([book])
        UserDefaults.standard.set(true, forKey: "onboard091")
        UserDefaults.standard.set(false, forKey: "dailyCopies")
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1020, height: 640),
                             styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        let view = NSHostingView(rootView: Reader().frame(minWidth: 1020, minHeight: 640))
        window.contentView = view
        window.orderFront(nil)
        defer { window.orderOut(nil) }
        for (width,height,dark) in [(1020,640,false),(1320,830,true),(1440,900,false)] {
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            window.setContentSize(NSSize(width: width, height: height))
            try await Task.sleep(for: .milliseconds(500))
            view.layoutSubtreeIfNeeded()
            guard view.bounds.width >= CGFloat(width)-1, view.bounds.height >= CGFloat(height)-1,
                  let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw LocalError("Window layout failed") }
            view.cacheDisplay(in: view.bounds, to: image)
            var samples = Set<Int>()
            for x in stride(from: 0, to: image.pixelsWide, by: 11) {
                for y in stride(from: 0, to: image.pixelsHigh, by: 11) {
                    if let c = image.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) { samples.insert(Int(c.greenComponent*255)) }
                }
            }
            guard samples.count >= 8 else { throw LocalError("Blank render") }
            print("METRIC rendered", width, height, dark ? "dark" : "light", samples.count, "intensity levels")
        }
        app.stop(nil)
    }
}
