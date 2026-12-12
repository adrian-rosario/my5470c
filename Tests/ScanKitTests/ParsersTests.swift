import Testing

@testable import ScanKit

@Suite struct ParsersTests {

    @Test func listFixtureYieldsBothDevices() throws {
        let devices = ScanimageParser.devices(fromList: try Fixture.text("scanimage-L"))
        #expect(devices.count == 2)
    }

    @Test func the5470cParsesIntoDeviceFields() throws {
        let devices = ScanimageParser.devices(fromList: try Fixture.text("scanimage-L"))
        let scanner = try #require(devices.first { $0.deviceID == "avision:libusb:001:005" })
        #expect(scanner.backend == "avision")
        #expect(scanner.vendor == "Hewlett-Packard")
        #expect(scanner.model == "ScanJet 5470c")
        #expect(scanner.type == "flatbed scanner")
    }

    @Test func sheetfedScannersAreTypedAsSheetfed() throws {
        let devices = ScanimageParser.devices(fromList: try Fixture.text("scanimage-L"))
        let feeder = try #require(devices.first { $0.backend == "epjitsu" })
        #expect(feeder.type == "sheetfed scanner")
        #expect(feeder.vendor == "Fujitsu")
        #expect(feeder.model == "ScanSnap S1300i")
    }

    @Test func blankAndUnrecognisedLinesAreSkipped() {
        let text = """

            scanimage: warning, something unexpected
            device `avision:libusb:001:005' is a Hewlett-Packard ScanJet 5470c flatbed scanner

            """
        let devices = ScanimageParser.devices(fromList: text)
        #expect(devices.map(\.deviceID) == ["avision:libusb:001:005"])
    }

    @Test func helpFixtureYieldsTheCapabilities() throws {
        let caps = ScanimageParser.capabilities(
            fromHelp: try Fixture.text("help-avision-5470c"),
            deviceID: "avision:libusb:001:005")
        #expect(caps.modes == [.lineart, .gray, .color])
        #expect(caps.resolutions == [75, 100, 150, 200, 300, 600])
        #expect(caps.bedWidthMM == 215)
        #expect(caps.bedHeightMM == 297)
        #expect(caps.sources == ["Flatbed"])
        #expect(caps.device.deviceID == "avision:libusb:001:005")
        #expect(caps.device.backend == "avision")
    }

    @Test func unknownOptionsAndModesAreIgnoredNotGuessed() {
        let text = """
            Options specific to device `hp5400:libusb:001:014':
                --color-bw-state Gray scale|Color image [Color image]
                            Selects the color mode.

                --resolution 75|300dpi [75]
                            Sets the resolution.
                --gamma 0..2 [1]
                            Unknown option, must be skipped.
                -x 0..216mm [216]
                            Width of scan-area.
            """
        let caps = ScanimageParser.capabilities(
            fromHelp: text, deviceID: "hp5400:libusb:001:014")
        #expect(caps.modes.isEmpty)
        #expect(caps.resolutions == [75, 300])
        #expect(caps.bedWidthMM == 216)
        #expect(caps.bedHeightMM == 0)
    }

    /// The real 5470c on the hp5400 backend offers no `--mode` option, and `--color-bw-state` is a
    /// read-only panel sensor, not a scan mode. Captured from an actual device.
    @Test func hp5400DeviceOffersNoModesAndParsesResolutions() throws {
        let caps = ScanimageParser.capabilities(
            fromHelp: try Fixture.text("help-hp5400-5470c"),
            deviceID: "hp5400:libusb:032:041")
        #expect(caps.modes.isEmpty)
        #expect(caps.resolutions == [75, 150, 300, 600, 1200])
        #expect(caps.bedWidthMM == 216)
        #expect(caps.bedHeightMM == 297)
        #expect(caps.device.backend == "hp5400")
    }
}
