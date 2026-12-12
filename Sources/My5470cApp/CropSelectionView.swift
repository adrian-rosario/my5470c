import ScanKit
import SwiftUI

/// A drag-to-select marquee drawn over the preview image. The user drags out one rectangle; the
/// area outside it is dimmed and the rectangle gets a visible border. The selection is reported
/// back as a `NormalizedRect` (`0...1`, top-left origin) so it maps cleanly onto the bed via
/// `CropMapping`, independent of the pixel size the overlay happens to be drawn at.
///
/// The view must be given a frame that matches the displayed image exactly (the caller computes the
/// aspect-fit rect), so normalized coordinates line up with the scanned pixels.
struct CropSelectionView: View {
    /// The committed selection, shared with the model. Writing `nil` clears the marquee.
    @Binding var selection: NormalizedRect?

    /// The live drag, in this view's local points; `nil` when not dragging.
    @State private var dragRect: CGRect?

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            ZStack {
                if let rect = currentRect(in: size) {
                    // Dim everything, then punch out the selection so inside looks un-dimmed.
                    ZStack {
                        Color.black.opacity(0.35)
                        Rectangle()
                            .path(in: rect)
                            .fill(Color.black)
                            .blendMode(.destinationOut)
                    }
                    .compositingGroup()

                    Rectangle()
                        .path(in: rect)
                        .stroke(Color.accentColor, lineWidth: 1.5)
                }
            }
            // Fill the whole preview so the first drag has something to hit: an empty ZStack
            // collapses to zero size, which would make the gesture area 0×0 until a selection
            // already existed (you could never start the first drag).
            .frame(width: size.width, height: size.height)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        dragRect = rect(from: value.startLocation, to: value.location, in: size)
                    }
                    .onEnded { value in
                        let r = rect(from: value.startLocation, to: value.location, in: size)
                        dragRect = nil
                        selection = normalized(r, in: size)
                    }
            )
        }
    }

    /// The rectangle to draw: the live drag while dragging, else the committed selection.
    private func currentRect(in size: CGSize) -> CGRect? {
        if let dragRect { return dragRect }
        guard let selection, size.width > 0, size.height > 0 else { return nil }
        return CGRect(
            x: selection.x * size.width,
            y: selection.y * size.height,
            width: selection.width * size.width,
            height: selection.height * size.height)
    }

    /// A normalized, positive rectangle from two drag points, clamped to the view bounds.
    private func rect(from a: CGPoint, to b: CGPoint, in size: CGSize) -> CGRect {
        let minX = max(0, min(a.x, b.x))
        let minY = max(0, min(a.y, b.y))
        let maxX = min(size.width, max(a.x, b.x))
        let maxY = min(size.height, max(a.y, b.y))
        return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }

    /// Convert a point rect to normalized coordinates, or `nil` if it is degenerate.
    private func normalized(_ rect: CGRect, in size: CGSize) -> NormalizedRect? {
        guard size.width > 0, size.height > 0, rect.width > 1, rect.height > 1 else { return nil }
        return NormalizedRect(
            x: rect.minX / size.width,
            y: rect.minY / size.height,
            width: rect.width / size.width,
            height: rect.height / size.height)
    }
}
