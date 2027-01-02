import SwiftUI
import UniformTypeIdentifiers

struct ModelManager: View {
    let client: Ollama
    @Binding var active: String
    @Binding var profiles: Data
    @Environment(\.dismiss) private var dismiss
    @State private var inventory: [Ollama.Model] = []
    @State private var running: [Ollama.Model] = []
    @State private var selected: String?
    @State private var profile = ModelProfile()
    @State private var maximum: Int?
    @State private var busy = ""
    @State private var failure = ""
    @State private var pending: URL?
    @State private var label = ""
    @State private var confirmRemove = false
    @State private var importing: Task<Void, Never>?
    private var choice: Ollama.Model? { inventory.first { $0.name == selected } }
    private var loaded: Ollama.Model? { running.first { $0.name == selected } }
    private var used: Int64 { running.reduce(0) { $0 + ($1.size ?? 0) } }
    private func key(_ name: String) -> String { ModelProfile.key(name, bundled: client.bundled, studio: client.studio) }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("Model manager", systemImage: "cpu").font(.title2.bold())
                Text(client.bundled ? "My GGUF library" : client.studio ? "LM Studio" : "External Ollama").foregroundStyle(.secondary)
                Spacer()
                Button { Task { await refresh() } } label: { Image(systemName: "arrow.clockwise") }.help("Refresh models")
                if client.bundled {
                    Button(action: chooseFile) { Label("Import GGUF…", systemImage: "square.and.arrow.down") }
                }
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }.disabled(!busy.isEmpty)
            Divider()
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Local models · \(inventory.count)").font(.headline)
                    List(inventory, selection: $selected) { model in
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(model.name).lineLimit(2).fontWeight(.medium)
                                Text([model.details?.parameter_size, model.size.map(Hardware.bytes)].compactMap { $0 }
                                    .joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if running.contains(where: { $0.name == model.name }) {
                                Image(systemName: "memorychip").help("Loaded in memory")
                            }
                            if active == model.name { Image(systemName: "checkmark.circle.fill").help("Active model") }
                        }.padding(.vertical, 6).tag(model.name)
                    }.listStyle(.bordered).disabled(!busy.isEmpty)
                    if client.studio {
                        Text("\(running.count) loaded in LM Studio").foregroundStyle(.secondary)
                    } else {
                        Text("Model memory").font(.headline)
                        ProgressView(value: min(Double(used) / Double(Hardware.ram), 1))
                        Text("\(Hardware.bytes(used)) loaded · \(Hardware.bytes(Hardware.ram)) RAM")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if !running.isEmpty && !client.studio {
                        let gpu = running.reduce(Int64(0)) { $0 + ($1.size_vram ?? 0) }
                        Text("\(Hardware.bytes(gpu)) GPU allocation · \(running.count) loaded")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.frame(width: 252)
                Divider()
                if let item = choice { details(item).disabled(!busy.isEmpty) }
                else { ContentUnavailableView("No local model selected", systemImage: "cpu") }
            }
            Divider()
            HStack {
                if !busy.isEmpty {
                    ProgressView().controlSize(.small)
                    Text(busy)
                    if importing != nil { Button("Cancel import") { importing?.cancel() } }
                } else {
                    Text("Active · \(active.isEmpty ? "None" : active)").foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("Reset settings") { profile = ModelProfile() }.disabled(choice == nil || !busy.isEmpty)
                Button("Apply and use", action: apply).buttonStyle(.borderedProminent)
                    .disabled(choice == nil || !busy.isEmpty || (!client.studio && profile.context > (maximum ?? Int.max)))
            }
        }.padding(20).frame(width: 812, height: 550)
        .interactiveDismissDisabled(!busy.isEmpty)
        .task {
            await refresh()
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(4))
                    if busy.isEmpty { running = try await client.inventory(running: true) }
                } catch { if !Task.isCancelled { running = [] } }
            }
        }
        .task(id: selected) {
            maximum = nil
            guard let selected else { return }
            profile = ModelProfile.decode(profiles)[key(selected)] ?? ModelProfile()
            let limit = try? await client.maxContext(selected)
            if !Task.isCancelled { maximum = limit }
        }
        .alert("Model manager", isPresented: Binding(get: { !failure.isEmpty }, set: { if !$0 { failure = "" } })) {
            Button("OK") { failure = "" }
        } message: { Text(failure) }
        .sheet(isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } })) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Import local model").font(.headline)
                Text(pending?.lastPathComponent ?? "").lineLimit(2)
                TextField("Model name", text: $label).textFieldStyle(.roundedBorder)
                Text((try? Ollama.importName(label)) ?? "Invalid model name").font(.caption).foregroundStyle(.secondary)
                HStack {
                    Spacer()
                    Button("Cancel") { pending = nil }.keyboardShortcut(.cancelAction)
                    Button("Import", action: importFile).keyboardShortcut(.defaultAction).disabled((try? Ollama.importName(label)) == nil)
                }
            }.padding(20).frame(width: 420).themed()
        }
        .confirmationDialog("Remove \(selected ?? "") from Ryzomatic? The original file will be kept.",
            isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove model", role: .destructive) { perform("Removing model…", remove: true) }
        }
    }

    private func details(_ item: Ollama.Model) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(item.name).font(.title3.bold()).lineLimit(1).help(item.name)
            Text([item.details?.family, item.details?.quantization_level, item.size.map(Hardware.bytes),
                  maximum.map { "\($0.formatted()) tokens max" }].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(.secondary).font(.callout)
            HStack {
                if let loaded {
                    if client.studio {
                        Text("Loaded in LM Studio").font(.callout)
                    } else {
                        Text("\(Hardware.bytes(loaded.size ?? 0)) resident").font(.callout)
                        if let context = loaded.context_length { Text("\(context) ctx").font(.caption) }
                    }
                } else { Text("Not loaded").foregroundStyle(.secondary) }
                Spacer()
                if client.bundled {
                    Button(loaded == nil ? "Load" : "Unload") { perform(loaded == nil ? "Loading model…" : "Unloading model…") }
                        .disabled(loaded == nil && profile.context > (maximum ?? Int.max))
                    if Ollama.removable(item.name) {
                        Button { confirmRemove = true } label: { Image(systemName: "trash") }.help("Remove import")
                    }
                }
            }
            Divider()
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                if !client.studio {
                    GridRow {
                        Text("Context")
                        Picker("Context", selection: $profile.context) {
                            ForEach([2048, 4096, 8192, 16384, 32768, 65536], id: \.self) { n in
                                Text("\(n.formatted()) tokens").tag(n).disabled(n > (maximum ?? Int.max))
                            }
                        }.labelsHidden()
                    }
                }
                GridRow {
                    Text("Max output")
                    Stepper("\(profile.limit) tokens", value: $profile.limit, in: 128...min(4096, profile.context / 2), step: 128)
                }
                GridRow {
                    Text("Temperature")
                    Slider(value: $profile.temperature, in: 0...1.5, step: 0.05)
                    Text(profile.temperature.formatted(.number.precision(.fractionLength(2)))).monospacedDigit()
                }
                GridRow {
                    Text("Top P")
                    Slider(value: $profile.topP, in: 0.05...1, step: 0.05)
                    Text(profile.topP.formatted(.number.precision(.fractionLength(2)))).monospacedDigit()
                }
                if !client.studio {
                    GridRow {
                        Text("Keep loaded")
                        Picker("Keep loaded", selection: $profile.minutes) {
                            Text("Unload after reply").tag(0)
                            ForEach([5, 15, 30, 60], id: \.self) { Text("\($0) minutes").tag($0) }
                        }.labelsHidden()
                    }
                }
            }.onChange(of: profile.context) { profile.limit = min(profile.limit, profile.context / 2) }
            Divider()
            if !client.studio && profile.context > (maximum ?? Int.max) {
                Text("Select a context within this model’s limit.").foregroundStyle(.orange)
            } else {
                Label(Hardware.guidance(ram: Hardware.ram, size: item.size ?? 0, context: profile.context),
                      systemImage: "memorychip").font(.callout).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func refresh() async {
        do {
            inventory = try await client.inventory()
            running = try await client.inventory(running: true)
            if !inventory.contains(where: { $0.name == selected }) {
                selected = inventory.first { $0.name == active }?.name ?? inventory.first?.name
            }
        } catch { if !Task.isCancelled { failure = error.localizedDescription } }
    }
    private func apply() {
        guard let selected else { return }
        var values = ModelProfile.decode(profiles)
        values[key(selected)] = profile
        do {
            profiles = try JSONEncoder().encode(values)
            active = selected
            dismiss()
        } catch { failure = error.localizedDescription }
    }
    private func perform(_ message: String, remove: Bool = false) {
        guard let selected else { return }
        let load = loaded == nil
        busy = message
        Task {
            defer { busy = "" }
            do {
                if remove {
                    if !load { try await client.residency(selected, load: false, profile: profile) }
                    try await client.removeImport(selected)
                    if active == selected { active = "" }
                    var values = ModelProfile.decode(profiles)
                    values[key(selected)] = nil
                    profiles = try JSONEncoder().encode(values)
                } else { try await client.residency(selected, load: load, profile: profile) }
                await refresh()
            } catch { failure = error.localizedDescription }
        }
    }
    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "gguf") ?? .data]
        guard panel.runModal() == .OK, let file = panel.url else { return }
        label = file.deletingPathExtension().lastPathComponent
        pending = file
    }
    private func importFile() {
        guard let file = pending else { return }
        pending = nil
        busy = "Importing GGUF…"
        importing = Task {
            defer { busy = ""; importing = nil }
            do {
                let name = try await client.importFile(file, label: label)
                await refresh()
                selected = name
            } catch { if !Task.isCancelled { failure = error.localizedDescription } }
        }
    }
}
