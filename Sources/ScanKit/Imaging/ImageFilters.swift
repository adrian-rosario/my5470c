import Foundation

/// Descreen strength presets. Printed material carries a halftone dot screen that beats against the
/// scan grid into moiré; a low-pass tuned to the screen frequency removes it. Stronger = more blur.
public enum DescreenStrength: String, Sendable, CaseIterable {
    case off, light, medium, strong

    /// The Gaussian radius (in pixels) this preset blurs by. `off` is a no-op.
    var radius: Double {
        switch self {
        case .off: return 0
        case .light: return 1.0
        case .medium: return 1.8
        case .strong: return 2.6
        }
    }
}

/// Pure, deterministic image filters over `PixelImage`. No CoreGraphics, no I/O — every one is a
/// value→value transform, unit-tested on synthetic buffers. Alpha is preserved untouched throughout.
extension PixelImage {

    /// Rec. 709 luminance, written to all three channels (a neutral grayscale).
    public func grayscale() -> PixelImage {
        var p = pixels
        var i = 0
        while i < p.count {
            let y = luma(p[i], p[i + 1], p[i + 2])
            p[i] = y
            p[i + 1] = y
            p[i + 2] = y
            i += 4
        }
        return PixelImage(width: width, height: height, pixels: p)
    }

    /// Threshold to pure black/white on luminance.
    public func blackAndWhite(threshold: UInt8 = 128) -> PixelImage {
        var p = pixels
        var i = 0
        while i < p.count {
            let v: UInt8 = luma(p[i], p[i + 1], p[i + 2]) >= threshold ? 255 : 0
            p[i] = v
            p[i + 1] = v
            p[i + 2] = v
            i += 4
        }
        return PixelImage(width: width, height: height, pixels: p)
    }

    /// Separable Gaussian blur of the RGB channels (alpha untouched). Edges clamp.
    public func gaussianBlur(radius: Double) -> PixelImage {
        guard radius > 0.01, width > 0, height > 0 else { return self }
        let sigma = max(radius, 0.1)
        let kr = max(1, Int((sigma * 3).rounded()))
        var kernel = [Double](repeating: 0, count: 2 * kr + 1)
        var sum = 0.0
        for k in -kr...kr {
            let v = exp(-Double(k * k) / (2 * sigma * sigma))
            kernel[k + kr] = v
            sum += v
        }
        for i in kernel.indices { kernel[i] /= sum }

        let horizontal = convolve1D(
            pixels, width: width, height: height, kernel: kernel, horizontal: true)
        let both = convolve1D(
            horizontal, width: width, height: height, kernel: kernel, horizontal: false)
        return PixelImage(width: width, height: height, pixels: both)
    }

    /// Unsharp mask: add back a scaled high-pass (original minus blurred) to restore edge contrast.
    public func unsharpMask(amount: Double = 0.6, radius: Double = 1.5, threshold: Int = 0)
        -> PixelImage
    {
        guard amount > 0 else { return self }
        let blurred = gaussianBlur(radius: radius).pixels
        var p = pixels
        var i = 0
        while i < p.count {
            for c in 0..<3 {
                let orig = Double(p[i + c])
                let diff = orig - Double(blurred[i + c])
                if abs(diff) >= Double(threshold) {
                    p[i + c] = clampByte(orig + amount * diff)
                }
            }
            i += 4
        }
        return PixelImage(width: width, height: height, pixels: p)
    }

    /// Descreen a scan of printed material: a low-pass at the preset's radius, then a mild unsharp to
    /// recover line edges. `off` returns the image unchanged.
    public func descreen(_ strength: DescreenStrength) -> PixelImage {
        guard strength != .off else { return self }
        let r = strength.radius
        return gaussianBlur(radius: r).unsharpMask(amount: 0.5, radius: r, threshold: 0)
    }

    /// The bounding box of content that differs from the background (estimated from the four
    /// corners). `nil` when nothing differs — fail closed, so auto-crop never crops to nothing.
    public func contentRect(backgroundTolerance: Int = 28) -> PixelRect? {
        guard width > 0, height > 0 else { return nil }
        let corners = [
            index(0, 0), index(width - 1, 0), index(0, height - 1), index(width - 1, height - 1),
        ]
        var br = 0
        var bg = 0
        var bb = 0
        for c in corners {
            br += Int(pixels[c])
            bg += Int(pixels[c + 1])
            bb += Int(pixels[c + 2])
        }
        br /= 4
        bg /= 4
        bb /= 4

        var minX = width
        var minY = height
        var maxX = -1
        var maxY = -1
        let limit = backgroundTolerance * 3
        for y in 0..<height {
            for x in 0..<width {
                let i = index(x, y)
                let d =
                    abs(Int(pixels[i]) - br) + abs(Int(pixels[i + 1]) - bg)
                    + abs(Int(pixels[i + 2]) - bb)
                if d > limit {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }
        return PixelRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }

    /// Crop to `rect`, clamped to the image bounds.
    public func cropped(to rect: PixelRect) -> PixelImage {
        let x0 = max(0, rect.x)
        let y0 = max(0, rect.y)
        let x1 = min(width, rect.x + rect.width)
        let y1 = min(height, rect.y + rect.height)
        let w = max(0, x1 - x0)
        let h = max(0, y1 - y0)
        guard w > 0, h > 0 else { return self }
        var p = [UInt8](repeating: 0, count: w * h * 4)
        let rowBytes = w * 4
        for yy in 0..<h {
            let src = ((y0 + yy) * width + x0) * 4
            let dst = yy * rowBytes
            for k in 0..<rowBytes { p[dst + k] = pixels[src + k] }
        }
        return PixelImage(width: w, height: h, pixels: p)
    }
}

/// Rec. 709 luminance of one pixel, rounded to a byte.
@inline(__always)
private func luma(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> UInt8 {
    clampByte(0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b))
}

@inline(__always)
private func clampByte(_ v: Double) -> UInt8 {
    UInt8(max(0, min(255, v.rounded())))
}

/// One pass of a separable 1D convolution over the RGB channels, clamping at the edges. Alpha is
/// carried through unchanged (the destination starts as a copy of the source).
private func convolve1D(
    _ src: [UInt8], width: Int, height: Int, kernel: [Double], horizontal: Bool
) -> [UInt8] {
    var dst = src
    let kr = kernel.count / 2
    for y in 0..<height {
        for x in 0..<width {
            var r = 0.0
            var g = 0.0
            var b = 0.0
            for k in -kr...kr {
                let xx = horizontal ? min(max(x + k, 0), width - 1) : x
                let yy = horizontal ? y : min(max(y + k, 0), height - 1)
                let idx = (yy * width + xx) * 4
                let w = kernel[k + kr]
                r += Double(src[idx]) * w
                g += Double(src[idx + 1]) * w
                b += Double(src[idx + 2]) * w
            }
            let idx = (y * width + x) * 4
            dst[idx] = clampByte(r)
            dst[idx + 1] = clampByte(g)
            dst[idx + 2] = clampByte(b)
        }
    }
    return dst
}
