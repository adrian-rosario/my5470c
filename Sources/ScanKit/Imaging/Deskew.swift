import Foundation

/// Rotation and automatic skew correction, pure and deterministic like the other filters.
///
/// Skew is estimated by the classic projection-profile method: a straight document has strong
/// horizontal structure, so the variance of its per-row darkness profile peaks when the content is
/// level. We try a range of angles, pick the one that maximises that variance, and rotate back.
extension PixelImage {

    /// Rotate the image about its centre by `degrees`, keeping the same canvas size. Sampling is
    /// bilinear; pixels that fall outside the source are filled with the top-left corner colour
    /// (the scanner-lid background). A tiny angle is a no-op.
    public func rotated(byDegrees degrees: Double) -> PixelImage {
        guard width > 0, height > 0, abs(degrees) > 1e-6 else { return self }
        let rad = degrees * .pi / 180
        let c = cos(rad)
        let s = sin(rad)
        let cx = Double(width) / 2
        let cy = Double(height) / 2
        let bg0 = pixels[index(0, 0)]
        let bg1 = pixels[index(0, 0) + 1]
        let bg2 = pixels[index(0, 0) + 2]

        var out = pixels
        for y in 0..<height {
            for x in 0..<width {
                let dx = Double(x) - cx
                let dy = Double(y) - cy
                // Inverse map: where in the source does this destination pixel sample from.
                let sx = c * dx + s * dy + cx
                let sy = -s * dx + c * dy + cy
                let i = index(x, y)
                if sx < 0 || sy < 0 || sx > Double(width - 1) || sy > Double(height - 1) {
                    out[i] = bg0
                    out[i + 1] = bg1
                    out[i + 2] = bg2
                    out[i + 3] = 255
                    continue
                }
                let x0 = Int(sx)
                let y0 = Int(sy)
                let x1 = min(x0 + 1, width - 1)
                let y1 = min(y0 + 1, height - 1)
                let fx = sx - Double(x0)
                let fy = sy - Double(y0)
                for ch in 0..<3 {
                    let p00 = Double(pixels[index(x0, y0) + ch])
                    let p10 = Double(pixels[index(x1, y0) + ch])
                    let p01 = Double(pixels[index(x0, y1) + ch])
                    let p11 = Double(pixels[index(x1, y1) + ch])
                    let top = p00 + (p10 - p00) * fx
                    let bot = p01 + (p11 - p01) * fx
                    let v = top + (bot - top) * fy
                    out[i + ch] = UInt8(max(0, min(255, v.rounded())))
                }
                out[i + 3] = 255
            }
        }
        return PixelImage(width: width, height: height, pixels: out)
    }

    /// The content's skew angle in degrees (positive = the correction `deskew` will rotate by,
    /// negated). Estimated on a downscaled grayscale copy for speed.
    public func estimateSkewAngle(maxAngle: Double = 8, step: Double = 0.5) -> Double {
        guard width > 1, height > 1, maxAngle > 0, step > 0 else { return 0 }
        let work = resizedNearest(toMaxDimension: 240).grayscale()
        var best = 0.0
        var bestScore = -1.0
        var a = -maxAngle
        while a <= maxAngle + 1e-9 {
            let score = work.rotated(byDegrees: -a).horizontalProfileVariance()
            if score > bestScore {
                bestScore = score
                best = a
            }
            a += step
        }
        return best
    }

    /// Straighten the image: estimate the skew, then rotate it out. A skew below `minAngle` is left
    /// alone (fail-safe — never rotate on noise).
    public func deskew(maxAngle: Double = 8, step: Double = 0.5, minAngle: Double = 0.2)
        -> PixelImage
    {
        let angle = estimateSkewAngle(maxAngle: maxAngle, step: step)
        guard abs(angle) >= minAngle else { return self }
        return rotated(byDegrees: -angle)
    }

    /// Variance of the per-row darkness profile — high when horizontal structure is aligned.
    func horizontalProfileVariance() -> Double {
        guard width > 0, height > 0 else { return 0 }
        var profile = [Double](repeating: 0, count: height)
        for y in 0..<height {
            var sum = 0.0
            let row = y * width * 4
            for x in 0..<width { sum += 255 - Double(pixels[row + x * 4]) }
            profile[y] = sum
        }
        let mean = profile.reduce(0, +) / Double(height)
        var v = 0.0
        for p in profile { v += (p - mean) * (p - mean) }
        return v / Double(height)
    }

    /// Nearest-neighbour downscale so the longest side is at most `maxDimension` (used only for the
    /// skew estimate, where fidelity doesn't matter). Returns self if already small enough.
    func resizedNearest(toMaxDimension maxDimension: Int) -> PixelImage {
        let longest = max(width, height)
        guard longest > maxDimension, maxDimension > 0 else { return self }
        let scale = Double(maxDimension) / Double(longest)
        let nw = max(1, Int((Double(width) * scale).rounded()))
        let nh = max(1, Int((Double(height) * scale).rounded()))
        var p = [UInt8](repeating: 0, count: nw * nh * 4)
        for y in 0..<nh {
            let sy = min(height - 1, Int(Double(y) / scale))
            for x in 0..<nw {
                let sx = min(width - 1, Int(Double(x) / scale))
                let si = (sy * width + sx) * 4
                let di = (y * nw + x) * 4
                p[di] = pixels[si]
                p[di + 1] = pixels[si + 1]
                p[di + 2] = pixels[si + 2]
                p[di + 3] = pixels[si + 3]
            }
        }
        return PixelImage(width: nw, height: nh, pixels: p)
    }
}
