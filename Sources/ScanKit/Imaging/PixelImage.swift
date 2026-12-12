import Foundation

/// A platform-light RGBA8 raster: row-major, 4 bytes per pixel (R, G, B, A). A pure value type so all
/// image processing is unit-testable with no image files, no CoreGraphics and no hardware. The app
/// decodes a scan's `Data` into one of these (see `PixelImageCodec`), runs the pure filters, and
/// re-encodes.
public struct PixelImage: Sendable, Equatable {
    public let width: Int
    public let height: Int
    /// `width * height * 4` bytes, row-major, RGBA.
    public var pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        precondition(width >= 0 && height >= 0, "negative dimensions")
        precondition(pixels.count == width * height * 4, "pixel buffer size mismatch")
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// A solid-colour image (default opaque black).
    public init(width: Int, height: Int, rgba: (UInt8, UInt8, UInt8, UInt8) = (0, 0, 0, 255)) {
        var p = [UInt8](repeating: 0, count: width * height * 4)
        var i = 0
        while i < p.count {
            p[i] = rgba.0
            p[i + 1] = rgba.1
            p[i + 2] = rgba.2
            p[i + 3] = rgba.3
            i += 4
        }
        self.init(width: width, height: height, pixels: p)
    }

    /// Byte offset of pixel `(x, y)`'s red channel.
    @inline(__always)
    public func index(_ x: Int, _ y: Int) -> Int { (y * width + x) * 4 }

    public var isEmpty: Bool { width == 0 || height == 0 }
}

/// An integer rectangle on a `PixelImage`, origin top-left.
public struct PixelRect: Sendable, Equatable {
    public let x: Int
    public let y: Int
    public let width: Int
    public let height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}
