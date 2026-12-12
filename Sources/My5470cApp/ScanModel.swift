import AppKit
import ImageIO
import Observation
import ScanKit
import UniformTypeIdentifiers

/// Drives the scan window: discover devices, load what the selected one supports, scan, preview,
/// save.
/// All SANE work goes through an injected `SaneClient` (real one shells out to `scanimage`), so the
/// model stays testable and the UI never touches the OS directly.
@MainActor
@Observable
final class ScanModel {

    private let client: any SaneClient

    init(client: any SaneClient = ScanimageClient(runner: SubprocessRunner())) {
        self.client = client
    }

    // Discovery + selection
    private(set) var devices: [ScannerDevice] = []
    var selectedDeviceID: String? {
        didSet {
            if selectedDeviceID != oldValue { Task { await loadCapabilities() } }
        }
    }
    private(set) var capabilities: ScannerCapabilities?

    // Settings (constrained to what the device reports once capabilities load)
    var mode: ScanMode = .color
    var resolution: Int = 150
    var format: ScanFormat = .png

    /// The dpi a preview scan uses: fast and low-res, just enough to pick a crop region. The
    /// nearest value the device actually offers to this target is used.
    private static let previewTargetDPI = 100

    /// Post-capture adjustments (descreen, auto-crop, sharpen, tone). Applied to the raw scan to
    /// produce `image`/`imageData`; changing them re-renders from the raw pixels (no re-scan).
    var processing = ProcessingOptions()

    /// The unit lengths are shown in (display only — scans are always in mm).
    var lengthUnit: LengthUnit = .millimeters

    // Output
    /// A low-res full-bed scan used only for cropping. Separate from the final image.
    private(set) var previewImage: CGImage?
    /// The final (full-bed or region) scan, decoded for display — raw or adjusted per `processing`.
    private(set) var image: CGImage?
    /// The final scan's bytes (PNG/TIFF), what Save writes — raw or adjusted per `processing`.
    private(set) var imageData: Data?
    /// The unmodified scan, kept so adjustments re-render without re-scanning.
    private(set) var rawImageData: Data?
    private var rawPixels: PixelImage?

    /// The crop marquee in normalized preview coordinates (`0...1`, top-left origin). `nil` scans
    /// the whole bed. Set by the crop overlay.
    var selection: NormalizedRect?

    // Status
    private(set) var isBusy = false
    private(set) var statusMessage: String?
    private(set) var errorMessage: String?

    /// The selection mapped to a bed area, or `nil` when there is no valid region to scan.
    var selectionArea: ScanArea? {
        guard let caps = capabilities, let selection else { return nil }
        return CropMapping.scanArea(
            for: selection, bedWidthMM: caps.bedWidthMM, bedHeightMM: caps.bedHeightMM)
    }

    var canPreview: Bool { capabilities != nil && !isBusy }
    var canScan: Bool { capabilities != nil && !isBusy }
    var canScanRegion: Bool { selectionArea != nil && !isBusy }
    var canSave: Bool { imageData != nil && !isBusy }

    /// `scanimage -L`. Auto-selects the first device (which loads its capabilities).
    func refreshDevices() async {
        await run("Looking for scanners…") {
            let found = try await self.client.listDevices()
            self.devices = found
            if self.selectedDeviceID == nil
                || !found.contains(where: { $0.deviceID == self.selectedDeviceID })
            {
                self.selectedDeviceID = found.first?.deviceID
            }
            self.statusMessage = found.isEmpty ? "No scanners found." : nil
        }
    }

    private func loadCapabilities() async {
        guard let id = selectedDeviceID else {
            capabilities = nil
            return
        }
        await run("Reading scanner options…") {
            let caps = try await self.client.capabilities(of: id)
            self.capabilities = caps
            // Default to sensible, device-offered values.
            if !caps.modes.contains(self.mode) { self.mode = caps.modes.first ?? .color }
            if !caps.resolutions.contains(self.resolution) {
                self.resolution =
                    caps.resolutions.sorted()
                    .min(by: { abs($0 - 150) < abs($1 - 150) }) ?? (caps.resolutions.first ?? 150)
            }
        }
    }

    /// A quick, low-res full-bed scan used only for choosing a crop region. Honors the selected
    /// mode but drops to a low dpi, and is kept separate from the final image. Clears any prior
    /// final scan so the preview pane shows the preview.
    func preview() async {
        guard let caps = capabilities else { return }
        await run("Previewing…") {
            let dpi = Self.nearestResolution(to: Self.previewTargetDPI, in: caps.resolutions)
            let settings = ScanSettings(resolution: dpi, mode: self.mode, area: nil)
            // Preview is always a PNG for decoding; the final scan still honors `format`.
            let data = try await self.client.scan(
                settings: settings, format: .png, capabilities: caps)
            self.previewImage = Self.decode(data)
            self.image = nil
            self.imageData = nil
            self.statusMessage = "Preview ready. Drag on it to select a region."
        }
    }

    /// Scan the full bed with the current settings (ignores any selection).
    func scan() async {
        guard let caps = capabilities else { return }
        await run("Scanning…") {
            let settings = ScanSettings(resolution: self.resolution, mode: self.mode, area: nil)
            try await self.finalScan(settings: settings, caps: caps)
        }
    }

    /// Scan just the selected region. Fails closed if the selection maps to no valid area.
    func scanRegion() async {
        guard let caps = capabilities else { return }
        await run("Scanning selection…") {
            guard let area = self.selectionArea else {
                throw SaneError.invalidRequest(reason: "no valid region is selected")
            }
            let settings = ScanSettings(
                resolution: self.resolution, mode: self.mode, area: area)
            try await self.finalScan(settings: settings, caps: caps)
        }
    }

    /// Run a final scan, keep the raw bytes, and render the result through the current adjustments.
    private func finalScan(settings: ScanSettings, caps: ScannerCapabilities) async throws {
        let data = try await client.scan(
            settings: settings, format: format, capabilities: caps)
        rawImageData = data
        rawPixels = PixelImageCodec.decode(data)
        try await renderProcessed()
        statusMessage = "Scanned \(data.count / 1024) KB."
    }

    /// Re-render `image`/`imageData` from the raw scan using the current `processing`. Called after a
    /// scan and whenever an adjustment changes. The pipeline runs off the main actor (it can be slow
    /// on a full-bed scan); `PixelImage`/`ProcessingOptions` are `Sendable`.
    func reprocess() async {
        guard rawPixels != nil || rawImageData != nil else { return }
        await run("Applying adjustments…") { try await self.renderProcessed() }
    }

    private func renderProcessed() async throws {
        guard let raw = rawPixels, let rawData = rawImageData else {
            // Decode failed earlier: fall back to the raw bytes unmodified.
            imageData = rawImageData
            image = rawImageData.flatMap(Self.decode)
            return
        }
        if processing.isIdentity {
            imageData = rawData
            image = PixelImageCodec.cgImage(from: raw) ?? Self.decode(rawData)
            return
        }
        let options = processing
        let outputFormat = format
        let processed = await Task.detached { options.apply(to: raw) }.value
        guard let data = PixelImageCodec.encode(processed, as: outputFormat) else {
            throw SaneError.invalidRequest(reason: "could not render the adjusted image")
        }
        imageData = data
        image = PixelImageCodec.cgImage(from: processed) ?? Self.decode(data)
    }

    /// Drives the SwiftUI `fileExporter` sheet. The Save button sets this true.
    var isExporting = false

    /// The content type the exporter writes, following the chosen format.
    var exportContentType: UTType { format == .png ? .png : .tiff }

    /// The last scan wrapped as a document for `fileExporter`, or `nil` when there is nothing to
    /// save. Built from the already-scanned bytes — no re-scan.
    var exportDocument: ScanDocument? { imageData.map(ScanDocument.init(data:)) }

    /// Called by `fileExporter` on completion. Keeps status/error honest.
    func noteExport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            statusMessage = "Saved to \(url.path(percentEncoded: false))"
            errorMessage = nil
        case .failure(let error):
            errorMessage = "Could not save: \(error.localizedDescription)"
            statusMessage = nil
        }
    }

    /// Run an async step with busy/error bookkeeping, keeping the UI honest and fail-closed.
    private func run(_ message: String, _ body: @escaping () async throws -> Void) async {
        isBusy = true
        statusMessage = message
        errorMessage = nil
        do {
            try await body()
        } catch let error as SaneError {
            errorMessage = error.errorDescription ?? "Scanner error."
            statusMessage = nil
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = nil
        }
        isBusy = false
    }

    private static func decode(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    /// The offered resolution closest to `target`, falling back to the lowest offered, then
    /// `target`.
    private static func nearestResolution(to target: Int, in offered: [Int]) -> Int {
        offered.min(by: { abs($0 - target) < abs($1 - target) }) ?? target
    }
}
