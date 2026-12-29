import Foundation

@main struct WorkerCheck {
    static func main() throws {
        let workers = OwnedWorkers.shared
        let children = try (0..<3).map { _ -> Process in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sleep")
            process.arguments = ["30"]
            try workers.run(process)
            return process
        }
        workers.shutdown()
        workers.shutdown()
        for child in children {
            child.waitUntilExit()
            precondition(child.terminationReason == .uncaughtSignal)
        }
        do {
            try workers.run(Process())
            throw LocalError("Worker started during shutdown")
        } catch is CancellationError {}
        print("Worker shutdown, idempotence and late-start rejection passed")
    }
}
