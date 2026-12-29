import AppKit
import CryptoKit

/// Reads and writes the Finder custom icon of an app. The app's own files are never touched:
/// macOS keeps a custom icon in a hidden "Icon\r" file beside Contents, plus a flag on the bundle.
public enum BundleIcon {
    static func iconFile(_ app: URL) -> URL { app.appendingPathComponent("Icon\r") }

    static func hasCustomIconFlag(_ app: URL) -> Bool {
        var info = [UInt8](repeating: 0, count: 32)
        let n = getxattr(app.path, "com.apple.FinderInfo", &info, 32, 0, 0)
        return n >= 10 && info[8] & 0x04 != 0 // kHasCustomIcon
    }

    /// Hash of the current custom icon, or nil when the app shows its own icon.
    public static func fingerprint(_ app: URL) -> String? {
        guard hasCustomIconFlag(app) else { return nil }
        let path = iconFile(app).path
        let size = getxattr(path, "com.apple.ResourceFork", nil, 0, 0, 0)
        guard size > 0 else { return nil }
        var data = Data(count: size)
        let read = data.withUnsafeMutableBytes { getxattr(path, "com.apple.ResourceFork", $0.baseAddress, size, 0, 0) }
        guard read == size else { return nil }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static let permissionHelp = """
        macOS blocked the change. Allow IconInverter under System Settings > Privacy & Security > \
        App Management, then try again. Apps built into macOS can't be changed, and apps owned by \
        another user account may not be either.
        """

    @discardableResult
    public static func apply(_ icon: CGImage, to app: URL) throws -> String {
        let image = NSImage(cgImage: icon, size: NSSize(width: 512, height: 512))
        guard NSWorkspace.shared.setIcon(image, forFile: app.path, options: []),
              let print = fingerprint(app) else { throw IconError(permissionHelp) }
        return print
    }

    public static func restore(_ app: URL) throws {
        // Clearing an icon that isn't there can report failure, so only judge the outcome.
        _ = NSWorkspace.shared.setIcon(nil, forFile: app.path, options: [])
        guard fingerprint(app) == nil else { throw IconError(permissionHelp) }
    }
}
