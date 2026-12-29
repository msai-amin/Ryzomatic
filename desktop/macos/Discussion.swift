import AVFoundation

@MainActor enum Discussion {
    static func render(_ lines: [String], voices: [String], pause: Double, emphasis: Bool,
                       dictionary: Pronunciations, destination: URL?, progress: (Int) -> Void) async throws {
        guard !lines.isEmpty, voices.count == 2 else { throw LocalError("A transcript and two voices are required.") }
        let fm = FileManager.default
        let temp = (destination?.deletingLastPathComponent() ?? fm.temporaryDirectory).appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? fm.removeItem(at: temp) }
        let writer = AACWriter(url: temp)
        let first = try Speech.makeWorker(voice: "kokoro:" + voices[0], rate: 1)
        defer { first.stop() }
        let second = try Speech.makeWorker(voice: "kokoro:" + voices[1], rate: emphasis ? 0.86 : 1)
        defer { second.stop() }
        try await withTaskCancellationHandler {
            for (n, line) in lines.enumerated() {
                try Task.checkCancellation()
                let worker = n.isMultiple(of: 2) ? first : second
                for part in Narration.sentences(line) {
                    try Task.checkCancellation()
                    let audio = try await worker.render(dictionary.apply(part.text))
                    try Task.checkCancellation()
                    progress(n)
                    if destination != nil { try await writer.append(audio, pause: pause) }
                    else {
                        let player = try AVAudioPlayer(data: audio)
                        defer { player.stop() }
                        guard player.play() else { throw LocalError("Audio playback unavailable") }
                        while player.isPlaying { try await Task.sleep(for: .milliseconds(60)) }
                        try await Task.sleep(for: .seconds(pause))
                    }
                }
            }
            if let destination {
                try await writer.finish()
                try Task.checkCancellation()
                if fm.fileExists(atPath: destination.path) { _ = try fm.replaceItemAt(destination, withItemAt: temp) }
                else { try fm.moveItem(at: temp, to: destination) }
            }
        } onCancel: { first.stop(); second.stop() }
    }
}
