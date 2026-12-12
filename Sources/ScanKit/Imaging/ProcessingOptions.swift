import Foundation

/// The post-capture adjustments the user has chosen, and the order they apply in. Pure and
/// `Sendable`, so the (potentially slow) pipeline can run off the main actor on a detached task.
///
/// Pipeline order: descreen → auto-crop → sharpen → tone convert. Descreen first so sharpening and
/// cropping act on de-moiréd pixels; convert last so colour is available to every earlier stage.
public struct ProcessingOptions: Sendable, Equatable {

    /// Final tone of the output.
    public enum Output: String, Sendable, CaseIterable {
        case color, grayscale, blackAndWhite
    }

    public var descreen: DescreenStrength = .off
    /// Use the slower frequency-domain (FFT) descreen instead of the fast Gaussian one.
    public var descreenHighQuality: Bool = false
    public var deskew: Bool = false
    public var autoCrop: Bool = false
    public var sharpen: Bool = false
    public var output: Output = .color
    /// The luminance cut-off for Black & White output (0...255): pixels at or above become white,
    /// below become black. Only used when `output == .blackAndWhite`.
    public var bwThreshold: Double = 128

    public init() {}

    /// True when no stage would change the image — the raw scan can be used as-is.
    public var isIdentity: Bool {
        descreen == .off && !deskew && !autoCrop && !sharpen && output == .color
    }

    /// Apply the enabled stages, in order, to `image`.
    public func apply(to image: PixelImage) -> PixelImage {
        var img = image
        if descreen != .off {
            img = descreenHighQuality ? img.descreenFFT(descreen) : img.descreen(descreen)
        }
        if deskew { img = img.deskew() }
        if autoCrop, let rect = img.contentRect() { img = img.cropped(to: rect) }
        if sharpen { img = img.unsharpMask() }
        switch output {
        case .color: break
        case .grayscale: img = img.grayscale()
        case .blackAndWhite:
            img = img.blackAndWhite(threshold: UInt8(max(0, min(255, bwThreshold.rounded()))))
        }
        return img
    }
}
