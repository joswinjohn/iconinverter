import AppKit

public struct IconOptions: Codable, Equatable {
    /// Trim shadows and empty edges, then add the standard macOS icon margin.
    public var fitToIconGrid: Bool
    /// Clip to a rounded rectangle, for square artwork with no shape of its own.
    public var roundCorners: Bool

    public init(fitToIconGrid: Bool = true, roundCorners: Bool = false) {
        self.fitToIconGrid = fitToIconGrid
        self.roundCorners = roundCorners
    }
}

public struct IconError: LocalizedError {
    public let errorDescription: String?
    public init(_ message: String) { errorDescription = message }
}

public enum IconRenderer {
    public static let canvas = 1024
    static let tile = 824.0          // artwork size on Apple's 1024 px icon grid
    static let cornerRadius = 185.0  // for an 824 px tile

    static func makeContext(_ width: Int, _ height: Int) throws -> CGContext {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw IconError("Couldn't create a drawing surface for the icon.") }
        ctx.interpolationQuality = .high
        return ctx
    }

    /// Loads any format AppKit can read (PNG, WebP, ICNS, SVG, PDF…) as a bitmap.
    public static func load(_ url: URL) throws -> CGImage {
        guard let image = NSImage(contentsOf: url), image.size.width > 0, image.size.height > 0,
              let rep = image.representations.max(by: { $0.pixelsWide < $1.pixelsWide })
        else { throw IconError("“\(url.lastPathComponent)” isn't an image macOS can read.") }

        // Vector artwork has no useful pixel size, so scale it up to the canvas.
        var width = Double(rep.pixelsWide), height = Double(rep.pixelsHigh)
        let isVector = width <= 0 || height <= 0 || rep is NSPDFImageRep || url.pathExtension.lowercased() == "svg"
        if isVector { width = image.size.width; height = image.size.height }
        let longest = max(width, height)
        let limit = 2048.0
        let scale = isVector ? Double(canvas) / longest : min(1, limit / longest)
        let w = max(1, Int((width * scale).rounded())), h = max(1, Int((height * scale).rounded()))

        let ctx = try makeContext(w, h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        rep.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()
        guard let result = ctx.makeImage() else { throw IconError("Couldn't read the image.") }
        return result
    }

    /// Bounds of the solid artwork in top-left pixel coordinates. Soft shadows fall below the threshold.
    public static func solidBounds(of image: CGImage) throws -> CGRect {
        let w = image.width, h = image.height
        let ctx = try makeContext(w, h)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { throw IconError("Couldn't read the image.") }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)

        func bounds(minAlpha: UInt8) -> CGRect? {
            var x0 = w, y0 = h, x1 = -1, y1 = -1
            for y in 0..<h {
                for x in 0..<w where px[(y * w + x) * 4 + 3] >= minAlpha {
                    x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
                }
            }
            return x1 < 0 ? nil : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)
        }
        guard let rect = bounds(minAlpha: 128) ?? bounds(minAlpha: 1) else {
            throw IconError("That image is completely transparent.")
        }
        return rect
    }

    public static func render(_ source: CGImage, options: IconOptions) throws -> CGImage {
        var art = source
        if options.fitToIconGrid, let cropped = source.cropping(to: try solidBounds(of: source)) { art = cropped }

        let size = Double(canvas)
        let box = options.fitToIconGrid ? tile : size
        let scale = min(box / Double(art.width), box / Double(art.height))
        let w = Double(art.width) * scale, h = Double(art.height) * scale
        let rect = CGRect(x: (size - w) / 2, y: (size - h) / 2, width: w, height: h)

        let ctx = try makeContext(canvas, canvas)
        if options.roundCorners {
            let radius = min(cornerRadius * box / tile, min(w, h) / 2)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.clip()
        }
        ctx.draw(art, in: rect)
        guard let result = ctx.makeImage() else { throw IconError("Couldn't render the icon.") }
        return result
    }
}
