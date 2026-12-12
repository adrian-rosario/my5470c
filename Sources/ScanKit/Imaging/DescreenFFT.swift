import Foundation

extension PixelImage {

    /// Frequency-domain descreen: find the halftone screen's dominant periodic peak and notch out
    /// just that radial band, leaving other detail intact. Higher fidelity than the Gaussian
    /// `descreen` (which low-passes everything), at a much higher cost — run on demand, not live.
    ///
    /// Each RGB channel is transformed on a padded power-of-two square, the dominant frequency peak
    /// outside a protected low-frequency disk is located, a radial notch around that radius is
    /// zeroed (symmetric by construction, so the result stays real), and the channel is inverse-
    /// transformed. `off` returns the image unchanged.
    public func descreenFFT(_ strength: DescreenStrength) -> PixelImage {
        guard strength != .off, width > 1, height > 1 else { return self }

        let size = FFT.nextPowerOfTwo(max(width, height))
        let half = size / 2
        let protectRadius = Double(size) * 0.04  // keep large structures (low frequencies)
        let notchHalfWidth = Double(size) * (0.008 + 0.010 * strengthFactor(strength))

        var out = pixels
        for channel in 0..<3 {
            var re = [Double](repeating: 0, count: size * size)
            var im = [Double](repeating: 0, count: size * size)

            // Load the channel into the padded plane, replicating the edge pixels.
            for y in 0..<size {
                let sy = min(y, height - 1)
                for x in 0..<size {
                    let sx = min(x, width - 1)
                    re[y * size + x] = Double(pixels[(sy * width + sx) * 4 + channel])
                }
            }

            FFT.transform2D(&re, &im, width: size, height: size, inverse: false)

            // Dominant peak radius outside the protected disk.
            var peakMag = -1.0
            var peakRadius = 0.0
            for v in 0..<size {
                let fy = Double(v < half ? v : v - size)
                for u in 0..<size {
                    let fx = Double(u < half ? u : u - size)
                    let r = (fx * fx + fy * fy).squareRoot()
                    if r < protectRadius { continue }
                    let idx = v * size + u
                    let mag = re[idx] * re[idx] + im[idx] * im[idx]
                    if mag > peakMag {
                        peakMag = mag
                        peakRadius = r
                    }
                }
            }

            // Zero a radial band around that peak.
            if peakRadius > 0 {
                for v in 0..<size {
                    let fy = Double(v < half ? v : v - size)
                    for u in 0..<size {
                        let fx = Double(u < half ? u : u - size)
                        let r = (fx * fx + fy * fy).squareRoot()
                        if abs(r - peakRadius) <= notchHalfWidth {
                            let idx = v * size + u
                            re[idx] = 0
                            im[idx] = 0
                        }
                    }
                }
            }

            FFT.transform2D(&re, &im, width: size, height: size, inverse: true)

            for y in 0..<height {
                for x in 0..<width {
                    out[(y * width + x) * 4 + channel] = clampToByte(re[y * size + x])
                }
            }
        }
        return PixelImage(width: width, height: height, pixels: out)
    }
}

private func strengthFactor(_ s: DescreenStrength) -> Double {
    switch s {
    case .off: return 0
    case .light: return 0.3
    case .medium: return 0.6
    case .strong: return 1.0
    }
}

private func clampToByte(_ v: Double) -> UInt8 {
    UInt8(max(0, min(255, v.rounded())))
}
