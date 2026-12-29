// Draws IconInverter's own icon: a tile split into opposite halves. Usage: make-icon <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let dark = NSColor(srgbRed: 0.10, green: 0.11, blue: 0.14, alpha: 1), light = NSColor(srgbRed: 0.95, green: 0.94, blue: 0.89, alpha: 1)

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current!.cgContext.scaleBy(x: Double(px) / 1024, y: Double(px) / 1024)
        NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).addClip()
        let circle = NSBezierPath(ovalIn: NSRect(x: 272, y: 272, width: 480, height: 480))
        for (x, back, front) in [(0.0, dark, light), (512.0, light, dark)] {
            NSGraphicsContext.saveGraphicsState()
            let half = NSRect(x: x, y: 0, width: 512, height: 1024)
            NSBezierPath(rect: half).addClip()
            back.setFill(); half.fill()
            front.setFill(); circle.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.current!.flushGraphics()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
    }
}
