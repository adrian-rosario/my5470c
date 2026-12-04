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

/// The scan window: preview on the left, scanner + settings + actions on the right.
struct ContentView: View {
    @State private var model = ScanModel()

    var body: some View {
        HSplitView {
            ZStack {
                if let image = model.image {
                    // A completed full-bed or region scan: just show it.
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .scaledToFit()
                        .padding()
                } else if let preview = model.previewImage {
                    // The preview: show it with the crop overlay, aligned to the fitted image.
                    PreviewCropPane(preview: preview, selection: $model.selection)
                } else {
                    ContentUnavailableView(
                        "No scan yet", systemImage: "scanner",
                        description: Text("Pick a scanner, press Preview to crop, or Scan."))
                }
                if model.isBusy {
                    ProgressView().controlSize(.large)
                }
            }
            .frame(minWidth: 360, maxWidth: .infinity, maxHeight: .infinity)

            Form {
                Section("Scanner") {
                    Picker("Device", selection: $model.selectedDeviceID) {
                        Text("—").tag(String?.none)
                        ForEach(model.devices) { device in
                            Text(device.model.isEmpty ? device.deviceID : device.model)
                                .tag(Optional(device.deviceID))
                        }
                    }
                    Button("Refresh", systemImage: "arrow.clockwise") {
                        Task { await model.refreshDevices() }
                    }
                    .disabled(model.isBusy)
                }

                if let caps = model.capabilities {
                    Section("Settings") {
                        Picker("Mode", selection: $model.mode) {
                            ForEach(caps.modes, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        Picker("Resolution", selection: $model.resolution) {
                            ForEach(caps.resolutions, id: \.self) { Text("\($0) dpi").tag($0) }
                        }
                        Picker("Format", selection: $model.format) {
                            Text("PNG").tag(ScanFormat.png)
                            Text("TIFF").tag(ScanFormat.tiff)
                        }
                    }
                }

                Section("Capture") {
                    Button("Preview", systemImage: "rectangle.dashed") {
                        Task { await model.preview() }
                    }
                    .disabled(!model.canPreview)

                    Button("Scan selection", systemImage: "crop") {
                        Task { await model.scanRegion() }
                    }
                    .disabled(!model.canScanRegion)

                    Button("Scan full bed", systemImage: "scanner") {
                        Task { await model.scan() }
                    }
                    .disabled(!model.canScan)

                    if let area = model.selectionArea {
                        LabeledContent(
                            "Selection",
                            value: String(
                                format: "%.0f × %.0f mm", area.width, area.height)
                        )
                        .font(.caption)
                        Button("Clear selection", systemImage: "xmark") {
                            model.selection = nil
                        }
                        .disabled(model.isBusy)
                    } else if model.previewImage != nil {
                        Text("Drag on the preview to select a region.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button("Save…", systemImage: "square.and.arrow.down") { model.save() }
                        .disabled(!model.canSave)
                }

                if let status = model.statusMessage {
                    Text(status).font(.caption).foregroundStyle(.secondary)
                }
                if let error = model.errorMessage {
                    Text(error).font(.caption).foregroundStyle(.red)
                }
            }
            .formStyle(.grouped)
            .frame(width: 300)
        }
        .frame(minWidth: 720, minHeight: 460)
        .task { await model.refreshDevices() }
    }
}

/// Shows the preview image with the crop overlay sized to exactly match the fitted image, so a
/// marquee in normalized coordinates lines up with the scanned pixels.
private struct PreviewCropPane: View {
    let preview: CGImage
    @Binding var selection: NormalizedRect?

    var body: some View {
        GeometryReader { geo in
            let inset: CGFloat = 16
            let available = CGSize(
                width: max(0, geo.size.width - inset * 2),
                height: max(0, geo.size.height - inset * 2))
            let fitted = Self.aspectFit(
                content: CGSize(width: preview.width, height: preview.height), in: available)

            Image(decorative: preview, scale: 1)
                .resizable()
                .frame(width: fitted.width, height: fitted.height)
                .overlay { CropSelectionView(selection: $selection) }
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    /// The largest rect with `content`'s aspect ratio that fits inside `bounds`.
    private static func aspectFit(content: CGSize, in bounds: CGSize) -> CGSize {
        guard content.width > 0, content.height > 0, bounds.width > 0, bounds.height > 0 else {
            return .zero
        }
        let scale = min(bounds.width / content.width, bounds.height / content.height)
        return CGSize(width: content.width * scale, height: content.height * scale)
    }
}
