import Foundation

/// Pure parsers for the two `scanimage` text formats the engine depends on. Both are tolerant:
/// blank and unrecognised lines are skipped, and an option the parser does not know is ignored,
/// never guessed at. Ported from `pi-scan-print/app/scanners/parsers.py`.
public enum ScanimageParser {

    /// Parses `scanimage -L` output. Lines that are not `device ... is a ...` are skipped.
    public static func devices(fromList text: String) -> [ScannerDevice] {
        text.split(whereSeparator: \.isNewline).compactMap { parseDeviceLine(String($0)) }
    }

    /// Parses `scanimage --help -d <id>` output into what the device supports.
    ///
    /// Only options listed after the `Options specific to device` header are read, so generic
    /// options such as `-L` are never mistaken for device options. A bed size the device does not
    /// report stays `0`, which makes any scan area fail validation (fail closed).
    public static func capabilities(
        fromHelp text: String, deviceID: String
    ) -> ScannerCapabilities {
        var modes: [ScanMode] = []
        var resolutions: [Int] = []
        var sources: [String] = []
        var bedWidthMM = 0.0
        var bedHeightMM = 0.0

        for option in deviceOptions(in: text) {
            switch option.name {
            case "mode":
                modes = option.choices.compactMap { ScanMode(rawValue: $0) }
            case "resolution":
                resolutions = option.choices.compactMap {
                    Int($0.replacingOccurrences(of: "dpi", with: ""))
                }
            case "source":
                sources = option.choices
            case "x":
                bedWidthMM = option.rangeUpperBound ?? bedWidthMM
            case "y":
                bedHeightMM = option.rangeUpperBound ?? bedHeightMM
            default:
                continue
            }
        }

        let device = ScannerDevice(
            deviceID: deviceID,
            backend: backend(of: deviceID),
            vendor: "",
            model: "",
            type: ""
        )
        return ScannerCapabilities(
            device: device,
            modes: modes,
            resolutions: resolutions,
            bedWidthMM: bedWidthMM,
            bedHeightMM: bedHeightMM,
            sources: sources
        )
    }

    /// The SANE backend of a device id: everything before the first `:`.
    static func backend(of deviceID: String) -> String {
        String(deviceID.prefix { $0 != ":" })
    }

    // MARK: - `-L`

    private static func parseDeviceLine(_ raw: String) -> ScannerDevice? {
        let line = raw.trimmingCharacters(in: .whitespaces)
        let prefix = "device `"
        guard line.hasPrefix(prefix) else { return nil }
        let body = line.dropFirst(prefix.count)
        guard let separator = body.range(of: "' is a ") else { return nil }

        let deviceID = body[..<separator.lowerBound].trimmingCharacters(in: .whitespaces)
        guard !deviceID.isEmpty else { return nil }

        let (type, product) = splitTypeAndProduct(body[separator.upperBound...])
        let words = product.split(separator: " ")
        let vendor = words.first.map(String.init) ?? ""
        let model = words.dropFirst().joined(separator: " ")

        return ScannerDevice(
            deviceID: deviceID,
            backend: backend(of: deviceID),
            vendor: vendor,
            model: model,
            type: type
        )
    }

    /// Splits `Hewlett-Packard ScanJet 5470c flatbed scanner` into its type and the product name.
    private static func splitTypeAndProduct(
        _ description: Substring
    ) -> (type: String, product: String) {
        var words = description.split(separator: " ").map(String.init)
        guard words.last?.lowercased() == "scanner" else {
            return ("scanner", words.joined(separator: " "))
        }
        words.removeLast()

        var type = "scanner"
        if let kind = words.last?.lowercased(), kind == "flatbed" || kind == "sheetfed" {
            words.removeLast()
            type = "\(kind) scanner"
        }
        return (type, words.joined(separator: " "))
    }

    // MARK: - `--help -d`

    /// One `--name spec [default]` entry from the device section of the help text.
    private struct HelpOption {
        let name: String
        /// The value spec with the trailing `[default]` removed, e.g. `Lineart|Gray|Color` or
        /// `0..215mm`.
        let spec: String

        /// The `|`-separated choices, e.g. `["Lineart", "Gray", "Color"]`.
        var choices: [String] {
            spec.split(separator: "|")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        }

        /// The upper bound of a `lo..hi[unit]` range, e.g. `215` for `0..215mm`.
        var rangeUpperBound: Double? {
            guard let dots = spec.range(of: "..") else { return nil }
            let upper = spec[dots.upperBound...].prefix { $0.isNumber || $0 == "." }
            return Double(upper)
        }
    }

    private static func deviceOptions(in text: String) -> [HelpOption] {
        let lines = text.split(whereSeparator: \.isNewline)
        var body = lines[...]
        if let header = lines.firstIndex(where: { $0.contains("Options specific to device") }) {
            body = lines[(header + 1)...]
        }

        var options: [HelpOption] = []
        for line in body {
            let content = line.drop(while: { $0 == " " })
            let indent = line.count - content.count
            // Option lines are indented about four spaces. Their descriptions are indented deeper
            // and begin with prose, so they never reach the flag split below.
            guard indent >= 2, content.hasPrefix("-") else { continue }

            let parts = content.split(separator: " ", maxSplits: 1)
            let name = parts[0].drop(while: { $0 == "-" })
            let rest = parts.count > 1 ? String(parts[1]) : ""
            options.append(HelpOption(name: String(name), spec: stripDefault(rest)))
        }
        return options
    }

    private static func stripDefault(_ spec: String) -> String {
        let trimmed = spec.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasSuffix("]"), let open = trimmed.lastIndex(of: "[") else {
            return trimmed
        }
        return String(trimmed[..<open]).trimmingCharacters(in: .whitespaces)
    }
}
