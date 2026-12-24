import AppKit

// Run with swift LaunchCheck.swift <packaged app>. Use a disposable home, never the live library.
let file = FileManager.default
let home = file.temporaryDirectory.appendingPathComponent(UUID().uuidString)
try file.createDirectory(at: home, withIntermediateDirectories: true)
let binary = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents/MacOS/Ryzomatic")
let process = Process()
let live = URL.applicationSupportDirectory.appendingPathComponent("Ryzomatic").path
let policy = """
(version 1)
(allow default)
(deny network-outbound)
(allow network-outbound (remote ip "localhost:*") (remote unix-socket))
(deny file-write* (subpath "\(live)"))
"""
process.executableURL = URL(fileURLWithPath: "/usr/bin/sandbox-exec")
process.arguments = ["-p", policy, binary.path]
process.environment = ["HOME":home.path, "CFFIXED_USER_HOME":home.path, "TMPDIR":home.path, "PATH":"/usr/bin:/bin"]
let clock = ContinuousClock()
let start = clock.now
try process.run()
var elapsed: Duration?
while process.isRunning && start.duration(to: clock.now) < .seconds(20) {
    let entries = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
    if entries.contains(where: { row in
        guard row[kCGWindowOwnerPID as String] as? Int32 == process.processIdentifier,
              row[kCGWindowLayer as String] as? Int == 0,
              let size = row[kCGWindowBounds as String] as? [String:Any] else { return false }
        return (size["Width"] as? Double ?? 0) >= 1000 && (size["Height"] as? Double ?? 0) >= 600
    }) {
        elapsed = start.duration(to: clock.now)
        break
    }
    Thread.sleep(forTimeInterval: 0.02)
}
if let elapsed { print("METRIC first window:", elapsed) }
else { print("No full-size app window detected") }
let launched = file.fileExists(atPath: home.appendingPathComponent("Library/Application Support/Ryzomatic/.reader.lock").path)
print("Isolated library opened:", launched)
if process.isRunning {
    _ = NSRunningApplication(processIdentifier: process.processIdentifier)?.terminate()
    for _ in 0..<100 where process.isRunning { Thread.sleep(forTimeInterval: 0.1) }
    if process.isRunning { process.terminate() }
}
process.waitUntilExit()
try? file.removeItem(at: home)
if elapsed == nil { exit(1) }
