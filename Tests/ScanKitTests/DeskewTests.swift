import Foundation
import Testing

@testable import ScanKit

@Suite struct DeskewTests {

    /// Horizontal black/white bands — strong, level horizontal structure.
    private func horizontalStripes(_ w: Int, _ h: Int, band: Int) -> PixelImage {
        var p = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            let v: UInt8 = (y / band) % 2 == 0 ? 255 : 0
            for x in 0..<w {
                let i = (y * w + x) * 4
                p[i] = v
                p[i + 1] = v
                p[i + 2] = v
                p[i + 3] = 255
            }
        }
        return PixelImage(width: w, height: h, pixels: p)
    }

    @Test func rotatingByZeroIsIdentity() {
        let img = horizontalStripes(20, 20, band: 4)
        #expect(img.rotated(byDegrees: 0).pixels == img.pixels)
    }

    @Test func rotationPreservesDimensions() {
        let img = horizontalStripes(30, 24, band: 4)
        let out = img.rotated(byDegrees: 6)
        #expect(out.width == 30 && out.height == 24)
    }

    @Test func straightContentEstimatesNearZeroSkew() {
        let img = horizontalStripes(80, 80, band: 8)
        #expect(abs(img.estimateSkewAngle(maxAngle: 8, step: 0.5)) < 0.5)
    }

    @Test func aPositiveTiltEstimatesPositive() {
        let tilted = horizontalStripes(80, 80, band: 8).rotated(byDegrees: 5)
        #expect(tilted.estimateSkewAngle(maxAngle: 8, step: 1) > 0.5)
    }

    @Test func aNegativeTiltEstimatesNegative() {
        let tilted = horizontalStripes(80, 80, band: 8).rotated(byDegrees: -5)
        #expect(tilted.estimateSkewAngle(maxAngle: 8, step: 1) < -0.5)
    }

    @Test func deskewLeavesStraightContentAlone() {
        let img = horizontalStripes(80, 80, band: 8)
        #expect(img.deskew().pixels == img.pixels)
    }
}
