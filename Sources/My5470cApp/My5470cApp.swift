import AppKit
import ScanKit
import SwiftUI
import UniformTypeIdentifiers

@main
struct My5470cApp: App {
    init() {
        // Run from SwiftPM (`swift run`) there is no app bundle, so macOS would treat this as an
        // accessory: no Dock icon, invisible to Cmd-Tab, and — the real problem — file panels like
        // the Save exporter won't present. Promote it to a normal foreground app.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)

        // Replace the generic SwiftPM-executable Dock icon with the app icon. This works even when
        // run unbundled via `swift run`; a real `.app` bundle (M10) will carry the .icns instead.
        if let url = Bundle.module.url(forResource: "AppIcon", withExtension: "png"),
            let icon = NSImage(contentsOf: url)
        {
            NSApplication.shared.applicationIconImage = icon
        }
    }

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
                        if caps.modes.isEmpty {
                            // The backend offers no selectable mode (e.g. hp5400): it scans in its
                            // native colour mode. Show that rather than an empty picker.
                            LabeledContent("Mode", value: "Color (native)")
                        } else {
                            Picker("Mode", selection: $model.mode) {
                                ForEach(caps.modes, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                        }
                        Picker("Resolution", selection: $model.resolution) {
                            ForEach(caps.resolutions, id: \.self) { Text("\($0) dpi").tag($0) }
                        }
                        Picker("Format", selection: $model.format) {
                            Text("PNG").tag(ScanFormat.png)
                            Text("TIFF").tag(ScanFormat.tiff)
                        }
                        Picker("Units", selection: $model.lengthUnit) {
                            Text("Millimeters").tag(LengthUnit.millimeters)
                            Text("Inches").tag(LengthUnit.inches)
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
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canScanRegion)

                    Button("Scan full bed", systemImage: "scanner") {
                        Task { await model.scan() }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canScan)

                    if let area = model.selectionArea {
                        LabeledContent(
                            "Selection",
                            value: model.lengthUnit.formatSize(
                                width: area.width, height: area.height)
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

                if model.previewImage != nil || model.image != nil {
                    Section("Adjust") {
                        Picker("Output", selection: $model.processing.output) {
                            Text("Color").tag(ProcessingOptions.Output.color)
                            Text("Grayscale").tag(ProcessingOptions.Output.grayscale)
                            Text("Black & White").tag(ProcessingOptions.Output.blackAndWhite)
                        }
                        if model.processing.output == .blackAndWhite {
                            LabeledContent("Threshold") {
                                HStack {
                                    Slider(value: $model.processing.bwThreshold, in: 0...255)
                                    Text("\(Int(model.processing.bwThreshold))")
                                        .monospacedDigit()
                                        .frame(width: 30, alignment: .trailing)
                                }
                            }
                        }
                        Picker("Descreen", selection: $model.processing.descreen) {
                            Text("Off").tag(DescreenStrength.off)
                            Text("Light").tag(DescreenStrength.light)
                            Text("Medium").tag(DescreenStrength.medium)
                            Text("Strong").tag(DescreenStrength.strong)
                        }
                        Toggle(
                            "High-quality descreen (slower)",
                            isOn: $model.processing.descreenHighQuality
                        )
                        .disabled(model.processing.descreen == .off)
                        Toggle("Deskew", isOn: $model.processing.deskew)
                        Toggle("Sharpen", isOn: $model.processing.sharpen)
                        Toggle("Auto-crop to content", isOn: $model.processing.autoCrop)
                        if model.image == nil {
                            Text("Scan the full bed or a selection to adjust it.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Descreen removes the moiré from scanned printed pages.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(model.image == nil || model.isBusy)
                }

                Section {
                    Button("Save…", systemImage: "square.and.arrow.down") {
                        model.isExporting = true
                    }
                    .disabled(!model.canSave)
                    if !model.canSave && model.previewImage != nil {
                        Text("Scan the selection or the full bed first, then Save.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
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
        .fileExporter(
            isPresented: $model.isExporting,
            document: model.exportDocument,
            contentType: model.exportContentType,
            defaultFilename: "scan"
        ) { result in
            model.noteExport(result)
        }
        .onChange(of: model.processing) { _, _ in
            Task { await model.reprocess() }
        }
        .onChange(of: model.format) { _, _ in
            Task { await model.reprocess() }
        }
        .task { await model.refreshDevices() }
    }
}

/// Wraps a completed scan's bytes (PNG or TIFF) so SwiftUI's `fileExporter` can write them. Export
/// only — reading isn't needed, and the exporter presents reliably even when run via `swift run`.
struct ScanDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.png, .tiff]

    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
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
