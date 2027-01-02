import SwiftUI

struct ReviewStudio: View {
    let books: [Book]
    let indexed: Set<UUID>
    @Binding var desk: Workspace
    let engine: Research
    let client: Ollama
    let model: String?
    let initialScope: Set<UUID>
    let reveal: (Evidence) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastReview") private var current = ""
    @State private var mode = Review.Mode.literature
    @State private var question = ""
    @State private var chosen: Set<UUID> = []
    @State private var shelf: UUID?
    @State private var filter = ""
    @State private var progress = ""
    @State private var job: Task<Void, Never>?
    @State private var errorText = ""
    @State private var deleting = false
    @State private var matrix = false
    @State private var editing: Review.Section?
    @State private var editingNotes = false
    @State private var initialized = false
    private var saved: [Review] { desk.reviews ?? [] }
    private var report: Review? { saved.first { $0.id.uuidString == current } }
    private var candidates: [Book] {
        let ids = shelf.map { desk.members($0) }
        return books.filter { book in
            (ids?.contains(book.id) ?? true) && (filter.isEmpty || book.title.localizedCaseInsensitiveContains(filter))
        }
    }
    private var ready: Bool {
        model != nil && chosen.count > 1 && chosen.isSubset(of: indexed) &&
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Label("Review Studio", systemImage: "books.vertical").font(.title2.bold())
                Button { configure(nil) } label: {
                    Label("New review", systemImage: "plus").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                Text("Saved · \(saved.count)").font(.callout.bold()).foregroundStyle(.secondary)
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(saved) { item in
                            Button { current = item.id.uuidString; matrix = false } label: {
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(item.question).fontWeight(.medium).lineLimit(3).multilineTextAlignment(.leading)
                                    Text(item.mode.rawValue).font(.caption).foregroundStyle(.secondary)
                                    Text(item.created.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
                                .background(current == item.id.uuidString ? Color.accentColor.opacity(0.15) : .clear,
                                            in: RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                Label(model ?? "Model offline", systemImage: "cpu").font(.caption).lineLimit(1)
                    .foregroundStyle(.secondary)
            }.padding(16).frame(width: 215).background(.bar).disabled(job != nil)
            Divider()
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    if let report {
                        Picker("View", selection: $matrix) {
                            Text("Draft").tag(false)
                            Text("Evidence matrix").tag(true)
                        }.labelsHidden().pickerStyle(.segmented).frame(width: 230)
                        Spacer()
                        Button { configure(report) } label: { Image(systemName: "doc.on.doc") }.help("Revise sources in a new review")
                        Button { editingNotes = true } label: { Image(systemName: "square.and.pencil") }.help("Reviewer notes")
                        Menu {
                            Button("Markdown draft and references…") { export(report, csv: false) }
                            Button("Evidence matrix CSV…") { export(report, csv: true) }
                            Button("Copy Markdown") {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(report.markdown, forType: .string)
                            }
                        } label: { Image(systemName: "square.and.arrow.up") }.fixedSize().help("Export")
                        Button { deleting = true } label: { Image(systemName: "trash") }.help("Delete review")
                    } else {
                        Text("New review").font(.title3.bold())
                        Spacer()
                    }
                    Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(job != nil)
                }
                Divider()
                if let report {
                    Text(report.question).font(.title3.bold()).lineLimit(3).help(report.question)
                    Text("\(report.mode.rawValue) · \(report.coverage) · \(report.model)").font(.caption).foregroundStyle(.secondary)
                    if matrix { evidenceTable(report) } else { draft(report) }
                } else { composer }
            }.padding(18)
        }.frame(width: 950, height: 570)
        .interactiveDismissDisabled(job != nil)
        .onAppear {
            guard !initialized else { return }
            initialized = true
            if report == nil { configure(nil) }
        }
        .onDisappear { job?.cancel() }
        .alert("Review Studio", isPresented: Binding(get: { !errorText.isEmpty }, set: { if !$0 { errorText = "" } })) {
            Button("OK") { errorText = "" }
        } message: { Text(errorText) }
        .confirmationDialog("Delete this review and its notes?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete review", role: .destructive) {
                desk.reviews?.removeAll { $0.id.uuidString == current }
                configure(nil)
            }
        }
        .sheet(item: $editing) { section in
            ReviewEditor(title: section.heading, text: section.text) { value in
                update { item in
                    guard let i = item.sections.firstIndex(where: { $0.id == section.id }) else { return }
                    item.sections[i].text = value
                    item.sections[i].edited = true
                }
            }.themed()
        }
        .sheet(isPresented: $editingNotes) {
            ReviewEditor(title: "Reviewer notes", text: report?.notes ?? "") { value in update { $0.notes = value } }.themed()
        }
    }
    @ViewBuilder private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Mode", selection: $mode) {
                ForEach(Review.Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            TextField("Research question or topic", text: $question, axis: .vertical)
                .lineLimit(2...3).textFieldStyle(.roundedBorder).controlSize(.large)
            HStack {
                Picker("Sources", selection: Binding(get: { shelf }, set: { value in
                    shelf = value
                    filter = ""
                    chosen = value.map { desk.members($0) } ?? Set(books.map(\.id))
                })) {
                    Text("Whole library").tag(UUID?.none)
                    ForEach(desk.shelves) { Text($0.title).tag(Optional($0.id)) }
                }.frame(maxWidth: 315)
                TextField("Filter titles", text: $filter).textFieldStyle(.roundedBorder)
                Button("Select visible") { chosen.formUnion(candidates.map(\.id)) }
                Button("Clear") { chosen.removeAll() }
            }
            List(candidates) { book in
                HStack {
                    Toggle(book.title, isOn: Binding(get: { chosen.contains(book.id) },
                        set: { _ in chosen.formSymmetricDifference([book.id]) })).lineLimit(1)
                    Spacer()
                    if let paper = desk.references?.first(where: { $0.book == book.id }) {
                        Text("@" + paper.key).font(.caption.monospaced()).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if !indexed.contains(book.id) { Text("Not indexed").foregroundStyle(.orange).font(.caption) }
                }.padding(.vertical, 3)
            }.listStyle(.bordered)
        }.disabled(job != nil)
        HStack {
            if job != nil {
                ProgressView().controlSize(.small)
                Text(progress)
                Spacer()
                Button("Cancel") { job?.cancel() }
            } else {
                Text("\(chosen.count) selected · \(chosen.intersection(indexed).count) indexed").foregroundStyle(.secondary)
                Spacer()
                if model == nil { Text("No active model").foregroundStyle(.orange) }
                Button(mode == .literature ? "Draft review" : "Synthesize") { run() }
                    .buttonStyle(.borderedProminent).disabled(!ready).keyboardShortcut(.defaultAction)
            }
        }
    }
    private func draft(_ review: Review) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(review.sections) { section in
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(section.heading).font(.headline)
                            Spacer()
                            Text(section.edited ? "Edited" : section.generated ? "AI draft" : "Extractive").font(.caption).foregroundStyle(.secondary)
                            Button { editing = section } label: { Image(systemName: "pencil") }.help("Edit section")
                        }
                        Text(section.text).textSelection(.enabled).lineSpacing(4)
                        ForEach(section.evidence, id: \.self) { source in
                            DisclosureGroup {
                                Text(source.quote).textSelection(.enabled).font(.callout)
                            } label: {
                                Button { open(source) } label: {
                                    Text(review.label(source) + " " + (review.studies.first { $0.id == source.book }?.title ?? ""))
                                        .lineLimit(1)
                                }.buttonStyle(.link)
                            }
                        }
                    }
                    Divider()
                }
                if !review.notes.isEmpty {
                    Text("Reviewer notes").font(.headline)
                    Text(review.notes).textSelection(.enabled)
                }
                Text("Sources").font(.headline)
                ForEach(Array(review.studies.enumerated()), id: \.element.id) { n, study in
                    Text("[\(n + 1)] \(study.citation) · \(study.status)").font(.callout).textSelection(.enabled)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, 8)
        }.id(review.id)
    }
    private func evidenceTable(_ review: Review) -> some View {
        ScrollView {
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    Text("Document")
                    ForEach(Study.Field.allCases, id: \.self) { Text($0.rawValue) }
                }.font(.headline)
                ForEach(review.studies) { study in
                    Divider()
                    GridRow {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(study.title).bold().lineLimit(4).help(study.title)
                            Text(study.status).font(.caption).foregroundStyle(.secondary)
                        }.frame(width: 132, alignment: .leading)
                        ForEach(Study.Field.allCases, id: \.self) { field in
                            if let e = study[field] {
                                VStack(alignment: .leading, spacing: 5) {
                                    Button(review.label(e)) { open(e) }.buttonStyle(.link)
                                    Text(e.quote).font(.callout).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                                }.frame(width: 167, alignment: .leading)
                            } else {
                                Text("Not identified").font(.caption).foregroundStyle(.secondary).frame(width: 167, alignment: .leading)
                            }
                        }
                    }
                }
            }
        }.id(review.id)
    }
    private func open(_ evidence: Evidence) {
        dismiss()
        DispatchQueue.main.async { reveal(evidence) }
    }
    private func configure(_ previous: Review?) {
        current = ""
        question = previous?.question ?? ""
        mode = previous?.mode ?? .literature
        chosen = previous.map { Set($0.studies.map(\.id)) } ?? initialScope
        shelf = nil
        filter = ""
        matrix = false
    }
    private func update(_ change: (inout Review) -> Void) {
        guard var item = report, let i = saved.firstIndex(where: { $0.id == item.id }) else { return }
        change(&item)
        desk.reviews?[i] = item
    }
    private func run() {
        guard ready, job == nil, let model else { return }
        let sources = books.filter { chosen.contains($0.id) }
        let topic = question.trimmingCharacters(in: .whitespacesAndNewlines)
        progress = "Screening \(sources.count) documents…"
        job = Task {
            defer { job = nil }
            do {
                let studies = try await engine.extractStudies(topic, books: sources, papers: desk.references ?? [])
                try Task.checkCancellation()
                let result = try await client.review(question: topic, mode: mode, model: model, studies: studies) { progress = $0 }
                try Task.checkCancellation()
                desk.reviews = [result] + saved
                current = result.id.uuidString
                matrix = false
            } catch { if !Task.isCancelled { errorText = error.localizedDescription } }
        }
    }
    private func export(_ item: Review, csv: Bool) {
        let picker = NSSavePanel()
        picker.nameFieldStringValue = csv ? "Evidence matrix.csv" : item.mode.rawValue + ".md"
        guard picker.runModal() == .OK, let url = picker.url else { return }
        do { try (csv ? item.csv : item.markdown).write(to: url, atomically: true, encoding: .utf8) }
        catch { errorText = error.localizedDescription }
    }
}

private struct ReviewEditor: View {
    let title: String
    @State var text: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextEditor(text: $text).font(.body)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save(text); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding().frame(width: 520, height: 320)
    }
}
