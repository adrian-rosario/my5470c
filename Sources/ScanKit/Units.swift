import Foundation

/// The unit the UI displays lengths in. The scanner and every scan command work in millimetres (the
/// backend's own unit); this only changes how dimensions are shown, never what is sent.
public enum LengthUnit: String, Sendable, CaseIterable {
    case millimeters
    case inches

    public var abbreviation: String { self == .millimeters ? "mm" : "in" }

    private static let mmPerInch = 25.4

    /// Format a millimetre value for display in this unit (no unit suffix).
    public func format(_ millimeters: Double) -> String {
        switch self {
        case .millimeters: return String(format: "%.0f", millimeters)
        case .inches: return String(format: "%.2f", millimeters / Self.mmPerInch)
        }
    }

    /// `"W × H mm"` / `"W × H in"` for a width and height given in millimetres.
    public func formatSize(width: Double, height: Double) -> String {
        "\(format(width)) × \(format(height)) \(abbreviation)"
    }
}
