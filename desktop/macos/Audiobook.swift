import AVFoundation

struct ExportCheckpoint: Codable {
    let book: UUID
    let page: Int
    static func url(_ library: Library) -> URL { library.root.appendingPathComponent("export-progress.json") }
    func save(_ library: Library) throws {
        try JSONEncoder().encode(self).write(to: Self.url(library),options:.atomic)
    }
    static func clear(_ library: Library) throws {
        if FileManager.default.fileExists(atPath:url(library).path) {
            try FileManager.default.removeItem(at:url(library))
        }
    }
    static func load(_ library: Library) throws -> Self? {
        guard FileManager.default.fileExists(atPath:url(library).path) else { return nil }
        return try JSONDecoder().decode(Self.self,from:Data(contentsOf:url(library)))
    }
}

// The bundled worker emits mono, signed 16-bit PCM in a standard WAV header.
// Encode each sentence immediately rather than retaining a book of PCM in RAM.
actor AACWriter {
    let url: URL
    private var file: AVAudioFile?
    init(url: URL) { self.url = url }

    func append(_ wav: Data, pause: Double = 0.18) throws {
        guard wav.count > 44, wav.count.isMultiple(of: 2),
              wav[36..<40].elementsEqual("data".utf8),
              wav[22] == 1, wav[34] == 16 else { throw LocalError("Invalid narration audio.") }
        let rate = Double(wav[24]) + 256 * Double(wav[25])
        if file == nil {
            file = try AVAudioFile(forWriting: url, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate,
                AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64000
            ])
        }
        let frames = (wav.count - 44) / 2
        let length = AVAudioFrameCount(frames + Int(rate * pause))
        guard let file, file.processingFormat.sampleRate == rate,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: length),
              let samples = buffer.floatChannelData?[0] else { throw LocalError("Unexpected speech format.") }
        buffer.frameLength = length
        wav.withUnsafeBytes { bytes in
            for i in 0..<frames {
                samples[i] = Float(bytes.loadUnaligned(fromByteOffset: 44 + 2 * i, as: Int16.self)) / 32768
            }
        }
        for i in frames..<Int(length) { samples[i] = 0 }
        try file.write(from: buffer)
    }
    func finish() throws {
        guard file != nil else { throw LocalError("No readable text in the selected range.") }
        file = nil
        let check = try AVAudioFile(forReading: url)
        guard check.length > 0 else { throw LocalError("The audiobook could not be finalized.") }
    }
}

@MainActor enum Audiobook {
    static func export(_ reader: Narration, to url: URL, voice: String, rate: Double,
                       dictionary: Pronunciations, progress: (Int) -> Void) async throws {
        let fm = FileManager.default
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).m4a")
        defer { try? fm.removeItem(at: temp) }
        let encoder = AACWriter(url: temp)
        let worker = try Speech.makeWorker(voice: voice, rate: rate)
        defer { worker.stop() }
        try await withTaskCancellationHandler {
            while let line = try await reader.next() {
                try Task.checkCancellation()
                progress(line.page)
                let wav = try await worker.render(dictionary.spoken(line.text), original: line.text)
                try Task.checkCancellation()
                if wav.count > 44 { try await encoder.append(wav) }
            }
            try await encoder.finish()
        } onCancel: { worker.stop() }
        try Task.checkCancellation()
        if fm.fileExists(atPath: url.path) {
            _ = try fm.replaceItemAt(url, withItemAt: temp)
        } else {
            try fm.moveItem(at: temp, to: url)
        }
    }
}
