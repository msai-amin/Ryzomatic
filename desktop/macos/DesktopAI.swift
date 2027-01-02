import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

struct AppleRequestBlocked: LocalizedError {
    var errorDescription:String? { "Apple Intelligence declined this request. No answer was generated." }
}

enum AIProvider: String, CaseIterable {
    case automatic, apple, local, studio, builtIn
    var title: String {
        switch self {
        case .automatic: "Automatic (Apple first)"
        case .apple: "Apple Intelligence"
        case .builtIn: "My GGUF library"
        case .local: "Local Ollama"
        case .studio: "LM Studio"
        }
    }

    // Discover capabilities before a request. Never reroute a refusal or a failed prompt.
    func resolved(appleReady: Bool, bundled: Bool, detected: Self = .local) -> Self {
        switch self {
        case .automatic: return appleReady ? .apple : detected
        case .builtIn where !bundled: return .apple
        default: return self
        }
    }

    static func discover(ollamaPort: Int, studioPort: Int, privateModels: Bool) async throws -> Self {
        for provider in [Self.local, .studio] {
            let port = provider == .studio ? studioPort : ollamaPort
            guard (1024...65535).contains(port) else { continue }
            let client = Ollama(localPort:port,studio:provider == .studio)
            let names = try? await client.models()
            try Task.checkCancellation()
            if names?.isEmpty == false { return provider }
        }
        return privateModels ? .builtIn : .local
    }
}

struct AppleGenerator: OnDeviceGenerator {
    let name = AIProvider.apple.title
    var unavailable: String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return nil
            case .unavailable(.appleIntelligenceNotEnabled): return "Apple Intelligence is off in System Settings."
            case .unavailable(.deviceNotEligible): return "This Mac does not support Apple Intelligence."
            case .unavailable(.modelNotReady): return "Apple's on-device model is not ready. Retry after the download finishes."
            case .unavailable: return "Apple Intelligence is unavailable on this Mac."
            }
        }
        #endif
        return "Apple Intelligence requires macOS 26 and a build with Foundation Models."
    }

    func respond(to request: Ollama.Request, shape: ResponseShape) async throws -> String {
        if let unavailable { throw LocalError(unavailable) }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            return try await generate(request,shape:shape)
        }
        #endif
        throw LocalError("Apple Intelligence is unavailable.")
    }
}

#if canImport(FoundationModels)
@available(macOS 26.0, *)
private extension AppleGenerator {
    func schema(_ shape: ResponseShape) throws -> GenerationSchema? {
        typealias Schema = DynamicGenerationSchema
        let properties: [Schema.Property]
        switch shape {
        case .text: return nil
        case .review:
            properties = [.init(name:"paragraph",description:"One precise comparison. When the passages report measurements, include each subject's exact value and unit.",schema:Schema(type:String.self))]
        case .cited:
            properties = [
                .init(name:"answer",description:"Answer supported by the excerpts, or Insufficient evidence.",schema:Schema(type:String.self)),
                .init(name:"sources",description:"One-based excerpt numbers, empty for insufficient evidence.",
                      schema:Schema(arrayOf:Schema(type:Int.self),maximumElements:10))
            ]
        }
        return try GenerationSchema(root:Schema(name:"Result",properties:properties),dependencies:[])
    }

    func generate(_ request: Ollama.Request, shape: ResponseShape) async throws -> String {
        let model = SystemLanguageModel.default
        let instructions = request.messages.filter { $0.role=="system" }.map(\.content).joined(separator:"\n")
        guard let last=request.messages.last, last.role=="user" else { throw LocalError("Missing input.") }
        var history=request.messages.dropLast().filter { $0.role != "system" }
        func input() -> String {
            if history.isEmpty { return last.content }
            let turns=history.map { "\($0.role): \($0.content)" }.joined(separator:"\n")
            return "Earlier conversation (context only):\n\(turns)\nCurrent request:\n"+last.content
        }
        let format=try schema(shape)
        var limit=Int(request.options["num_predict"] ?? 1024)
        let tooLong=LocalError("This request exceeds the Apple model's context. Shorten the passage or choose a larger local model.")
        if #available(macOS 26.4, *) {
            var overhead=try await model.tokenCount(for:Instructions(instructions))+128
            if let format { overhead += try await model.tokenCount(for:format) }
            while true {
                let remaining=model.contextSize - overhead - (try await model.tokenCount(for:Prompt(input())))
                if remaining >= limit || history.isEmpty {
                    guard remaining >= min(limit,256) else { throw tooLong }
                    limit=min(limit,remaining)
                    break
                }
                history.removeFirst(min(2,history.count))
            }
        }
        try Task.checkCancellation()
        let session=LanguageModelSession(model:model,instructions:instructions)
        let options=GenerationOptions(sampling:.greedy,maximumResponseTokens:limit)
        do {
            if let format {
                let result=try await session.respond(to:input(),schema:format,options:options)
                return result.content.jsonString
            }
            return try await session.respond(to:input(),options:options).content
        } catch LanguageModelSession.GenerationError.exceededContextWindowSize {
            throw tooLong
        } catch LanguageModelSession.GenerationError.guardrailViolation,
                LanguageModelSession.GenerationError.refusal {
            throw AppleRequestBlocked()
        } catch {
            try Task.checkCancellation()
            throw LocalError("Apple Intelligence: "+error.localizedDescription)
        }
    }
}
#endif
