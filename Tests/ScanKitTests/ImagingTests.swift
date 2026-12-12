import Foundation
import Testing

@testable import ScanKit

@Suite struct ImagingTests {

    // MARK: helpers

    /// A solid-colour image.
    private func solid(_ w: Int, _ h: Int, _ r: UInt8, _ g: UInt8, _ b: UInt8) -> PixelImage {
        PixelImage(width: w, height: h, rgba: (r, g, b, 255))
    }

    /// Mean and variance of per-pixel luminance.
    private func lumaVariance(_ img: PixelImage) -> Double {
        var vals: [Double] = []
        var i = 0
        while i < img.pixels.count {
            vals.append(
                0.2126 * Double(img.pixels[i]) + 0.7152 * Double(img.pixels[i + 1])
                    + 0.0722 * Double(img.pixels[i + 2]))
            i += 4
        }
        let mean = vals.reduce(0, +) / Double(vals.count)
        return vals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(vals.count)
    }

    // MARK: tone

    @Test func grayscaleUsesRec709Luma() {
        let out = solid(2, 2, 255, 0, 0).grayscale()  // pure red → 0.2126*255 ≈ 54
        #expect(out.pixels[0] == 54)
        #expect(out.pixels[0] == out.pixels[1] && out.pixels[1] == out.pixels[2])
        #expect(out.pixels[3] == 255)  // alpha preserved
    }

    @Test func blackAndWhiteThresholds() {
        #expect(solid(1, 1, 200, 200, 200).blackAndWhite().pixels[0] == 255)
        #expect(solid(1, 1, 50, 50, 50).blackAndWhite().pixels[0] == 0)
    }

    // MARK: blur / sharpen

    @Test func blurLeavesAUniformImageUnchanged() {
        let img = solid(5, 5, 100, 120, 140)
        #expect(img.gaussianBlur(radius: 1.5).pixels == img.pixels)
    }

    @Test func blurSpreadsABrightPixel() {
        var px = [UInt8](repeating: 0, count: 5 * 5 * 4)
        for i in stride(from: 3, to: px.count, by: 4) { px[i] = 255 }  // opaque
        let center = (2 * 5 + 2) * 4
        px[center] = 255
        px[center + 1] = 255
        px[center + 2] = 255
        let img = PixelImage(width: 5, height: 5, pixels: px)
        let out = img.gaussianBlur(radius: 1.0)
        #expect(out.pixels[center] < 255)  // center dimmed
        let neighbor = (1 * 5 + 2) * 4
        #expect(out.pixels[neighbor] > 0)  // light spread to a neighbor
    }

    @Test func unsharpIncreasesEdgeContrast() {
        // a horizontal step: left half 100, right half 160
        var px = [UInt8](repeating: 0, count: 6 * 1 * 4)
        for x in 0..<6 {
            let v: UInt8 = x < 3 ? 100 : 160
            let i = x * 4
            px[i] = v
            px[i + 1] = v
            px[i + 2] = v
            px[i + 3] = 255
        }
        let img = PixelImage(width: 6, height: 1, pixels: px)
        let out = img.unsharpMask(amount: 1.0, radius: 1.5, threshold: 0)
        let channel = stride(from: 0, to: out.pixels.count, by: 4).map { Int(out.pixels[$0]) }
        #expect((channel.max()! - channel.min()!) >= 60)  // contrast not reduced
        #expect(out.pixels != img.pixels)  // something changed
    }

    @Test func unsharpWithZeroAmountIsANoOp() {
        let img = solid(3, 3, 120, 90, 60)
        #expect(img.unsharpMask(amount: 0).pixels == img.pixels)
    }

    // MARK: descreen

    @Test func descreenOffIsUnchanged() {
        let img = solid(4, 4, 200, 100, 50)
        #expect(img.descreen(.off).pixels == img.pixels)
    }

    @Test func descreenReducesHighFrequencyEnergy() {
        // 8×8 one-pixel checkerboard — maximal high-frequency content
        var px = [UInt8](repeating: 0, count: 8 * 8 * 4)
        for y in 0..<8 {
            for x in 0..<8 {
                let v: UInt8 = (x + y) % 2 == 0 ? 255 : 0
                let i = (y * 8 + x) * 4
                px[i] = v
                px[i + 1] = v
                px[i + 2] = v
                px[i + 3] = 255
            }
        }
        let img = PixelImage(width: 8, height: 8, pixels: px)
        #expect(lumaVariance(img.descreen(.strong)) < lumaVariance(img))
    }

    // MARK: crop

    @Test func contentRectFindsTheInnerBlock() {
        var img = solid(10, 10, 255, 255, 255)  // white background
        for y in 3...6 {
            for x in 3...6 {
                let i = img.index(x, y)
                img.pixels[i] = 0
                img.pixels[i + 1] = 0
                img.pixels[i + 2] = 0
            }
        }
        let rect = img.contentRect()
        #expect(rect == PixelRect(x: 3, y: 3, width: 4, height: 4))
    }

    @Test func contentRectIsNilOnABlankPage() {
        #expect(solid(6, 6, 240, 240, 240).contentRect() == nil)
    }

    @Test func croppedReturnsTheRequestedRegion() {
        let img = solid(10, 8, 10, 20, 30)
        let out = img.cropped(to: PixelRect(x: 2, y: 1, width: 4, height: 3))
        #expect(out.width == 4 && out.height == 3)
        #expect(out.pixels[0] == 10 && out.pixels[1] == 20 && out.pixels[2] == 30)
    }

    // MARK: pipeline

    @Test func identityOptionsLeaveTheImageAlone() {
        let img = solid(4, 4, 30, 60, 90)
        #expect(ProcessingOptions().isIdentity)
        #expect(ProcessingOptions().apply(to: img).pixels == img.pixels)
    }

    @Test func pipelineAppliesTone() {
        var opts = ProcessingOptions()
        opts.output = .grayscale
        let out = opts.apply(to: solid(2, 2, 255, 0, 0))
        #expect(out.pixels[0] == out.pixels[1] && out.pixels[1] == out.pixels[2])
    }

    // MARK: codec round-trip (ImageIO)

    @Test func pngRoundTripPreservesPixels() throws {
        var px = [UInt8](repeating: 0, count: 3 * 2 * 4)
        for i in 0..<(3 * 2) {
            px[i * 4] = UInt8(i * 40)
            px[i * 4 + 1] = UInt8(255 - i * 30)
            px[i * 4 + 2] = UInt8(i * 20)
            px[i * 4 + 3] = 255
        }
        let img = PixelImage(width: 3, height: 2, pixels: px)
        let data = try #require(PixelImageCodec.encode(img, as: .png))
        let back = try #require(PixelImageCodec.decode(data))
        #expect(back.width == 3 && back.height == 2)
        #expect(back.pixels == img.pixels)
    }

    @Test func bwThresholdControlsTheCutoff() {
        let gray = solid(1, 1, 100, 100, 100)  // luma 100
        #expect(gray.blackAndWhite(threshold: 90).pixels[0] == 255)  // 100 >= 90 → white
        #expect(gray.blackAndWhite(threshold: 150).pixels[0] == 0)  // 100 < 150 → black
    }

    @Test func pipelineUsesTheBWThreshold() {
        var low = ProcessingOptions()
        low.output = .blackAndWhite
        low.bwThreshold = 90
        var high = low
        high.bwThreshold = 150
        let gray = solid(1, 1, 100, 100, 100)
        #expect(low.apply(to: gray).pixels[0] == 255)
        #expect(high.apply(to: gray).pixels[0] == 0)
    }

    // MARK: units

    @Test func unitFormatting() {
        #expect(LengthUnit.millimeters.format(216) == "216")
        #expect(LengthUnit.inches.format(25.4) == "1.00")
        #expect(LengthUnit.inches.formatSize(width: 25.4, height: 50.8) == "1.00 × 2.00 in")
    }
}
