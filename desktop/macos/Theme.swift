import SwiftUI
import AppKit

// One place for the app's colors. Menus, popovers and sheets open in windows
// of their own: they follow NSApp, not modifiers on the reader's view tree.
enum Theme {
    static let choices = ["System","Light","Dark","Sepia"]
    // Keep in step with Accent.xcassets and the variables in Writer/writer.css.
    static let accent = NSColor(name:"RyzomaticAccent") { appearance in
        appearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua
            ? NSColor(srgbRed:0.184,green:0.604,blue:0.51,alpha:1)
            : NSColor(srgbRed:0.12,green:0.49,blue:0.41,alpha:1)
    }
    static let tint = Color(nsColor:accent)

    // Sepia is the light appearance with a wash over each window's content.
    static func appearance(_ name:String) -> NSAppearance? {
        switch name {
        case "Dark": NSAppearance(named:.darkAqua)
        case "Light","Sepia": NSAppearance(named:.aqua)
        default: nil
        }
    }
    @MainActor static func apply(_ name:String) {
        NSApplication.shared.appearance = appearance(name)
    }
    // AppKit reads this when NSApplication is created, so call it before that.
    static func claimAccent() {
        // -2 selects Multicolor for this app only, so AppKit uses AccentColor
        // from Assets.car even if System Settings has another accent. macOS
        // does not document the value; if it is ignored, menus use that accent.
        UserDefaults.standard.set(-2,forKey:"AppleAccentColor")
    }
    @MainActor static func launch() {
        apply(UserDefaults.standard.string(forKey:"appearance") ?? "System")
    }
}

private struct Themed: ViewModifier {
    @AppStorage("appearance") private var appearance = "System"
    func body(content:Content) -> some View {
        content.tint(Theme.tint)
            .overlay { if appearance == "Sepia" { Color.orange.opacity(0.10).allowsHitTesting(false) } }
    }
}
extension View {
    /// Apply once to the root of every window, sheet and popover.
    func themed() -> some View { modifier(Themed()) }
}
