import Foundation

/// The result of running a command-line tool: its captured output and exit status.
public struct CommandResult: Sendable, Equatable {
    public let stdout: String
    public let stderr: String
    public let exitCode: Int32

    public init(stdout: String, stderr: String, exitCode: Int32) {
        self.stdout = stdout
        self.stderr = stderr
        self.exitCode = exitCode
    }

    public var succeeded: Bool { exitCode == 0 }
}

/// The single seam where ScanKit touches the operating system. Everything else in the engine builds
/// arguments and parses output, so swapping in a fake runner makes the whole engine testable offline.
/// The real implementation (`SubprocessRunner`, M1) wraps `Foundation.Process`; a fake feeds fixtures.
public protocol ProcessRunning: Sendable {
    /// Run `executable` with `arguments`, failing if it does not finish within `timeout`.
    func run(
        _ executable: String, arguments: [String], timeout: Duration
    ) async throws -> CommandResult
}

extension ProcessRunning {
    /// Convenience: run with a default 60s timeout.
    public func run(_ executable: String, arguments: [String]) async throws -> CommandResult {
        try await run(executable, arguments: arguments, timeout: .seconds(60))
    }
}
