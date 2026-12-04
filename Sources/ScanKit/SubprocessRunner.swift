import Foundation

/// The real `ProcessRunning`: runs a child with `Foundation.Process`, with a hard timeout.
///
/// Arguments are passed as an argv array, never through a shell. Output is captured in full and
/// decoded as UTF-8, which is correct only for text commands (`-L`, `--help`). Scan image bytes
/// must not come through here; see `ScanCommand` in `SaneClient.swift`.
public struct SubprocessRunner: ProcessRunning {
    public init() {}

    public func run(
        _ executable: String, arguments: [String], timeout: Duration
    ) async throws -> CommandResult {
        let (out, err, code) = try await capture(executable, arguments: arguments, timeout: timeout)
        return CommandResult(
            stdout: String(decoding: out, as: UTF8.self),
            stderr: String(decoding: err, as: UTF8.self),
            exitCode: code
        )
    }

    /// Real binary capture: stdout bytes are kept as `Data` (a scan image), never decoded.
    public func runData(
        _ executable: String, arguments: [String], timeout: Duration
    ) async throws -> CommandData {
        let (out, err, code) = try await capture(executable, arguments: arguments, timeout: timeout)
        return CommandData(
            stdout: out, stderr: String(decoding: err, as: UTF8.self), exitCode: code)
    }

    /// Launch the child, drain both pipes, enforce the timeout; return raw stdout/stderr bytes +
    /// exit.
    private func capture(
        _ executable: String, arguments: [String], timeout: Duration
    ) async throws -> (stdout: Data, stderr: Data, exitCode: Int32) {
        let child = try Child(executable: executable, arguments: arguments)
        let command = ([executable] + arguments).joined(separator: " ")

        // Drain both pipes while the child runs, so a chatty child cannot block on a full pipe.
        async let stdoutData = child.readAll(child.stdoutPipe)
        async let stderrData = child.readAll(child.stderrPipe)

        let finish = await withTaskGroup(of: Finish.self) { group -> Finish in
            group.addTask { Finish.exited(await child.waitForExit()) }
            group.addTask {
                // Cancelled (and ignored) when the child exits first.
                try? await Task.sleep(for: timeout)
                return Finish.timedOut
            }
            let first = await group.next() ?? Finish.timedOut
            if case .timedOut = first {
                // Kill before leaving the group: the group waits for the exit waiter on return.
                child.forceKill()
            }
            group.cancelAll()
            return first
        }

        switch finish {
        case .exited(let code):
            return (await stdoutData, await stderrData, code)
        case .timedOut:
            throw SaneError.timedOut(command: command, after: timeout)
        }
    }
}

private enum Finish: Sendable {
    case exited(Int32)
    case timedOut
}

/// One launched child and its pipes. `@unchecked Sendable` because `Process` is not `Sendable`.
/// Cross-task use is limited to `waitForExit` and `forceKill`, which are safe after launch.
private final class Child: @unchecked Sendable {
    private let process = Process()
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()

    init(executable: String, arguments: [String]) throws {
        guard FileManager.default.isExecutableFile(atPath: executable) else {
            throw SaneError.binaryNotFound(path: executable)
        }
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        do {
            try process.run()
        } catch {
            throw SaneError.launchFailed(path: executable, reason: error.localizedDescription)
        }
    }

    /// Reads a pipe to end of file. Returns empty data if the read fails.
    func readAll(_ pipe: Pipe) -> Data {
        (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
    }

    /// Suspends until the child exits and returns its status. Blocks a GCD thread, not a Swift
    /// concurrency thread.
    func waitForExit() async -> Int32 {
        await withCheckedContinuation { (continuation: CheckedContinuation<Int32, Never>) in
            DispatchQueue.global().async {
                self.process.waitUntilExit()
                continuation.resume(returning: self.process.terminationStatus)
            }
        }
    }

    /// Sends SIGKILL if the child is still running. A timed-out scanner is not expected to trap it.
    func forceKill() {
        let pid = process.processIdentifier
        guard pid > 0, process.isRunning else { return }
        kill(pid, SIGKILL)
    }
}
