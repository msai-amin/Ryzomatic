import SwiftUI

@main
struct RyzomaticApp: App {
    @StateObject private var model = ReaderModel()
    @Environment(\.scenePhase) private var scene
    var body: some Scene {
        WindowGroup {
            RootView(model: model, ink: model.ink)
                .task { await model.start() }
                .onOpenURL { url in
                    Task { await model.start(); await model.add([url]) }
                }
                .onChange(of: scene) { if scene != .active { model.flush() } }
        }
    }
}

struct RootView: View {
    @ObservedObject var model: ReaderModel
    @ObservedObject var ink: InkController
    private let tint = Color(red: 0.12, green: 0.49, blue: 0.41)
    var body: some View {
        NavigationSplitView {
            LibraryView(model: model)
        } detail: {
            switch model.phase {
            case .opening: ProgressView("Opening library")
            case .failed:
                ContentUnavailableView("Library unavailable", systemImage: "exclamationmark.triangle",
                                       description: Text("Your files were left unchanged. Close and reopen the app to try again."))
            case .ready: ReaderView(model: model, ink: ink, speech: model.speech)
            }
        }
        .tint(tint)
        .alert("Ryzomatic", isPresented: Binding(get: { model.problem != nil }, set: { if !$0 { model.problem = nil } })) {
            Button("OK") {}
        } message: { Text(model.problem ?? "") }
    }
}
