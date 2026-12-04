import Foundation

/// A selection rectangle in normalized preview coordinates: `0...1` on both axes, with the
/// origin at the top-left corner of the preview — the same orientation as the bed (`-l -t`).
///
/// It is deliberately UI-free (plain `Double`s, no `CGRect`), so `ScanKit` stays platform-light
/// and the mapping is testable with no SwiftUI/CoreGraphics. The app converts its `CGRect` to and
/// from this type at the boundary.
public struct NormalizedRect: Sendable, Equatable {
    public let x: Double
    public let y: Double
    public let width: Double
    public let height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// Converts a normalized preview selection into a bed `ScanArea` in millimetres.
///
/// The mapping is pure and deterministic. It normalizes the rectangle (so a marquee dragged in any
/// direction, i.e. with a negative width or height, is handled), clamps it to the `0...1` preview
/// box so a selection pulled past an edge can never produce an area off the bed, and scales by the
/// bed size.
///
/// Fail-closed: a zero- or negative-size selection — or one that clamps down to nothing, or a bed
/// with no reported size — yields `nil` rather than an empty or invalid area. Callers treat `nil`
/// as "no region", which is consistent with `SaneClient.scan` refusing a non-positive area.
public enum CropMapping {

    /// Map `selection` onto a `bedWidthMM` x `bedHeightMM` bed.
    ///
    /// - Returns: a clamped `ScanArea` in mm, or `nil` when the selection (after normalizing and
    ///   clamping) has no positive area, or the bed size is unknown/non-positive.
    public static func scanArea(
        for selection: NormalizedRect, bedWidthMM: Double, bedHeightMM: Double
    ) -> ScanArea? {
        let values = [
            selection.x, selection.y, selection.width, selection.height, bedWidthMM, bedHeightMM,
        ]
        guard values.allSatisfy(\.isFinite), bedWidthMM > 0, bedHeightMM > 0 else { return nil }

        // Normalize so the drag direction doesn't matter, then clamp to the preview box.
        let minX = clamp01(min(selection.x, selection.x + selection.width))
        let maxX = clamp01(max(selection.x, selection.x + selection.width))
        let minY = clamp01(min(selection.y, selection.y + selection.height))
        let maxY = clamp01(max(selection.y, selection.y + selection.height))

        let normWidth = maxX - minX
        let normHeight = maxY - minY
        guard normWidth > 0, normHeight > 0 else { return nil }

        return ScanArea(
            left: minX * bedWidthMM,
            top: minY * bedHeightMM,
            width: normWidth * bedWidthMM,
            height: normHeight * bedHeightMM)
    }

    private static func clamp01(_ value: Double) -> Double { min(max(value, 0), 1) }
}
