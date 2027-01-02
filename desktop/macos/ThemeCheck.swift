import SwiftUI
import PDFKit

// Opens real menus in each theme and checks the colors macOS gives them.
// Run inside a bundle that has Info.plist and Assets.car (see check-theme.sh).
@main @MainActor struct ThemeCheck {
    static func rgb(_ color:NSColor,_ appearance:NSAppearance) -> [Int] {
        var result=[Int]()
        appearance.performAsCurrentDrawingAppearance {
            let c=color.usingColorSpace(.sRGB)!
            result=[c.redComponent,c.greenComponent,c.blueComponent].map { Int(($0*255).rounded()) }
        }
        return result
    }
    static func near(_ a:[Int],_ b:[Int]) -> Bool { zip(a,b).allSatisfy { abs($0-$1)<=6 } }

    static func main() {
        // The delegate adaptor in the app also runs this after NSApp exists.
        let app=NSApplication.shared
        Theme.launch()
        app.setActivationPolicy(.regular)
        let args=CommandLine.arguments
        if args.count>1, args[1]=="--accent" {
            let light=NSAppearance(named:.aqua)!
            print("accent",rgb(.controlAccentColor,light),"want",rgb(Theme.accent,light))
            exit(near(rgb(.controlAccentColor,light),rgb(Theme.accent,light)) ? 0 : 3)
        }
        let window=NSWindow(contentRect:NSRect(x:120,y:160,width:620,height:520),styleMask:[.titled],backing:.buffered,defer:false)
        window.contentView=NSHostingView(rootView:VStack(spacing:14) {
            Text("Ryzomatic").font(.headline)
            Toggle("Continuous reading",isOn:.constant(true))
            Picker("View",selection:.constant(0)) { Text("Read").tag(0); Text("Write").tag(1) }.pickerStyle(.segmented)
            Button("Proofread") {}.buttonStyle(.borderedProminent)
            Spacer()
        }.padding(30).frame(maxWidth:.infinity,maxHeight:.infinity).background(.background).themed())
        window.makeKeyAndOrderFront(nil)
        app.activate(ignoringOtherApps:true)
        Task {
            for name in Theme.choices {
                UserDefaults.standard.set(name,forKey:"appearance")
                Theme.apply(name)
                try? await Task.sleep(for:.milliseconds(500))
                let menu=DocumentMenu(title:"Ryzomatic")
                menu.autoenablesItems=false
                for (title,icon) in [("Ask About Selection","bubble.left.and.bubble.right"),("Read Selection Aloud","speaker.wave.2"),
                    ("Annotate Selection...","highlighter"),("Copy Quote with Citation","text.quote")] { menu.command(title,icon) {} }
                let dark = { (a:NSAppearance) in a.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua }
                let want = name == "System" ? dark(app.effectiveAppearance) : name == "Dark"
                precondition(dark(app.effectiveAppearance)==want && dark(window.effectiveAppearance)==want)
                precondition(dark(menu.effectiveAppearance)==want,"Menu does not follow \(name)")
                precondition(near(rgb(.controlAccentColor,menu.effectiveAppearance),rgb(Theme.accent,menu.effectiveAppearance)),
                             "Accent \(rgb(.controlAccentColor,menu.effectiveAppearance)) in \(name)")
                print("PASS",name,"window and menu",want ? "dark" : "light","accent",rgb(.controlAccentColor,menu.effectiveAppearance))
                guard args.count>1 else { continue }
                let output=args[1]+"/native-\(name).png"
                // Menu tracking blocks this loop, so capture from another thread.
                DispatchQueue.global().asyncAfter(deadline:.now()+1.2) {
                    for down in [true,false] { CGEvent(keyboardEventSource:nil,virtualKey:125,keyDown:down)?.post(tap:.cghidEventTap) }
                    Thread.sleep(forTimeInterval:0.6)
                    let p=Process()
                    p.executableURL=URL(fileURLWithPath:"/usr/sbin/screencapture")
                    p.arguments=["-x",output]
                    try? p.run(); p.waitUntilExit()
                    RunLoop.main.perform(inModes:[.eventTracking,.common]) { MainActor.assumeIsolated { menu.cancelTracking() } }
                }
                menu.popUp(positioning:nil,at:NSPoint(x:200,y:260),in:window.contentView)
            }
            exit(0)
        }
        app.run()
    }
}
