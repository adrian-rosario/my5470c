import ScanKit
import SwiftUI

@main
struct My5470cApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
    }
}

/// Placeholder shell for M0 — the device picker, settings form, preview/crop and save land in M2–M3.
struct ContentView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "scanner")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("my5470c")
                .font(.title2).bold()
            Text("Scanning engine v\(ScanKit.version) — UI coming in M2.")
                .foregroundStyle(.secondary)
        }
        .padding(40)
        .frame(minWidth: 360, minHeight: 240)
    }
}
