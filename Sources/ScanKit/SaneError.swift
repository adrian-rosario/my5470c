import Foundation

/// Why a `scanimage` call failed. Failures are always thrown, never turned into a partial result,
/// so a broken scanner cannot be mistaken for an empty one (fail closed).
public enum SaneError: Error, LocalizedError, Sendable, Equatable {
    /// No executable at `path`. Usually Homebrew `sane-backends` is not installed.
    case binaryNotFound(path: String)
    /// The process could not be started for another reason, such as permissions.
    case launchFailed(path: String, reason: String)
    /// `scanimage` ran and exited non-zero. `stderr` holds its diagnostics.
    case nonZeroExit(command: String, code: Int32, stderr: String)
    /// The command did not finish within `after`, so it was killed.
    case timedOut(command: String, after: Duration)
    /// The request was refused before anything ran, for example a mode the device does not list.
    case invalidRequest(reason: String)

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound(let path):
            return "scanimage was not found at \(path). "
                + "Install SANE with: brew install sane-backends"
        case .launchFailed(let path, let reason):
            return "scanimage at \(path) could not be started: \(reason)"
        case .nonZeroExit(let command, let code, let stderr):
            let detail = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return "\(command) exited \(code)" + (detail.isEmpty ? "" : ": \(detail)")
        case .timedOut(let command, let after):
            return "\(command) did not finish within \(after) and was stopped."
        case .invalidRequest(let reason):
            return "Scan request refused: \(reason)"
        }
    }
}
