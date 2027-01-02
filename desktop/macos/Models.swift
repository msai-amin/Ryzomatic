import Foundation

struct ModelProfile: Codable, Equatable, Sendable {
    var context = 8192
    var limit = 1024
    var temperature = 0.0
    var topP = 0.9
    var minutes = 5
    var options: [String:Double] {
        ["num_ctx": Double(context), "num_predict": Double(limit), "temperature": temperature, "top_p": topP]
    }
    func apply(to request: inout Ollama.Request) {
        request.options = options
        request.keep_alive = "\(minutes)m"
    }
    static func key(_ name: String, bundled: Bool, studio: Bool = false) -> String {
        (bundled ? "offline:" : studio ? "studio:" : "external:") + name
    }
    static func decode(_ data: Data) -> [String:ModelProfile] {
        (try? JSONDecoder().decode([String:ModelProfile].self, from: data)) ?? [:]
    }
}

enum Hardware {
    static let ram = Int64(ProcessInfo.processInfo.physicalMemory)
    static func bytes(_ size: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: size, countStyle: .memory)
    }
    static func guidance(ram: Int64, size: Int64, context: Int) -> String {
        let gib = Int64(1 << 30)
        let tier = ram <= 8*gib ? "1–3B" : ram <= 16*gib ? "3–7B" : ram <= 32*gib ? "7–14B" : "14–32B"
        if size > ram / 2 { return "Large relative to RAM. Start with a smaller model or a 4K context." }
        if context > 8192 && ram <= 16*gib { return "A long context may cause memory pressure. Try 4K–8K." }
        return "Suggested starting range: \(tier) parameters, 4-bit weights. Memory needs vary by model."
    }
}

extension Ollama {
    func inventory(running: Bool = false) async throws -> [Model] {
        if let native {
            if let reason = native.unavailable { throw LocalError(reason) }
            return running ? [] : [Model(name:native.name,remote_model:nil,remote_host:nil)]
        }
        let items: [Model]
        if studio {
            let data = try await send("api/v1/models")
            items = try JSONDecoder().decode(StudioInventory.self,from:data).models.compactMap { $0.chat(running) }
        } else {
            let data = try await send(running ? "ps" : "tags")
            items = try JSONDecoder().decode(Tags.self, from: data).models
        }
        var seen = Set<String>()
        return items.filter { $0.chatModel && seen.insert($0.name).inserted }.sorted { $0.name < $1.name }
    }
    func maxContext(_ model: String) async throws -> Int? {
        if studio { return try await inventory().first { $0.name == model }?.context_length }
        let data = try await send("show", body: JSONEncoder().encode(["model": model]))
        let object = try JSONSerialization.jsonObject(with: data) as? [String:Any]
        let metadata = object?["model_info"] as? [String:Any]
        return metadata?.first { $0.key.hasSuffix(".context_length") }?.value as? Int
    }
    func residency(_ model: String, load: Bool, profile: ModelProfile) async throws {
        guard bundled, try await models().contains(model) else { throw LocalError("Unavailable local model.") }
        let body: [String:Any] = ["model":model, "stream":false, "keep_alive":load ? "\(max(1, profile.minutes))m" : "0s",
                                  "options":["num_ctx":profile.context]]
        _ = try await send("generate", body: JSONSerialization.data(withJSONObject: body))
    }
    static func removable(_ model: String) -> Bool {
        model.range(of: #"^ryzomatic-[a-z0-9_-]{1,48}:latest$"#, options: .regularExpression) != nil
    }
    func removeImport(_ model: String) async throws {
        guard bundled, Self.removable(model), try await models().contains(model) else {
            throw LocalError("Only user imports in the private library can be removed.")
        }
        _ = try await send("delete", body: JSONEncoder().encode(["model":model]), method:"DELETE")
    }
    static func importName(_ label: String) throws -> String {
        let slug = label.lowercased().replacingOccurrences(of: #"[^a-z0-9_-]+"#, with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-_"))
        guard !slug.isEmpty else { throw LocalError("Enter a model name with letters or numbers.") }
        return "ryzomatic-" + slug.prefix(48) + ":latest"
    }
    func importFile(_ url: URL, label: String) async throws -> String {
        guard bundled else { throw LocalError("Select the built-in server before importing.") }
        let name = try Self.importName(label)
        guard !(try await models()).contains(name) else { throw LocalError("This model name is already in use.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard try handle.read(upToCount: 4) == Data("GGUF".utf8) else { throw LocalError("Select a valid single-file GGUF model.") }

        // Never interpolate a user path into a Modelfile. Give the CLI a fixed local filename.
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: folder, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: folder) }
        try fm.createSymbolicLink(at: folder.appendingPathComponent("model.gguf"), withDestinationURL: url)
        try "FROM ./model.gguf\n".write(to: folder.appendingPathComponent("Modelfile"), atomically: true, encoding: .utf8)
        let cli = Process()
        cli.executableURL = Offline.server
        cli.currentDirectoryURL = folder
        cli.arguments = ["create", name, "-f", "Modelfile"]
        cli.environment = ["PATH":"/usr/bin:/bin","HOME":folder.path,"TMPDIR":NSTemporaryDirectory(),
                           "OLLAMA_HOST":"127.0.0.1:\(Offline.port)", "OLLAMA_NO_CLOUD":"1"]
        let errors = Pipe()
        cli.standardError = errors
        cli.standardOutput = FileHandle.nullDevice
        try cli.run()
        let detail = await withTaskCancellationHandler {
            await Task.detached {
                var tail = Data()
                while true {
                    let block = errors.fileHandleForReading.availableData
                    if block.isEmpty { break }
                    tail = (tail + block).suffix(1024)
                }
                cli.waitUntilExit()
                return String(decoding: tail, as: UTF8.self)
            }.value
        } onCancel: { if cli.isRunning { cli.terminate() } }
        try Task.checkCancellation()
        guard cli.terminationStatus == 0, try await models().contains(name) else {
            throw LocalError("GGUF import failed. " + String(detail.suffix(220)))
        }
        return name
    }
}

// LM Studio's native inventory distinguishes local language models from embeddings.
// Use its chat-compatible endpoint for generation, never an arbitrary returned URL.
private struct StudioInventory: Decodable {
    struct Item: Decodable {
        struct Instance: Decodable { let id: String }
        let key, type: String
        let format, remote_model, remote_host: String?
        let size_bytes: Int64?
        let max_context_length: Int?
        let loaded_instances: [Instance]?
        func chat(_ running: Bool) -> Ollama.Model? {
            guard type == "llm", format == "gguf" || format == "mlx",
                  !running || loaded_instances?.isEmpty == false else { return nil }
            return Ollama.Model(name:key,remote_model:remote_model,remote_host:remote_host,
                                size:size_bytes,context_length:max_context_length)
        }
    }
    let models: [Item]
}

extension Ollama {
    func studioCompletion(_ request: Request, shape: ResponseShape) async throws -> String {
        guard try await models().contains(request.model) else { throw LocalError("LM Studio model unavailable.") }
        var payload: [String:Any] = [
            "model":request.model, "stream":false,
            "messages":request.messages.map { ["role":$0.role,"content":$0.content] },
            "max_tokens":Int(request.options["num_predict"] ?? 1024)
        ]
        for option in ["temperature","top_p"] { payload[option] = request.options[option] }
        if request.format == "json" {
            var fields: [String:Any]
            switch shape {
            case .text: fields = ["text":["type":"string"]]
            case .review: fields = ["paragraph":["type":"string"]]
            case .cited: fields = ["answer":["type":"string"], "sources":["type":"array","items":["type":"integer"]]]
            }
            let schema: [String:Any] = ["type":"object","properties":fields,"required":fields.keys.sorted(),"additionalProperties":false]
            payload["response_format"] = ["type":"json_schema","json_schema":["name":"result","strict":true,"schema":schema]]
        }
        struct Completion: Decodable { let choices: [Answer] }
        let bytes = try await send("v1/chat/completions",body:JSONSerialization.data(withJSONObject:payload))
        let choices = try JSONDecoder().decode(Completion.self,from:bytes).choices
        guard let text = choices.first?.message.content, !text.isEmpty else { throw LocalError("LM Studio returned no answer.") }
        return text
    }
}
