import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The seam between encoded image bytes (PNG/TIFF `Data`) and the pure `PixelImage` buffer. This is
/// the only imaging code that touches CoreGraphics/ImageIO, kept separate so the filters stay pure
/// and testable. Mirrors the `ProcessRunning` subprocess seam: platform I/O on one side, pure logic
/// on the other.
public enum PixelImageCodec {

    /// Decode PNG/TIFF (or any ImageIO-readable) bytes into an RGBA8 `PixelImage`. Returns `nil` on
    /// unreadable input (fail closed — callers keep the raw bytes).
    public static func decode(_ data: Data) -> PixelImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let cg = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }

        let w = cg.width
        let h = cg.height
        guard w > 0, h > 0 else { return nil }

        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard
                let ctx = CGContext(
                    data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                    bytesPerRow: w * 4, space: colorSpace, bitmapInfo: bitmapInfo)
            else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? PixelImage(width: w, height: h, pixels: buffer) : nil
    }

    /// Encode a `PixelImage` to PNG or TIFF bytes. Returns `nil` on failure (fail closed).
    public static func encode(_ image: PixelImage, as format: ScanFormat) -> Data? {
        guard let cg = cgImage(from: image) else { return nil }
        let type = (format == .png ? UTType.png : UTType.tiff).identifier as CFString
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return out as Data
    }

    /// A `CGImage` view of the buffer, for display without a re-decode.
    public static func cgImage(from image: PixelImage) -> CGImage? {
        guard !image.isEmpty else { return nil }
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(image.pixels) as CFData) else { return nil }
        return CGImage(
            width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: image.width * 4, space: colorSpace, bitmapInfo: bitmapInfo,
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
