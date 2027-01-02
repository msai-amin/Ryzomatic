import SwiftUI

struct ProviderPicker: View {
    @Binding var selection: AIProvider
    @Binding var appleIssue: String?
    var body: some View {
        Picker("AI provider",selection:$selection) {
            ForEach(AIProvider.allCases.filter { $0 != .builtIn || Offline.available },id:\.self) { option in
                Text(option.title).tag(option)
            }
        }.onChange(of:selection) { appleIssue = AppleGenerator().unavailable }
    }
}

struct CareView: View {
    let library: Library
    let books: [Book]
    let desk: Workspace
    @Binding var preference: AIProvider
    @Binding var appleIssue: String?
    @Binding var server: Process?
    let restart: () -> Void
    var finishSetup: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @AppStorage("onboard091") private var onboard = false
    @AppStorage("ownOllamaPort") private var ownPort = 11434
    @AppStorage("lmStudioPort") private var studioPort = 1234
    @State private var portText = ""
    @AppStorage("strictAcademic") private var strict = false
    @AppStorage("strictAcademic30") private var strict30 = false
    @AppStorage("strictAcademic29") private var strict29 = false
    @AppStorage("strictAcademic28") private var strict28 = false
    @AppStorage("strictAcademic27") private var strict27 = false
    @AppStorage("dailyCopies") private var daily = true
    @AppStorage("readingContrast") private var contrast = false
    @AppStorage("accessibleReading") private var accessible = false
    @AppStorage("easyRead") private var easy = false
    @AppStorage("interfaceSize") private var size = 14.0
    @AppStorage("quietMotion") private var quiet = false
    @AppStorage("lowImpact") private var lowImpact = true
    @AppStorage("inspectorVisible") private var inspector = true
    @AppStorage("sidebarVisible") private var sidebar = true
    @State private var busy = false
    @State private var result = ""
    @State private var tab = 0
    @State private var restore: URL?
    @State private var job: Task<Void,Never>?
    private func folder(_ start: URL? = nil) -> URL? {
        let picker = NSOpenPanel()
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.canCreateDirectories = true
        picker.directoryURL = start
        return picker.runModal() == .OK ? picker.url : nil
    }
    private func run(_ title: String, _ work: @escaping @Sendable () throws -> String) {
        busy = true
        result = title
        let worker = Task.detached(priority: .utility, operation: work)
        job = Task {
            defer { busy = false; job = nil }
            do { result = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() }) }
            catch { result = error.localizedDescription }
        }
    }
    private func backup(_ destination: URL) {
        run("Copying and checking documents…") { [library, books, desk] in
            let url = try Maintenance.snapshot(library, books: books, desk: desk, into: destination)
            return "Verified backup: " + url.path
        }
    }
    private func check(_ repair: Bool) {
        let store = Offline.cache(Offline.home)
        let original = server
        if repair && original?.isRunning == true { original?.terminate() }
        run("Checking bundled files and local models…") {
            if repair {
                defer { Task { @MainActor in restart() } }
                for _ in 0..<100 where original?.isRunning == true { Thread.sleep(forTimeInterval: 0.1) }
                guard original?.isRunning != true else { throw LocalError("Server still active. Retry when idle.") }
                let count = try Maintenance.verifyModels(root: Offline.root, cache: store, repair: true)
                return "\(count) bundled files verified. Model cache repaired."
            }
            let count = try Maintenance.verifyModels(root: Offline.root, cache: store, repair: false)
            return Offline.includesModels ? "\(count) bundled files and model cache verified." : "\(count) offline files verified."
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(onboard ? "Settings and maintenance" : "Set up Ryzomatic").font(.title2.bold())
            Picker("Category", selection: $tab) {
                Text("Device").tag(0)
                Text("Workspace").tag(1)
                Text("Backups").tag(2)
            }.pickerStyle(.segmented).labelsHidden().disabled(busy)
            Form {
                if tab == 0 {
                    Section("Apple Silicon · " + (Offline.pro ? "Research Pro" : "Standard")) {
                        LabeledContent("Unified memory", value: ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
                        Toggle("Strict Academic Mode", isOn: $strict)
                            .help("Return verbatim evidence or abstain. Free-form AI drafting is disabled.")
                        if strict {
                            Picker("Verification", selection: Binding(get: { strict30 ? 30 : strict29 ? 29 : strict28 ? 28 : (strict27 ? 27 : 26) }, set: { strict30 = $0 == 30; strict29 = $0 == 29; strict28 = $0 == 28; strict27 = $0 == 27 })) {
                                Text("2.6").tag(26)
                                Text("2.7").tag(27)
                                Text("2.8 Preview").tag(28)
                                Text("2.9 Preview").tag(29)
                                Text("3.0 Preview").tag(30)
                            }.pickerStyle(.segmented).disabled(!Offline.available)
                        }
                        ProviderPicker(selection:$preference,appleIssue:$appleIssue)
                        if preference == .local || preference == .studio {
                            let port = preference == .studio ? $studioPort : $ownPort
                            HStack {
                                Text("127.0.0.1:")
                                TextField("Port",text:$portText).frame(width:75)
                                    .onAppear { portText=String(port.wrappedValue) }
                                    .onChange(of:preference) { portText=String(port.wrappedValue) }
                                Button("Apply") {
                                    if let value=Int(portText), (1024...65535).contains(value) { port.wrappedValue=value }
                                }.disabled(!(1024...65535).contains(Int(portText) ?? 0) || portText==String(port.wrappedValue))
                            }
                        }
                        if preference == .automatic || preference == .apple {
                            HStack {
                                Text(appleIssue ?? "Apple Intelligence available on device")
                                    .font(.callout).foregroundStyle(.secondary)
                                Spacer()
                                Button { appleIssue = AppleGenerator().unavailable } label: { Image(systemName:"arrow.clockwise") }
                                    .help("Refresh Apple Intelligence availability")
                            }
                        }
                        Toggle("Reduce indexing load on battery saver or high heat", isOn: $lowImpact)
                        HStack {
                            Button("Verify offline files") { check(false) }
                            if Offline.includesModels { Button("Repair model cache") { check(true) } }
                        }.disabled(!Offline.available)
                    }
                } else if tab == 1 {
                    Toggle("Library sidebar", isOn: $sidebar)
                    Toggle("Inspector", isOn: $inspector)
                    Slider(value: $size, in: 13...19, step: 1) { Text("Interface text · \(Int(size)) pt") }
                    Toggle("Text reading view", isOn: $accessible)
                    Toggle("High contrast", isOn: $contrast)
                    Toggle("Wider character and line spacing", isOn: $easy).onChange(of: easy) { if easy { accessible = true } }
                    Toggle("Reduce motion", isOn: $quiet)
                } else {
                    Toggle("Daily local snapshot at launch · keep three", isOn: $daily)
                    HStack {
                        Button("Back up now") { backup(library.root.appendingPathComponent("Manual")) }
                        Button("Export library…") { if let url = folder() { backup(url) } }
                        Button("Import or restore…") { restore = folder(library.root) }
                    }
                    HStack {
                        Button("Verify backup…") {
                            if let url = folder(library.root) {
                                run("Checking backup…") { "Verified \(try Maintenance.verify(url).count) files." }
                            }
                        }
                        Button("Storage usage") { run("Checking storage…") { [library, books] in try Maintenance.storage(library, books: books, compact: false) } }
                        Button("Share duplicate blocks") { run("Checking identical files…") { [library, books] in try Maintenance.storage(library, books: books, compact: true) } }
                    }
                    Button("Show active library") { NSWorkspace.shared.open(library.root) }
                    if library.root != Maintenance.base {
                        Button("Use original library on next launch") {
                            UserDefaults.standard.removeObject(forKey: "librarySlot")
                            result = "Restart to open the original library."
                        }
                    }
                }
            }.formStyle(.grouped).disabled(busy)
            HStack {
                if busy { ProgressView().controlSize(.small) }
                Text(result).textSelection(.enabled).font(.callout).lineLimit(4)
                Spacer()
                if busy { Button("Cancel") { job?.cancel() } }
                else {
                    if let finishSetup, tab < 2 {
                        Button("Skip setup") { onboard = true; finishSetup() }
                            .keyboardShortcut(.cancelAction)
                    }
                    Button(!onboard && tab < 2 ? "Next" : "Done") {
                        if !onboard && tab < 2 { tab += 1 }
                        else {
                            onboard = true
                            if let finishSetup { finishSetup() } else { dismiss() }
                        }
                    }.keyboardShortcut(.defaultAction)
                }
            }
        }.padding(20).frame(width: 620, height: 490).interactiveDismissDisabled(busy)
        .confirmationDialog("Verify this backup and open a separate restored library on next launch? The current library stays intact.",
            isPresented: Binding(get: { restore != nil }, set: { if !$0 { restore = nil } }), titleVisibility: .visible) {
            Button("Restore") {
                if let source = restore {
                    run("Validating and restoring…") {
                        let id = try Maintenance.restore(source, into: Maintenance.base.appendingPathComponent("Libraries"))
                        UserDefaults.standard.set(id.uuidString, forKey: "librarySlot")
                        return "Restored and verified. Restart Ryzomatic to switch libraries."
                    }
                }
            }
        }
    }
}
