import Foundation
import Testing

/// Loads a text fixture captured from the real 5470c (bundled via Package.swift resources).
/// M1's parser tests use this; M0 just confirms the resources are wired and non-empty.
enum Fixture {
    static func text(_ name: String) throws -> String {
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"),
            "missing fixture \(name).txt")
        return try String(contentsOf: url, encoding: .utf8)
    }
}

@Suite struct FixtureTests {

    @Test func deviceListFixtureHasThe5470c() throws {
        let text = try Fixture.text("scanimage-L")
        #expect(text.contains("ScanJet 5470c"))
        #expect(text.contains("avision:libusb:"))
    }

    @Test func helpFixtureListsTheCoreOptions() throws {
        let text = try Fixture.text("help-avision-5470c")
        for option in ["--mode", "--resolution", "--source", "-l ", "-x "] {
            #expect(text.contains(option), "help should advertise \(option)")
        }
    }
}
