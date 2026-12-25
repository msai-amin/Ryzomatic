import SwiftUI
import UniformTypeIdentifiers

struct NeuralChoices: View {
    var body: some View {
        if Speech.kokoro {
            Text("Kokoro · Auto language").tag("kokoro:auto")
            ForEach(Speech.groups, id: \.name) { group in
                Section(group.name) {
                    ForEach(group.ids, id: \.self) { id in
                        Text("\(id.dropFirst(3).capitalized) · \(group.name)").tag("kokoro:" + id)
                    }
                }
            }
        }
        if Speech.installed { Text("Piper · Lessac (US)").tag(Speech.piperID) }
    }
}

struct ExportOptions: View {
    let title: String
    let count: Int
    let hasSelection: Bool
    @State var voice: String
    @State var speed: Double
    @State var first: Int
    @State var last: Int
    let start: (URL, String, Double, Range<Int>?) -> Void
    @State private var scope = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Export audiobook").font(.title2.bold())
            Text(title).lineLimit(2).foregroundStyle(.secondary)
            Picker("Content", selection: $scope) {
                Text("Entire book").tag(0)
                Text("Page range").tag(1)
                if hasSelection { Text("Selection").tag(2) }
            }.pickerStyle(.segmented).labelsHidden()
            if scope == 1 {
                HStack {
                    TextField("First page", value: $first, format: .number)
                    TextField("Last page", value: $last, format: .number)
                    Text("of \(count)")
                }.textFieldStyle(.roundedBorder)
            }
            Picker("Narrator", selection: $voice) { NeuralChoices() }
            Picker("Speed", selection: $speed) {
                ForEach([0.75, 1, 1.25, 1.5, 2], id: \.self) { n in Text("\(n.formatted())x").tag(n) }
            }.pickerStyle(.segmented)
            HStack {
                Text("M4B · AAC").foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Export…") {
                    let panel = NSSavePanel()
                    panel.allowedContentTypes = [UTType(filenameExtension: "m4b")!]
                    panel.nameFieldStringValue = title + ".m4b"
                    guard panel.runModal() == .OK, let url = panel.url else { return }
                    let pages = scope == 0 ? 0..<count : (scope == 1 ? (first - 1)..<last : nil)
                    dismiss()
                    start(url, voice, speed, pages)
                }.keyboardShortcut(.defaultAction)
                .disabled(scope == 1 && (first < 1 || first > last || last > count))
            }
        }.padding(24).frame(width: 460)
    }
}

struct AccessiblePage: View {
    let text: String
    let page: Int
    let active: Sentence?
    @AppStorage("easyRead") private var easy = false
    @AppStorage("readingSize") private var size = 22.0
    @AppStorage("readingSpacing") private var spacing = 1.4
    @AppStorage("readingContrast") private var contrast = false
    @AppStorage("followSpeech") private var follow = true
    @State private var lines: [Sentence] = []

    private var activeIndex: Int? {
        guard let active, active.page == page else { return nil }
        return lines.firstIndex { NSIntersectionRange($0.range, active.range).length > 0 }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Stepper("Text \(Int(size)) pt", value: $size, in: 16...44, step: 2)
                Picker("Line spacing", selection: $spacing) {
                    ForEach([1.0, 1.4, 1.8, 2.0], id: \.self) { n in Text("\(n.formatted())×").tag(n) }
                }.labelsHidden().frame(width: 70).help("Line spacing")
                Toggle(isOn: $contrast) { Image(systemName: "circle.lefthalf.filled") }
                    .toggleStyle(.button).accessibilityLabel("High contrast").help("High contrast")
                Toggle(isOn: $follow) { Image(systemName: "arrow.down.to.line") }
                    .toggleStyle(.button).accessibilityLabel("Follow speech").help("Follow speech")
            }.padding(10)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        let current = activeIndex
                        ForEach(lines.indices, id: \.self) { i in
                            let speaking = i == current
                            Text(lines[i].text)
                                .font(.system(size: size, weight: speaking ? .semibold : .regular))
                                .tracking(easy ? size * 0.06 : 0)
                                .lineSpacing(size * ((easy ? max(1.6, spacing) : spacing) - 1)).textSelection(.enabled)
                                .foregroundStyle(speaking ? Color.black : contrast ? .white : .primary)
                                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                                .background(speaking ? Color.yellow : Color.clear)
                                .overlay(alignment: .leading) {
                                    if speaking { Rectangle().fill(.black).frame(width: 4) }
                                }
                                .accessibilityAddTraits(speaking ? .isSelected : [])
                                .id(i)
                        }
                    }.padding(16)
                }
                .background(contrast ? Color.black : Color(nsColor: .textBackgroundColor))
                .overlay {
                    if lines.isEmpty { Text("No readable text").foregroundStyle(contrast ? Color.white : .secondary) }
                }
                .onChange(of: text, initial: true) {
                    lines = Narration.sentences(text, page: page)
                    proxy.scrollTo(0, anchor: .top)
                }
                .onChange(of: activeIndex, initial: true) {
                    if follow, let i = activeIndex { proxy.scrollTo(i, anchor: .center) }
                }
            }
        }.background(.background)
    }
}
