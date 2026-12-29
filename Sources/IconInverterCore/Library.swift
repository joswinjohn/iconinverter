import AppKit

public struct Entry: Codable, Identifiable, Equatable {
    public let id: UUID
    public var name: String
    public var bundleID: String?
    public var path: String
    /// File name of our own copy of the artwork, inside the library's Images folder.
    public var imageFile: String?
    public var options: IconOptions
    /// Hash of the icon we last applied; nil when the current settings haven't been applied.
    public var appliedFingerprint: String?
}

public enum Status: Equatable {
    case applied, reverted, replaced, pending, needsImage, appMissing

    public var text: String {
        switch self {
        case .applied: return "Custom icon applied"
        case .reverted: return "Reverted to original"
        case .replaced: return "Has a different custom icon"
        case .pending: return "Not applied yet"
        case .needsImage: return "Choose an icon"
        case .appMissing: return "App not found"
        }
    }
}

/// The saved list of apps and the artwork chosen for each.
public final class Library {
    public private(set) var entries: [Entry] = []
    /// Set when a damaged library file was moved aside at launch.
    public private(set) var loadWarning: String?
    let folder: URL
    var file: URL { folder.appendingPathComponent("library.json") }
    var images: URL { folder.appendingPathComponent("Images") }

    public static var defaultFolder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("IconInverter")
    }

    public init(folder: URL = Library.defaultFolder) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        let data = try Data(contentsOf: file)
        do {
            entries = try JSONDecoder().decode([Entry].self, from: data)
        } catch {
            let aside = folder.appendingPathComponent("library-damaged-\(UUID().uuidString.prefix(8)).json")
            try FileManager.default.moveItem(at: file, to: aside)
            loadWarning = "The saved list couldn't be read, so it was moved to \(aside.path)."
        }
    }

    func save() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(entries).write(to: file, options: .atomic)
    }

    public func entry(_ id: UUID) -> Entry? { entries.first { $0.id == id } }

    func update(_ id: UUID, _ change: (inout Entry) -> Void) throws {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        change(&entries[i])
        try save()
    }

    /// The app's location. Falls back to its bundle ID in case it was moved.
    public func appURL(_ e: Entry) -> URL? {
        if FileManager.default.fileExists(atPath: e.path) { return URL(fileURLWithPath: e.path) }
        return e.bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
    }

    public func imageURL(_ e: Entry) -> URL? { e.imageFile.map { images.appendingPathComponent($0) } }

    public func status(_ e: Entry) -> Status {
        guard let app = appURL(e) else { return .appMissing }
        guard e.imageFile != nil else { return .needsImage }
        guard let expected = e.appliedFingerprint else { return .pending }
        guard let current = BundleIcon.fingerprint(app) else { return .reverted }
        return current == expected ? .applied : .replaced
    }

    /// Adds an app, or returns the existing entry if it's already listed.
    @discardableResult
    public func add(app: URL) throws -> Entry {
        let app = app.resolvingSymlinksInPath()
        guard app.pathExtension == "app", let bundle = Bundle(url: app) else {
            throw IconError("“\(app.lastPathComponent)” isn't an application.")
        }
        if let existing = entries.first(where: { $0.path == app.path }) { return existing }
        let entry = Entry(id: UUID(), name: app.deletingPathExtension().lastPathComponent,
                          bundleID: bundle.bundleIdentifier, path: app.path, options: IconOptions())
        entries.append(entry)
        entries.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        try save()
        return entry
    }

    /// Copies the artwork into the library, so the original file can be deleted.
    public func setImage(_ source: URL, for id: UUID) throws {
        guard let old = entry(id) else { return }
        _ = try IconRenderer.solidBounds(of: IconRenderer.load(source)) // reject unusable files up front
        let name = UUID().uuidString + "." + source.pathExtension
        try FileManager.default.copyItem(at: source, to: images.appendingPathComponent(name))
        try update(id) { $0.imageFile = name; $0.appliedFingerprint = nil }
        if let previous = imageURL(old) { try? FileManager.default.removeItem(at: previous) }
    }

    public func setOptions(_ options: IconOptions, for id: UUID) throws {
        try update(id) { $0.options = options; $0.appliedFingerprint = nil }
    }

    public func render(_ e: Entry) throws -> CGImage? {
        guard let url = imageURL(e) else { return nil }
        return try IconRenderer.render(IconRenderer.load(url), options: e.options)
    }

    public func apply(_ id: UUID) throws {
        guard let e = entry(id) else { return }
        guard let app = appURL(e) else { throw IconError("\(e.name) couldn't be found.") }
        guard let icon = try render(e) else { throw IconError("Choose an icon for \(e.name) first.") }
        let print = try BundleIcon.apply(icon, to: app)
        try update(id) { $0.appliedFingerprint = print; $0.path = app.path }
    }

    public func restoreOriginal(_ id: UUID) throws {
        guard let e = entry(id) else { return }
        guard let app = appURL(e) else { throw IconError("\(e.name) couldn't be found.") }
        try BundleIcon.restore(app)
        try update(id) { $0.appliedFingerprint = nil }
    }

    /// Forgets an app. Its current icon is left as it is.
    public func remove(_ id: UUID) throws {
        guard let e = entry(id) else { return }
        entries.removeAll { $0.id == id }
        try save()
        if let url = imageURL(e) { try? FileManager.default.removeItem(at: url) }
    }
}
