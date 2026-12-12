import Foundation

/// A fully specified `scanimage` scan invocation. It is built but not run in M1.
///
/// Binary capture (decision for M1): `scanimage` writes image bytes to stdout, and
/// `CommandResult.stdout` is a `String`, so the scan path must not go through `ProcessRunning.run`.
/// M1 builds the argv and returns it, which keeps the whole command path testable with no hardware.
/// M2 adds a `Data`-returning variant of the seam, for example `runData(_:arguments:timeout:)`, and
/// runs this command through it. Bytes never pass through a `String`.
public struct ScanCommand: Sendable, Equatable {
    public let executable: String
    public let arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }
}

/// The operations the app needs from SANE, independent of how they are executed.
public protocol SaneClient: Sendable {
    /// `scanimage -L`: every device SANE can see right now. Ids change on replug.
    func listDevices() async throws -> [ScannerDevice]

    /// `scanimage --help -d <id>`: what this device actually supports.
    func capabilities(of deviceID: String) async throws -> ScannerCapabilities

    /// Builds, but does not run, the scan command for `settings`.
    ///
    /// Throws `SaneError.invalidRequest` for any value the device did not list, and for an area
    /// that falls outside the bed. Nothing is guessed.
    func scanCommand(
        settings: ScanSettings, format: ScanFormat, capabilities: ScannerCapabilities
    ) throws -> ScanCommand

    /// Runs the scan and returns the image bytes (PNG or TIFF per `format`). Validates `settings`
    /// against `capabilities` first (via `scanCommand`); fails closed on a non-zero exit or empty
    /// output.
    func scan(
        settings: ScanSettings, format: ScanFormat, capabilities: ScannerCapabilities
    ) async throws -> Data
}

/// A `SaneClient` backed by the `scanimage` CLI. The 5470c is claimed by whichever SANE backend
/// the installed version assigns it — `avision` on some, `hp5400` on others — and the client is
/// capability-driven, so it adapts to what each backend actually reports (the hp5400 backend, for
/// one, exposes no `--mode` option).
public struct ScanimageClient: SaneClient {
    /// Where Homebrew installs `scanimage`, in lookup order. A macOS GUI app does not inherit the
    /// shell's PATH, so the bare name is only a last resort.
    public static let knownLocations = ["/opt/homebrew/bin/scanimage", "/usr/local/bin/scanimage"]

    private static let discoveryTimeout: Duration = .seconds(15)
    /// Scanning a full bed at high dpi is slow — give it room before the timeout trips.
    private static let scanTimeout: Duration = .seconds(300)

    /// The executable every command runs.
    public let scanimagePath: String
    private let runner: any ProcessRunning

    /// - Parameters:
    ///   - runner: The only thing that touches the OS. Tests inject a fake.
    ///   - scanimagePath: An explicit override. If `nil`, the first existing `knownLocations`
    ///     entry is used, else the bare name `scanimage`, which usually fails with
    ///     `binaryNotFound`.
    ///   - fileExists: Checks for an executable. Injected so path resolution is testable.
    public init(
        runner: any ProcessRunning,
        scanimagePath: String? = nil,
        fileExists: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) {
        self.runner = runner
        self.scanimagePath =
            scanimagePath ?? Self.knownLocations.first(where: fileExists) ?? "scanimage"
    }

    public func listDevices() async throws -> [ScannerDevice] {
        let result = try await execute(["-L"], timeout: Self.discoveryTimeout)
        return ScanimageParser.devices(fromList: result.stdout)
    }

    public func capabilities(of deviceID: String) async throws -> ScannerCapabilities {
        try Self.validateDeviceID(deviceID)
        let result = try await execute(["--help", "-d", deviceID], timeout: Self.discoveryTimeout)
        return ScanimageParser.capabilities(fromHelp: result.stdout, deviceID: deviceID)
    }

    public func scanCommand(
        settings: ScanSettings, format: ScanFormat, capabilities: ScannerCapabilities
    ) throws -> ScanCommand {
        let deviceID = capabilities.device.deviceID
        try Self.validateDeviceID(deviceID)

        // Some backends expose no `--mode` option at all (e.g. the hp5400 backend the 5470c uses
        // on current SANE: it scans in its native colour mode). When the device lists no modes we
        // neither validate nor send `--mode` — sending one the device never offered is refused.
        // When it does list modes, the chosen one must be among them.
        let deviceOffersModes = !capabilities.modes.isEmpty
        if deviceOffersModes {
            guard capabilities.modes.contains(settings.mode) else {
                throw SaneError.invalidRequest(
                    reason: "\(settings.mode.rawValue) is not offered by \(deviceID)")
            }
        }
        guard capabilities.resolutions.contains(settings.resolution) else {
            throw SaneError.invalidRequest(
                reason: "\(settings.resolution) dpi is not offered by \(deviceID)")
        }

        var arguments = ["-d", deviceID, "--format=\(format.rawValue)"]
        if deviceOffersModes {
            arguments += ["--mode", settings.mode.rawValue]
        }
        arguments += ["--resolution", String(settings.resolution)]
        // `--source` is not sent. The 5470c offers only `Flatbed`, which is the driver default.
        if let area = settings.area {
            try Self.validate(area, against: capabilities)
            arguments += [
                "-l", Self.millimetres(area.left),
                "-t", Self.millimetres(area.top),
                "-x", Self.millimetres(area.width),
                "-y", Self.millimetres(area.height),
            ]
        }
        return ScanCommand(executable: scanimagePath, arguments: arguments)
    }

    public func scan(
        settings: ScanSettings, format: ScanFormat, capabilities: ScannerCapabilities
    ) async throws -> Data {
        let command = try scanCommand(
            settings: settings, format: format, capabilities: capabilities)
        let result = try await runner.runData(
            command.executable, arguments: command.arguments, timeout: Self.scanTimeout)
        guard result.succeeded else {
            throw SaneError.nonZeroExit(
                command: ([command.executable] + command.arguments).joined(separator: " "),
                code: result.exitCode,
                stderr: result.stderr
            )
        }
        guard !result.stdout.isEmpty else {
            throw SaneError.invalidRequest(reason: "the scanner returned no image data")
        }
        return result.stdout
    }

    // MARK: - Internals

    /// Runs `scanimage` and turns a non-zero exit into a thrown `SaneError`.
    private func execute(_ arguments: [String], timeout: Duration) async throws -> CommandResult {
        let result = try await runner.run(scanimagePath, arguments: arguments, timeout: timeout)
        guard result.succeeded else {
            throw SaneError.nonZeroExit(
                command: ([scanimagePath] + arguments).joined(separator: " "),
                code: result.exitCode,
                stderr: result.stderr
            )
        }
        return result
    }

    /// Rejects ids that would be read as an option, or that are empty.
    private static func validateDeviceID(_ deviceID: String) throws {
        guard !deviceID.isEmpty, !deviceID.hasPrefix("-"),
            !deviceID.contains(where: { $0.isNewline })
        else {
            throw SaneError.invalidRequest(reason: "device id is not a valid SANE id")
        }
    }

    /// A zero-bed device reports no size, so every area fails here (fail closed).
    private static func validate(_ area: ScanArea, against caps: ScannerCapabilities) throws {
        let values = [area.left, area.top, area.width, area.height]
        guard values.allSatisfy(\.isFinite), area.width > 0, area.height > 0,
            area.left >= 0, area.top >= 0
        else {
            throw SaneError.invalidRequest(
                reason: "scan area must be finite, positive and on the bed")
        }
        guard area.left + area.width <= caps.bedWidthMM,
            area.top + area.height <= caps.bedHeightMM
        else {
            throw SaneError.invalidRequest(
                reason: "scan area is outside the \(caps.bedWidthMM) x \(caps.bedHeightMM) mm bed")
        }
    }

    /// A geometry value for `scanimage`'s `-l -t -x -y`, in millimetres. `scanimage` wants a bare
    /// number in the option's own unit (mm here) — a "mm" suffix is rejected as a bad value, which
    /// silently broke every region scan. The device steps in whole millimetres, so round to an
    /// integer; `%.0f` keeps it locale-independent and stable for tests.
    private static func millimetres(_ value: Double) -> String {
        String(format: "%.0f", value)
    }
}
