// Lets the Mac reader's model, search and narration files compile for iPadOS unchanged.
// Only this folder is iPad code. Everything under ../macos stays owned by the Mac app.
@_exported import Combine
@_exported import CoreText
@_exported import UIKit

typealias NSColor = UIColor
typealias NSFont = UIFont

/// iPadOS cannot launch helper programs. The shared files only reach this for the bundled
/// model server and neural voices, which already report themselves as not installed here.
final class Process: @unchecked Sendable {
    var executableURL: URL?
    var currentDirectoryURL: URL?
    var arguments: [String]?
    var environment: [String:String]?
    var standardInput: Any?
    var standardOutput: Any?
    var standardError: Any?
    let isRunning = false
    let processIdentifier: Int32 = 0
    let terminationStatus: Int32 = 1
    func run() throws { throw LocalError("This feature needs the Mac app.") }
    func terminate() {}
    func waitUntilExit() {}
}

extension UIImage {
    func cgImage(forProposedRect rect: UnsafeMutablePointer<CGRect>?, context: Any?, hints: [String:Any]?) -> CGImage? {
        cgImage
    }
}

extension NSAttributedString.DocumentType {
    /// Word export is a Mac feature. UIKit rejects this type with an error instead of writing a bad file.
    static let officeOpenXML = NSAttributedString.DocumentType(rawValue: "NSOfficeOpenXML")
}
