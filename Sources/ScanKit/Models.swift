import Foundation

/// A scanner that `scanimage -L` reported, e.g. the 5470c on `avision:libusb:001:005`.
public struct ScannerDevice: Sendable, Equatable, Hashable, Identifiable {
    /// The full SANE device string, passed verbatim to `scanimage -d`. It changes on replug.
    public let deviceID: String
    /// The SANE backend: the part of `deviceID` before the first `:` (for example `avision`).
    public let backend: String
    public let vendor: String
    public let model: String
    /// The kind of scanner from the SANE line, for example `flatbed scanner`.
    public let type: String

    public var id: String { deviceID }

    public init(deviceID: String, backend: String, vendor: String, model: String, type: String) {
        self.deviceID = deviceID
        self.backend = backend
        self.vendor = vendor
        self.model = model
        self.type = type
    }
}

/// Scan modes. The raw values are the exact tokens `scanimage --mode` accepts.
public enum ScanMode: String, Sendable, Equatable, CaseIterable {
    case lineart = "Lineart"
    case gray = "Gray"
    case color = "Color"
}

/// Output formats for `scanimage --format=`.
public enum ScanFormat: String, Sendable, Equatable, CaseIterable {
    case png
    case tiff
}

/// A rectangle on the bed, in millimetres, measured from the top-left corner (`-l -t -x -y`).
public struct ScanArea: Sendable, Equatable {
    public let left: Double
    public let top: Double
    public let width: Double
    public let height: Double

    public init(left: Double, top: Double, width: Double, height: Double) {
        self.left = left
        self.top = top
        self.width = width
        self.height = height
    }
}

/// What the user asked for. Every value must be one the device reported
/// (see `ScannerCapabilities`).
public struct ScanSettings: Sendable, Equatable {
    /// Dots per inch, for example `300`.
    public let resolution: Int
    public let mode: ScanMode
    /// `nil` scans the whole bed, which is the driver default.
    public let area: ScanArea?

    public init(resolution: Int, mode: ScanMode, area: ScanArea? = nil) {
        self.resolution = resolution
        self.mode = mode
        self.area = area
    }
}

/// What one device supports, parsed from `scanimage --help -d <id>`.
public struct ScannerCapabilities: Sendable, Equatable {
    /// The device. Vendor and model are blank when built from help output alone.
    public let device: ScannerDevice
    /// Modes the device lists, in the order it lists them.
    public let modes: [ScanMode]
    public let resolutions: [Int]
    /// Bed size from the maximum of `-x` and `-y`. `0` means the device did not report it.
    public let bedWidthMM: Double
    public let bedHeightMM: Double
    /// Scan sources, for example `["Flatbed"]`. Only listed sources are ever offered.
    public let sources: [String]

    public init(
        device: ScannerDevice,
        modes: [ScanMode],
        resolutions: [Int],
        bedWidthMM: Double,
        bedHeightMM: Double,
        sources: [String]
    ) {
        self.device = device
        self.modes = modes
        self.resolutions = resolutions
        self.bedWidthMM = bedWidthMM
        self.bedHeightMM = bedHeightMM
        self.sources = sources
    }
}
