import Foundation

// Run against the unpacked light edition, with Offline linked next to this binary.
@main struct ProviderTest {
    static func main() async throws {
        let mode = CommandLine.arguments[1]
        switch mode {
        case "live":
            let apple = AppleGenerator()
            print("Apple:",apple.unavailable ?? "ready")
            let selection = AIProvider.automatic.resolved(appleReady:apple.unavailable == nil,bundled:true)
            if selection == .apple {
                let answer = try await Ollama(native:apple).ask(model:apple.name,history:[],
                    source:"The observatory is in Lisbon.",question:"Where is the observatory?")
                precondition(answer.contains("Lisbon"))
                print("PASS Apple on-device generation")
            }
            let fallback = try await AIProvider.discover(ollamaPort:11434,studioPort:1234,privateModels:false)
            let client = Ollama(localPort:fallback == .studio ? 1234 : 11434,studio:fallback == .studio)
            print("Local fallback:",fallback.title,try await client.models().count,"chat models")
        case "private":
            precondition(Offline.available && Offline.pro && !Offline.includesModels)
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at:dir) }
            let process = try await Offline.launch(home:dir)
            defer { OwnedWorkers.shared.shutdown() }
            let client = Ollama(bundled:true)
            for _ in 0..<100 {
                if !process.isRunning { break }
                if (try? await client.models()) != nil { break }
                try await Task.sleep(for:.milliseconds(200))
            }
            let initial = try await client.models()
            precondition(initial.isEmpty)
            let file = URL(fileURLWithPath:CommandLine.arguments[2])
            let model = try await client.importFile(file,label:"Test import")
            let result = try await client.ask(model:model,history:[],source:"The observatory is in Lisbon.",
                                              question:"Where is the observatory?")
            precondition(!result.isEmpty)
            try await client.removeImport(model)
            let final = try await client.models()
            precondition(final.isEmpty)
            print("PASS empty private store, GGUF import, local generation and removal")
        case "fixtures":
            let port = Int(CommandLine.arguments[2])!
            let fallback = try await AIProvider.discover(ollamaPort:port,studioPort:port,privateModels:true)
            precondition(fallback == .studio)
            let next = try await AIProvider.discover(ollamaPort:port,studioPort:port,privateModels:true)
            precondition(next == .local)
            let none = try await AIProvider.discover(ollamaPort:0,studioPort:0,privateModels:true)
            precondition(none == .builtIn)
            let studio = Ollama(localPort:port,studio:true)
            let names = try await studio.models()
            precondition(names == ["local-mlx"])
            let text = try await studio.revisePassage("The experiments was repeated twice [@smith, p. 2].",
                                                      action:"Proofread",model:names[0])
            precondition(text == "The experiments were repeated twice [@smith, p. 2].")
            print("PASS provider priority, model filtering, LM Studio schema and citation preservation")
        default: fatalError("Unknown test mode")
        }
    }
}
