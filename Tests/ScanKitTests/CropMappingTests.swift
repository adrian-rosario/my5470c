import Testing

@testable import ScanKit

@Suite struct CropMappingTests {

    // The 5470c bed, per the captured help fixture.
    private static let bedWidth = 215.0
    private static let bedHeight = 297.0

    private func area(_ rect: NormalizedRect) -> ScanArea? {
        CropMapping.scanArea(for: rect, bedWidthMM: Self.bedWidth, bedHeightMM: Self.bedHeight)
    }

    @Test func topLeftQuarterMapsToAQuarterOfTheBed() throws {
        let result = try #require(
            area(NormalizedRect(x: 0, y: 0, width: 0.5, height: 0.5)))
        #expect(result.left == 0)
        #expect(result.top == 0)
        #expect(result.width == 107.5)
        #expect(result.height == 148.5)
    }

    @Test func fullCanvasMapsToTheFullBed() throws {
        let result = try #require(
            area(NormalizedRect(x: 0, y: 0, width: 1, height: 1)))
        #expect(result.left == 0)
        #expect(result.top == 0)
        #expect(abs(result.width - Self.bedWidth) < 1e-9)
        #expect(abs(result.height - Self.bedHeight) < 1e-9)
    }

    @Test func aBottomRightQuarterOffsetsCorrectly() throws {
        let result = try #require(
            area(NormalizedRect(x: 0.5, y: 0.5, width: 0.5, height: 0.5)))
        #expect(result.left == 107.5)
        #expect(result.top == 148.5)
        #expect(result.width == 107.5)
        #expect(result.height == 148.5)
    }

    @Test func aSelectionPastTheEdgeClampsOntoTheBed() throws {
        // Starts mid-bed and runs well past the right/bottom edges.
        let result = try #require(
            area(NormalizedRect(x: 0.75, y: 0.75, width: 0.75, height: 0.75)))
        #expect(result.left == 0.75 * Self.bedWidth)
        #expect(result.top == 0.75 * Self.bedHeight)
        // Clamped to the remaining quarter of the bed, never beyond it.
        #expect(abs(result.width - 0.25 * Self.bedWidth) < 1e-9)
        #expect(abs(result.height - 0.25 * Self.bedHeight) < 1e-9)
        #expect(result.left + result.width <= Self.bedWidth + 1e-9)
        #expect(result.top + result.height <= Self.bedHeight + 1e-9)
    }

    @Test func aDragInAnyDirectionNormalizes() throws {
        // Dragged up-left (negative width/height) must equal the equivalent positive rect.
        let dragged = try #require(
            area(NormalizedRect(x: 0.5, y: 0.5, width: -0.5, height: -0.5)))
        let positive = try #require(
            area(NormalizedRect(x: 0, y: 0, width: 0.5, height: 0.5)))
        #expect(dragged == positive)
    }

    @Test func aZeroSizeSelectionIsRejected() {
        #expect(area(NormalizedRect(x: 0.2, y: 0.2, width: 0, height: 0)) == nil)
    }

    @Test func aSelectionFullyOffTheBedIsRejected() {
        // Entirely to the right of the preview: clamps to zero width.
        #expect(area(NormalizedRect(x: 1.2, y: 0, width: 0.3, height: 0.5)) == nil)
    }

    @Test func anUnknownBedSizeIsRejected() {
        let result = CropMapping.scanArea(
            for: NormalizedRect(x: 0, y: 0, width: 1, height: 1),
            bedWidthMM: 0, bedHeightMM: 0)
        #expect(result == nil)
    }
}
