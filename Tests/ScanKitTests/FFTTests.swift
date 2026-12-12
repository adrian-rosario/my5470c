import Foundation
import Testing

@testable import ScanKit

@Suite struct FFTTests {

    @Test func powerOfTwoHelpers() {
        #expect(FFT.isPowerOfTwo(8))
        #expect(!FFT.isPowerOfTwo(6))
        #expect(FFT.nextPowerOfTwo(5) == 8)
        #expect(FFT.nextPowerOfTwo(16) == 16)
    }

    @Test func transformOfADeltaIsFlat() {
        var re = [1.0, 0, 0, 0, 0, 0, 0, 0]
        var im = [Double](repeating: 0, count: 8)
        FFT.transform(&re, &im, inverse: false)
        for i in 0..<8 {
            #expect(abs(re[i] - 1) < 1e-9)
            #expect(abs(im[i]) < 1e-9)
        }
    }

    @Test func forwardThenInverseRoundTrips() {
        let original = [1.0, 2, 3, 4, 5, 6, 7, 8]
        var re = original
        var im = [Double](repeating: 0, count: 8)
        FFT.transform(&re, &im, inverse: false)
        FFT.transform(&re, &im, inverse: true)
        for i in 0..<8 {
            #expect(abs(re[i] - original[i]) < 1e-9)
            #expect(abs(im[i]) < 1e-9)
        }
    }

    @Test func twoDRoundTrips() {
        let w = 4
        let h = 4
        var re = (0..<(w * h)).map { Double(($0 * 7) % 11) }
        let original = re
        var im = [Double](repeating: 0, count: w * h)
        FFT.transform2D(&re, &im, width: w, height: h, inverse: false)
        FFT.transform2D(&re, &im, width: w, height: h, inverse: true)
        for i in 0..<(w * h) { #expect(abs(re[i] - original[i]) < 1e-9) }
    }

    /// A pure high-frequency "screen" over a flat field — FFT descreen should flatten it.
    @Test func descreenFFTRemovesAPeriodicScreen() {
        let n = 64
        var px = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                let v = 128.0 + 90.0 * cos(2 * .pi * Double(x) / 4.0)  // period-4 vertical bars
                let b = UInt8(max(0, min(255, v.rounded())))
                let i = (y * n + x) * 4
                px[i] = b
                px[i + 1] = b
                px[i + 2] = b
                px[i + 3] = 255
            }
        }
        let img = PixelImage(width: n, height: n, pixels: px)

        func variance(_ im: PixelImage) -> Double {
            var vals: [Double] = []
            var i = 0
            while i < im.pixels.count {
                vals.append(Double(im.pixels[i]))
                i += 4
            }
            let mean = vals.reduce(0, +) / Double(vals.count)
            return vals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(vals.count)
        }

        let before = variance(img)
        let after = variance(img.descreenFFT(.strong))
        #expect(after < before * 0.3)  // the screen is largely gone
    }
}
