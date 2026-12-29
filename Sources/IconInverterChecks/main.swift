import AppKit
import IconInverterCore

// End-to-end checks against a throwaway app bundle and library in a temporary folder.
var failures = 0
func check(_ ok: Bool, _ what: String) {
    print(ok ? "ok    \(what)" : "FAIL  \(what)")
    if !ok { failures += 1 }
}
func throwsError(_ body: () throws -> Void) -> Bool { do { try body(); return false } catch { return true } }

let fm = FileManager.default
let root = fm.temporaryDirectory.appendingPathComponent("IconInverterChecks-\(UUID().uuidString)").resolvingSymlinksInPath()
defer { try? fm.removeItem(at: root) }

func context(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}
func writePNG(_ image: CGImage, _ url: URL) throws {
    try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!.write(to: url)
}

do {
    let app = root.appendingPathComponent("Fake.app")
    try fm.createDirectory(at: app.appendingPathComponent("Contents"), withIntermediateDirectories: true)
    let plist: [String: Any] = ["CFBundleIdentifier": "test.iconinverter.fake.\(UUID().uuidString)", "CFBundlePackageType": "APPL"]
    try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        .write(to: app.appendingPathComponent("Contents/Info.plist"))

    // Like the Zen artwork: a solid tile, off-centre, above a faint shadow.
    let ctx = context(300, 400)
    ctx.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.1)); ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 200))
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 20, y: 150, width: 250, height: 250))
    let art = ctx.makeImage()!
    let png = root.appendingPathComponent("art.png")
    try writePNG(art, png)

    check(try IconRenderer.solidBounds(of: art) == CGRect(x: 20, y: 0, width: 250, height: 250), "shadow and padding are trimmed")
    let fitted = try IconRenderer.render(art, options: IconOptions())
    check(try IconRenderer.solidBounds(of: fitted) == CGRect(x: 100, y: 100, width: 824, height: 824), "artwork lands on the icon grid")
    let rounded = try IconRenderer.render(art, options: IconOptions(roundCorners: true))
    let corner = NSBitmapImageRep(cgImage: rounded).colorAt(x: 104, y: 104)!.alphaComponent
    check(corner == 0, "corners are rounded")

    let svg = root.appendingPathComponent("small.svg")
    try Data("<svg xmlns='http://www.w3.org/2000/svg' width='24' height='24'><rect width='24' height='24' fill='red'/></svg>".utf8).write(to: svg)
    check(try IconRenderer.load(svg).width == 1024, "small vector art is drawn at full size")

    let folder = root.appendingPathComponent("Library")
    let library = try Library(folder: folder)
    let id = try library.add(app: app).id
    func status() -> Status { library.status(library.entry(id)!) }
    check(status() == .needsImage, "new app needs an image")
    check(try library.add(app: app).id == id && library.entries.count == 1, "adding twice keeps one entry")
    check(throwsError { try library.setImage(app.appendingPathComponent("Contents/Info.plist"), for: id) }, "non-image is rejected")

    try library.setImage(png, for: id)
    try fm.removeItem(at: png)
    check(status() == .pending, "image chosen, not applied")
    try library.apply(id)
    check(status() == .applied, "icon applied, with the source image deleted")

    // An update that replaces the bundle.
    let contents = try fm.contentsOfDirectory(atPath: app.path)
    check(contents.count == 2, "bundle holds only Contents and the icon file")
    let fresh = root.appendingPathComponent("Fresh.app")
    try fm.createDirectory(at: fresh, withIntermediateDirectories: true)
    try fm.moveItem(at: app.appendingPathComponent("Contents"), to: fresh.appendingPathComponent("Contents"))
    try fm.removeItem(at: app)
    check(status() == .appMissing, "missing app is noticed")
    try fm.moveItem(at: fresh, to: app)
    check(status() == .reverted, "update is noticed as reverted")
    try library.apply(id)
    check(status() == .applied, "reapplied after the update")

    let reloaded = try Library(folder: folder)
    check(reloaded.entries == library.entries, "library survives a relaunch")

    try BundleIcon.apply(rounded, to: app)
    check(status() == .replaced, "someone else's custom icon is noticed")
    try library.restoreOriginal(id)
    check(BundleIcon.fingerprint(app) == nil && status() == .pending, "original icon restored")
    try library.restoreOriginal(id)
    check(true, "restoring twice is harmless")

    try library.remove(id)
    check(try library.entries.isEmpty && fm.contentsOfDirectory(atPath: folder.appendingPathComponent("Images").path).isEmpty, "removal cleans up")

    try Data("not json".utf8).write(to: folder.appendingPathComponent("library.json"))
    let damaged = try Library(folder: folder)
    check(damaged.entries.isEmpty && damaged.loadWarning != nil, "damaged library is set aside")
} catch {
    check(false, "unexpected error: \(error.localizedDescription)")
}
print(failures == 0 ? "All checks passed" : "\(failures) failed")
try? fm.removeItem(at: root)
exit(failures == 0 ? 0 : 1)
