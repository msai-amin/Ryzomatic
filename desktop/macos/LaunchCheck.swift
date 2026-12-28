import AppKit

// Run with swift LaunchCheck.swift <packaged app>. Use a disposable home, never the live library.
let pairedHomes = CommandLine.arguments.contains("--pairs")
let pairRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { if pairedHomes { try? FileManager.default.removeItem(at:pairRoot) } }
func launch(_ cycle: Int) throws -> Bool {
    let file = FileManager.default
    let home = pairedHomes ? pairRoot.appendingPathComponent(String(cycle/2)) :
        file.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    if pairedHomes {
        print("Home:",cycle.isMultiple(of:2) ? "first" : "repeat")
        if !cycle.isMultiple(of:2) {
            let path=home.appendingPathComponent("Library/Application Support/Ryzomatic")
            for name in ["library.json","workspace.json"] {
                // Recovery.write intentionally skips byte-identical JSON. Make a
                // reversible whitespace-only change to verify the next full save.
                let url = path.appendingPathComponent(name)
                if var data = try? Data(contentsOf:url) {
                    data.append(0x0a)
                    try data.write(to:url, options:.atomic)
                }
            }
        }
    }
    try file.createDirectory(at: home, withIntermediateDirectories: true)
    let populated = CommandLine.arguments.contains("--library")
    var expected = Set<String>()
    if populated {
        let root = home.appendingPathComponent("Library/Application Support/Ryzomatic")
        try file.createDirectory(at:root,withIntermediateDirectories:true)
        var books = [[String:Any]]()
        let size = CommandLine.arguments.contains("--large") ? 10000 : 1000
        for n in 1...size {
            let id = UUID().uuidString
            expected.insert(id)
            books.append(["id":id,"name":"Study \(n).txt","ext":"txt","page":0,
                          "notes":"Note \(n)","messages":[]])
            try Data("Study \(n) measured memory and recall.".utf8)
                .write(to:root.appendingPathComponent(id+".txt"))
        }
        try JSONSerialization.data(withJSONObject:books).write(to:root.appendingPathComponent("library.json"))
    }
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
    let external = CommandLine.arguments.contains("--external")
    if external && (cycle % 2 == 1 || populated) {
        process.arguments?.append(contentsOf:["-onboard091","YES"])
    }
    let probe = CommandLine.arguments.contains("--menu")
    if CommandLine.arguments.contains("--work") {
        let fixture = URL(fileURLWithPath:"../../docs/architecture/SMART_READER_DATABASE_GUIDE.pdf")
        try file.copyItem(at:fixture,to:home.appendingPathComponent("fixture.pdf"))
        process.environment?["RYZOMATIC_WORK"] = ["inference","narration","export","OCR","indexing"][cycle % 5]
    }
    let request = home.appendingPathComponent("quit-request")
    if probe { process.environment?["RYZOMATIC_TEST_REQUEST"] = request.path }
    let clock = ContinuousClock()
    let start = clock.now
    try process.run()
    var elapsed: Duration?
    // Workload tests must actually reach the worker. Startup certification
    // uses the separate, unchanged 20-second menu and signed app runs.
    let windowLimit = CommandLine.arguments.contains("--work") ? 90 : 20
    while process.isRunning && start.duration(to: clock.now) < .seconds(windowLimit) {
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
    for _ in 0..<100 where process.isRunning && !file.fileExists(atPath: home.appendingPathComponent("Library/Application Support/Ryzomatic/.reader.lock").path) {
        Thread.sleep(forTimeInterval: 0.01)
    }
    var forced = false
    let launched = file.fileExists(atPath: home.appendingPathComponent("Library/Application Support/Ryzomatic/.reader.lock").path)
    print("Isolated library opened:", launched)
    if process.isRunning {
        let pid = process.processIdentifier
        if external {
            // Measure startup before allowing the UI to settle; keep this wait out of shutdown time.
            Thread.sleep(forTimeInterval:2)
        }
        let requested = clock.now
        let keyboard = cycle < 2 && CGPreflightPostEventAccess()
        var route = "application"
        if probe {
            let key = ["q","w","close","terminate"][cycle % 4]
            route = "Command-" + key.uppercased()
            try key.write(to:request,atomically:true,encoding:.utf8)
        } else if external {
            route = populated ? "external-library" : (cycle.isMultiple(of:2) ? "external-first-run" : "external-onboarded")
            let app = NSRunningApplication(processIdentifier:pid)
            print("Registered:",app != nil,"Launched:",app?.isFinishedLaunching == true)
            print("External quit delivered:",app?.terminate() == true)
        } else if keyboard {
            route = cycle == 0 ? "Command-Q" : "Command-W"
            let key: CGKeyCode = cycle == 0 ? 12 : 13
            for down in [true,false] {
                let event = CGEvent(keyboardEventSource:nil, virtualKey:key,keyDown:down)
                event?.flags = .maskCommand
                event?.postToPid(pid)
            }
        } else if cycle < 2 || cycle % 10 == 0 {
            _ = NSRunningApplication(processIdentifier: pid)?.terminate()
        } else {
            route = "SIGTERM"
            process.terminate()
        }
        print("Request:",route)
        for _ in 0..<150 where process.isRunning { Thread.sleep(forTimeInterval: 0.02) }
        if process.isRunning {
            forced = true
            print("Fallback:",route)
            process.terminate()
            for _ in 0..<150 where process.isRunning { Thread.sleep(forTimeInterval: 0.02) }
            if process.isRunning { kill(pid,SIGKILL) }
        }
        if !forced {
            print("METRIC shutdown:",requested.duration(to: clock.now))
        }
    }
    process.waitUntilExit()
    let library = home.appendingPathComponent("Library/Application Support/Ryzomatic")
    let saved = ["library.json","workspace.json"].allSatisfy { name in
        guard let data = try? Data(contentsOf: library.appendingPathComponent(name)) else { return false }
        if pairedHomes && !cycle.isMultiple(of:2) && data.last == 0x0a { return false }
        guard let decoded=try? JSONSerialization.jsonObject(with:data) else { return false }
        if populated && name=="library.json" {
            guard let books=decoded as? [[String:Any]], books.count==expected.count,
                  Set(books.compactMap { $0["id"] as? String })==expected else { return false }
            return books.enumerated().allSatisfy { i,row in row["notes"] as? String == "Note \(i+1)" }
        }
        return true
    }
    print("Saved both files:", saved)
    if !pairedHomes || !cycle.isMultiple(of:2) { try? file.removeItem(at: home) }
    print("Exit status:", process.terminationStatus)
    return launched && elapsed != nil && saved && process.terminationStatus == 0 && !forced
}
let count = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 1 : 1
var successes = 0
for cycle in 0..<count {
    if try autoreleasepool(invoking: { try launch(cycle) }) { successes += 1 }
    fflush(stdout)
}
print("Successful launches:", successes, "of", count)
if successes != count { exit(1) }
