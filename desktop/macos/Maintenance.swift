import Foundation
import CryptoKit
import Darwin

final class LibraryLease {
    private var fd: Int32 = -1
    func claim(_ root: URL) throws {
        guard fd == -1 else { return }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let handle = open(root.appendingPathComponent(".reader.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard handle >= 0 else { throw LocalError("Library is not writable.") }
        guard flock(handle, LOCK_EX | LOCK_NB) == 0 else {
            close(handle)
            throw LocalError("This library is open in another edition. Quit it and reopen this app.")
        }
        fd = handle
    }
    deinit { if fd >= 0 { close(fd) } }
}

enum Maintenance {
    static let fm = FileManager.default
    static let base = URL.applicationSupportDirectory.appendingPathComponent("Ryzomatic")
    static var active: Library {
        if let key = UserDefaults.standard.string(forKey: "librarySlot"), let id = UUID(uuidString: key) {
            return Library(root: base.appendingPathComponent("Libraries/" + id.uuidString))
        }
        return Library(root: base)
    }
    static func hash(_ url: URL) throws -> String {
        let attrs = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink != true else { throw LocalError("Expected a regular file: " + url.lastPathComponent) }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var hash = SHA256()
        while let data = try input.read(upToCount: 1024 * 1024), !data.isEmpty {
            try Task.checkCancellation()
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
    static func files(_ books: [Book]) throws -> [String] {
        guard Set(books.map(\.id)).count == books.count else { throw LocalError("Duplicate document IDs.") }
        return try books.map { b in
            guard b.ext.count < 32, b.ext.allSatisfy({ $0.isLetter || $0.isNumber }) else { throw LocalError("Invalid document extension.") }
            return b.id.uuidString + (b.ext.isEmpty ? "" : "." + b.ext)
        }
    }
    struct Manifest: Codable {
        let version: Int
        let hashes: [String:String]
    }
    static let metadata = ["library.json","workspace.json"]
    static func verify(_ root: URL) throws -> [String] {
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: root.appendingPathComponent("manifest.json")))
        let books = try JSONDecoder().decode([Book].self, from: Data(contentsOf: root.appendingPathComponent("library.json")))
        let paths = metadata + (try files(books))
        guard manifest.version == 1, Set(manifest.hashes.keys) == Set(paths) else { throw LocalError("Backup manifest does not match the library.") }
        for path in paths {
            guard try hash(root.appendingPathComponent(path)) == manifest.hashes[path] else { throw LocalError("Checksum mismatch: " + path) }
        }
        _ = try JSONDecoder().decode(Workspace.self, from: Data(contentsOf: root.appendingPathComponent("workspace.json")))
        return paths
    }
    static func snapshot(_ library: Library, books: [Book], desk: Workspace, into folder: URL) throws -> URL {
        let key = UUID().uuidString
        let stage = folder.appendingPathComponent(".partial-" + key)
        let destination = folder.appendingPathComponent("Ryzomatic-\(Int(Date().timeIntervalSince1970))-" + key)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        let copy = Library(root: stage)
        try copy.save(books)
        try desk.save(copy)
        let names = try files(books)
        var hashes: [String:String] = [:]
        for name in metadata + names {
            let file = stage.appendingPathComponent(name)
            if !metadata.contains(name) {
                let original = library.root.appendingPathComponent(name)
                hashes[name] = try hash(original)
                try fm.copyItem(at: original, to: file)
            } else { hashes[name] = try hash(file) }
        }
        try JSONEncoder().encode(Manifest(version: 1, hashes: hashes)).write(to: stage.appendingPathComponent("manifest.json"))
        _ = try verify(stage)
        try fm.moveItem(at: stage, to: destination)
        return destination
    }
    static func restore(_ source: URL, into parent: URL) throws -> UUID {
        let paths = try verify(source)
        let id = UUID()
        let stage = parent.appendingPathComponent(".restore-" + id.uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: stage) }
        for name in paths + ["manifest.json"] {
            try Task.checkCancellation()
            try fm.copyItem(at: source.appendingPathComponent(name), to: stage.appendingPathComponent(name))
        }
        _ = try verify(stage)
        try fm.removeItem(at: stage.appendingPathComponent("manifest.json"))
        try fm.moveItem(at: stage, to: parent.appendingPathComponent(id.uuidString))
        return id
    }
    static func daily(_ library: Library, books: [Book], desk: Workspace) throws {
        guard !books.isEmpty else { return }
        let root = library.root.appendingPathComponent("Snapshots")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let existing = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.creationDateKey])
            .filter { $0.lastPathComponent.hasPrefix("Ryzomatic-") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        if let date = try existing.first?.resourceValues(forKeys: [.creationDateKey]).creationDate,
           Calendar.current.isDateInToday(date) { return }
        _ = try snapshot(library, books: books, desk: desk, into: root)
        for old in existing.dropFirst(2) where (try? verify(old)) != nil { try fm.removeItem(at: old) }
    }
    static func storage(_ library: Library, books: [Book], compact: Bool) throws -> String {
        var known: [String:URL] = [:]
        var bytes = 0, duplicates = 0, cloned = 0
        for path in try files(books) {
            let url = library.root.appendingPathComponent(path)
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            bytes += size
            let key = try hash(url)
            guard let prior = known[key] else { known[key] = url; continue }
            duplicates += 1
            guard compact, fm.contentsEqual(atPath: prior.path, andPath: url.path) else { continue }
            // APFS copy-on-write retains both IDs and independent annotations.
            let temp = library.root.appendingPathComponent(".clone-" + UUID().uuidString)
            defer { try? fm.removeItem(at: temp) }
            if clonefile(prior.path, temp.path, 0) == 0, try hash(temp) == key {
                _ = try fm.replaceItemAt(url, withItemAt: temp)
                cloned += 1
            }
        }
        let size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
        return "\(books.count) documents · \(size) logical size · \(duplicates) duplicate files · \(cloned) APFS clones created"
    }
    static func verifyModels(root: URL, cache: URL, repair: Bool) throws -> Int {
        let source = root.appendingPathComponent("models")
        let inventory = try JSONDecoder().decode([String:String].self, from: Data(contentsOf: root.appendingPathComponent("Checksums.json")))
        for name in inventory.keys.sorted() {
            guard !name.hasPrefix("/"), !name.split(separator: "/").contains("..") else { throw LocalError("Invalid resource path") }
            let original = root.appendingPathComponent(name)
            guard try hash(original) == inventory[name] else { throw LocalError("Reinstall the damaged app: " + name) }
            guard name.hasPrefix("models/") else { continue }
            let path = String(name.dropFirst("models/".count))
            let target = cache.appendingPathComponent(path)
            if (try? hash(target)) == inventory[name] { continue }
            guard repair else { throw LocalError("Repair required: " + path) }
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let tmp = target.deletingLastPathComponent().appendingPathComponent(".repair-" + UUID().uuidString)
            defer { try? fm.removeItem(at: tmp) }
            try fm.copyItem(at: source.appendingPathComponent(path), to: tmp)
            guard try hash(tmp) == inventory[name] else { throw LocalError("Repair copy failed verification") }
            if fm.fileExists(atPath: target.path) { _ = try fm.replaceItemAt(target, withItemAt: tmp) }
            else { try fm.moveItem(at: tmp, to: target) }
        }
        return inventory.count
    }
}
