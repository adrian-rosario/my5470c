import Foundation
import Testing

@testable import ScanKit

@Suite struct ScanimageClientTests {

    private static let scanner = "avision:libusb:001:005"
    private static let homebrew = "/opt/homebrew/bin/scanimage"

    /// A client whose runner replies with `stdout` and `exitCode`, and that never touches the OS.
    private func makeClient(stdout: String = "", exitCode: Int32 = 0) -> ScanimageClient {
        let runner = FakeProcessRunner(
            result: CommandResult(stdout: stdout, stderr: "", exitCode: exitCode))
        return ScanimageClient(runner: runner, scanimagePath: Self.homebrew)
    }

    /// Capabilities parsed from the captured 5470c help output.
    private func fiveFourSeventyCapabilities() throws -> ScannerCapabilities {
        ScanimageParser.capabilities(
            fromHelp: try Fixture.text("help-avision-5470c"), deviceID: Self.scanner)
    }

    // MARK: - Discovery through the fake runner

    @Test func listDevicesParsesTheFixture() async throws {
        let client = makeClient(stdout: try Fixture.text("scanimage-L"))
        let devices = try await client.listDevices()
        let scanner = try #require(devices.first { $0.backend == "avision" })
        #expect(scanner.deviceID == Self.scanner)
        #expect(scanner.model.contains("5470c"))
    }

    @Test func capabilitiesParsesTheHelpFixture() async throws {
        let client = makeClient(stdout: try Fixture.text("help-avision-5470c"))
        let caps = try await client.capabilities(of: Self.scanner)
        #expect(caps.modes == [.lineart, .gray, .color])
        #expect(caps.resolutions.contains(75))
        #expect(caps.resolutions.contains(600))
        #expect(caps.bedWidthMM == 215)
        #expect(caps.bedHeightMM == 297)
        #expect(caps.sources == ["Flatbed"])
    }

    @Test func aNonZeroExitFailsClosed() async throws {
        let client = makeClient(stdout: "", exitCode: 7)
        await #expect(throws: SaneError.self) {
            _ = try await client.listDevices()
        }
    }

    @Test func aMalformedDeviceIdIsRefusedBeforeRunning() async throws {
        let client = makeClient(stdout: try Fixture.text("help-avision-5470c"))
        await #expect(throws: SaneError.self) {
            _ = try await client.capabilities(of: "-x")
        }
    }

    // MARK: - Running a scan (bytes, through the fake)

    @Test func scanReturnsTheImageBytes() async throws {
        let client = makeClient(stdout: "PNG-IMAGE-BYTES")
        let caps = try fiveFourSeventyCapabilities()
        let data = try await client.scan(
            settings: ScanSettings(resolution: 300, mode: .gray), format: .png, capabilities: caps)
        #expect(data == Data("PNG-IMAGE-BYTES".utf8))
    }

    @Test func scanWithNoDataFailsClosed() async throws {
        let client = makeClient(stdout: "")
        let caps = try fiveFourSeventyCapabilities()
        await #expect(throws: SaneError.self) {
            _ = try await client.scan(
                settings: ScanSettings(resolution: 300, mode: .gray), format: .png,
                capabilities: caps)
        }
    }

    @Test func scanRefusesAModeTheDeviceDoesNotList() async throws {
        // caps with only Lineart; asking for Color must throw before running.
        let caps = try fiveFourSeventyCapabilities()
        let lineartOnly = ScannerCapabilities(
            device: caps.device, modes: [.lineart], resolutions: caps.resolutions,
            bedWidthMM: caps.bedWidthMM, bedHeightMM: caps.bedHeightMM, sources: caps.sources)
        let client = makeClient(stdout: "ignored")
        await #expect(throws: SaneError.self) {
            _ = try await client.scan(
                settings: ScanSettings(resolution: 300, mode: .color), format: .png,
                capabilities: lineartOnly)
        }
    }

    // MARK: - Path resolution

    @Test func prefersTheAppleSiliconHomebrewPath() {
        let runner = FakeProcessRunner(result: CommandResult(stdout: "", stderr: "", exitCode: 0))
        let client = ScanimageClient(
            runner: runner, fileExists: { $0 == "/opt/homebrew/bin/scanimage" })
        #expect(client.scanimagePath == "/opt/homebrew/bin/scanimage")
    }

    @Test func fallsBackToTheIntelHomebrewPath() {
        let runner = FakeProcessRunner(result: CommandResult(stdout: "", stderr: "", exitCode: 0))
        let client = ScanimageClient(
            runner: runner, fileExists: { $0 == "/usr/local/bin/scanimage" })
        #expect(client.scanimagePath == "/usr/local/bin/scanimage")
    }

    @Test func fallsBackToTheBareNameWhenNothingExists() {
        let runner = FakeProcessRunner(result: CommandResult(stdout: "", stderr: "", exitCode: 0))
        let client = ScanimageClient(runner: runner, fileExists: { _ in false })
        #expect(client.scanimagePath == "scanimage")
    }

    @Test func anExplicitOverrideWinsOverDiscovery() {
        let runner = FakeProcessRunner(result: CommandResult(stdout: "", stderr: "", exitCode: 0))
        let client = ScanimageClient(
            runner: runner, scanimagePath: "/custom/scanimage", fileExists: { _ in true })
        #expect(client.scanimagePath == "/custom/scanimage")
    }

    // MARK: - Scan command

    @Test func scanCommandBuildsTheExpectedArgv() throws {
        let client = makeClient()
        let settings = ScanSettings(
            resolution: 300,
            mode: .gray,
            area: ScanArea(left: 10, top: 20, width: 100, height: 150))
        let command = try client.scanCommand(
            settings: settings, format: .png, capabilities: try fiveFourSeventyCapabilities())

        #expect(command.executable == Self.homebrew)
        #expect(
            command.arguments == [
                "-d", Self.scanner,
                "--format=png",
                "--mode", "Gray",
                "--resolution", "300",
                "-l", "10",
                "-t", "20",
                "-x", "100",
                "-y", "150",
            ])
    }

    @Test func aFullBedScanOmitsGeometry() throws {
        let command = try makeClient().scanCommand(
            settings: ScanSettings(resolution: 75, mode: .color),
            format: .tiff,
            capabilities: try fiveFourSeventyCapabilities())
        #expect(
            command.arguments == [
                "-d", Self.scanner,
                "--format=tiff",
                "--mode", "Color",
                "--resolution", "75",
            ])
    }

    @Test func aDeviceWithNoModeOptionOmitsModeAndIsNotRefused() throws {
        // The hp5400 backend (the real 5470c) offers no `--mode`. Scanning must not send one, and
        // must not be refused for a mode the device never listed — the live-device bug.
        let caps = ScanimageParser.capabilities(
            fromHelp: try Fixture.text("help-hp5400-5470c"),
            deviceID: "hp5400:libusb:032:041")
        #expect(caps.modes.isEmpty)
        let command = try makeClient().scanCommand(
            settings: ScanSettings(resolution: 150, mode: .color),
            format: .png,
            capabilities: caps)
        #expect(!command.arguments.contains("--mode"))
        #expect(
            command.arguments == [
                "-d", "hp5400:libusb:032:041",
                "--format=png",
                "--resolution", "150",
            ])
    }

    @Test func aModeTheDeviceDoesNotListIsRefused() throws {
        let settings = ScanSettings(resolution: 300, mode: .color)
        let caps = ScanimageParser.capabilities(
            fromHelp: "Options specific to device `x':\n    --mode Lineart|Gray [Gray]\n",
            deviceID: Self.scanner)
        #expect(throws: SaneError.self) {
            _ = try makeClient().scanCommand(settings: settings, format: .png, capabilities: caps)
        }
    }

    @Test func aResolutionTheDeviceDoesNotListIsRefused() throws {
        let settings = ScanSettings(resolution: 1200, mode: .gray)
        #expect(throws: SaneError.self) {
            _ = try makeClient().scanCommand(
                settings: settings, format: .png, capabilities: try fiveFourSeventyCapabilities())
        }
    }

    @Test func anAreaOffTheBedIsRefused() throws {
        let area = ScanArea(left: 200, top: 0, width: 50, height: 100)
        let settings = ScanSettings(resolution: 300, mode: .gray, area: area)
        #expect(throws: SaneError.self) {
            _ = try makeClient().scanCommand(
                settings: settings, format: .png, capabilities: try fiveFourSeventyCapabilities())
        }
    }

    @Test func anAreaIsRefusedWhenTheBedSizeIsUnknown() {
        let unknownBed = ScannerCapabilities(
            device: ScannerDevice(
                deviceID: Self.scanner, backend: "avision", vendor: "", model: "", type: ""),
            modes: [.gray],
            resolutions: [300],
            bedWidthMM: 0,
            bedHeightMM: 0,
            sources: [])
        let settings = ScanSettings(
            resolution: 300, mode: .gray, area: ScanArea(left: 0, top: 0, width: 10, height: 10))
        #expect(throws: SaneError.self) {
            _ = try makeClient().scanCommand(
                settings: settings, format: .png, capabilities: unknownBed)
        }
    }
}
