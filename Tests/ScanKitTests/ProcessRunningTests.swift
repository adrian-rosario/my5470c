import Foundation
import Testing

@testable import ScanKit

/// A `ProcessRunning` that replays a programmed result — the engine's test seam. M1's parser and
/// command tests feed it the captured fixtures; here we just prove the seam itself behaves.
struct FakeProcessRunner: ProcessRunning {
    let result: CommandResult
    func run(
        _ executable: String, arguments: [String], timeout: Duration
    ) async throws -> CommandResult {
        result
    }
}

@Suite struct ProcessRunningTests {

    @Test func fakeRunnerReplaysItsResult() async throws {
        let runner = FakeProcessRunner(
            result: CommandResult(stdout: "hello", stderr: "", exitCode: 0))
        let out = try await runner.run("/usr/bin/true", arguments: ["-x"])
        #expect(out.stdout == "hello")
        #expect(out.succeeded)
    }

    @Test func nonZeroExitIsNotSucceeded() {
        let r = CommandResult(stdout: "", stderr: "boom", exitCode: 7)
        #expect(!r.succeeded)
        #expect(r.stderr == "boom")
    }

    @Test func versionIsSet() {
        #expect(!ScanKit.version.isEmpty)
    }
}
