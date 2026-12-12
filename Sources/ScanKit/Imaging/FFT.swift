import Foundation

/// A small, pure radix-2 Cooley–Tukey FFT — just enough for frequency-domain descreening. Lengths
/// must be powers of two. Kept dependency-free (no Accelerate) so it stays portable and testable.
enum FFT {

    static func isPowerOfTwo(_ n: Int) -> Bool { n > 0 && (n & (n - 1)) == 0 }

    /// Next power of two ≥ n.
    static func nextPowerOfTwo(_ n: Int) -> Int {
        var p = 1
        while p < n { p <<= 1 }
        return p
    }

    /// In-place 1D transform. `re`/`im` are same-length power-of-two buffers. The inverse divides by
    /// n, so `transform` then `transform(inverse:)` round-trips to the original.
    static func transform(_ re: inout [Double], _ im: inout [Double], inverse: Bool) {
        let n = re.count
        guard n > 1, isPowerOfTwo(n) else { return }

        // Bit-reversal permutation.
        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 {
                j ^= bit
                bit >>= 1
            }
            j ^= bit
            if i < j {
                re.swapAt(i, j)
                im.swapAt(i, j)
            }
        }

        var len = 2
        while len <= n {
            let ang = (inverse ? 2.0 : -2.0) * Double.pi / Double(len)
            let wLenRe = cos(ang)
            let wLenIm = sin(ang)
            var i = 0
            while i < n {
                var wRe = 1.0
                var wIm = 0.0
                let half = len / 2
                for k in 0..<half {
                    let a = i + k
                    let b = a + half
                    let vRe = re[b] * wRe - im[b] * wIm
                    let vIm = re[b] * wIm + im[b] * wRe
                    re[b] = re[a] - vRe
                    im[b] = im[a] - vIm
                    re[a] += vRe
                    im[a] += vIm
                    let nextWRe = wRe * wLenRe - wIm * wLenIm
                    wIm = wRe * wLenIm + wIm * wLenRe
                    wRe = nextWRe
                }
                i += len
            }
            len <<= 1
        }

        if inverse {
            let scale = 1.0 / Double(n)
            for i in 0..<n {
                re[i] *= scale
                im[i] *= scale
            }
        }
    }

    /// In-place 2D transform over a row-major plane of `width × height` (both powers of two): a 1D
    /// transform of every row, then of every column.
    static func transform2D(
        _ re: inout [Double], _ im: inout [Double], width: Int, height: Int, inverse: Bool
    ) {
        guard isPowerOfTwo(width), isPowerOfTwo(height) else { return }

        var lineRe = [Double](repeating: 0, count: width)
        var lineIm = [Double](repeating: 0, count: width)
        for y in 0..<height {
            let base = y * width
            for x in 0..<width {
                lineRe[x] = re[base + x]
                lineIm[x] = im[base + x]
            }
            transform(&lineRe, &lineIm, inverse: inverse)
            for x in 0..<width {
                re[base + x] = lineRe[x]
                im[base + x] = lineIm[x]
            }
        }

        var colRe = [Double](repeating: 0, count: height)
        var colIm = [Double](repeating: 0, count: height)
        for x in 0..<width {
            for y in 0..<height {
                colRe[y] = re[y * width + x]
                colIm[y] = im[y * width + x]
            }
            transform(&colRe, &colIm, inverse: inverse)
            for y in 0..<height {
                re[y * width + x] = colRe[y]
                im[y * width + x] = colIm[y]
            }
        }
    }
}
