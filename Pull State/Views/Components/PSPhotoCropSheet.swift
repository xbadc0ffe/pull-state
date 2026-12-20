import SwiftUI
import UIKit

/// Square crop sheet shown after the user picks or captures a photo. The user
/// pans and pinches the image inside a fixed 1:1 outline; on Done the image
/// is cut to that square in pixel space and stored as a JPEG
/// (`PSPhotoCrop`). UIKit only for `UIImage`, the type photos arrive in.
///
/// It is shown an image already prepared by `PSPhotoCrop.sourceImage`:
/// upright, scale 1, and downsampled once off the main thread, so a 48 MP
/// photo never has to be decoded or redrawn at full size on the main thread.
///
/// Geometry model: at `scale = 1` the image is rendered so its **shorter**
/// edge equals the on-screen crop side, fully covering the outline in one
/// dimension and overflowing in the other. `minScale = 1`; users can zoom up
/// to `maxScale = 6`. Drag offsets are clamped so the outline never escapes
/// the image — keeping the crop fully populated.
struct PSPhotoCropSheet: View {
    let sourceImage: UIImage
    let onCommit: (Data) -> Void
    /// The cropped photo couldn't be made; the caller says so.
    let onFailure: () -> Void
    let onCancel: () -> Void

    @State private var scale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var committing = false
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero

    private let maxScale: CGFloat = 6

    var body: some View {
        GeometryReader { geo in
            let canvas = geo.size
            let cropSide = max(120, min(canvas.width, canvas.height) - 64)
            let base = baseRenderedSize(for: sourceImage.size, cropSide: cropSide)

            ZStack {
                Color.black.ignoresSafeArea()

                Image(uiImage: sourceImage)
                    .resizable()
                    .frame(width: base.width, height: base.height)
                    .scaleEffect(scale * pinch)
                    .offset(
                        x: clampedOffset(offset.width + drag.width, scale: scale * pinch, base: base.width, cropSide: cropSide),
                        y: clampedOffset(offset.height + drag.height, scale: scale * pinch, base: base.height, cropSide: cropSide)
                    )

                cropOverlay(canvas: canvas, cropSide: cropSide)
                    .allowsHitTesting(false)

                VStack {
                    chrome(cropSide: cropSide, base: base, topInset: geo.safeAreaInsets.top)
                    Spacer()
                    Text("Pinch to zoom · Drag to position")
                        .font(PSFont.mono(10.5))
                        .tracking(0.6)
                        .foregroundStyle(Color.white.opacity(0.7))
                        .padding(.bottom, max(geo.safeAreaInsets.bottom, 16) + 12)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SimultaneousGesture(
                    DragGesture()
                        .updating($drag) { value, state, _ in state = value.translation }
                        .onEnded { value in
                            let proposedX = offset.width + value.translation.width
                            let proposedY = offset.height + value.translation.height
                            offset = CGSize(
                                width: clampedOffset(proposedX, scale: scale, base: base.width, cropSide: cropSide),
                                height: clampedOffset(proposedY, scale: scale, base: base.height, cropSide: cropSide)
                            )
                        },
                    MagnifyGesture()
                        .updating($pinch) { value, state, _ in state = value.magnification }
                        .onEnded { value in
                            scale = min(maxScale, max(1, scale * value.magnification))
                            offset = CGSize(
                                width: clampedOffset(offset.width, scale: scale, base: base.width, cropSide: cropSide),
                                height: clampedOffset(offset.height, scale: scale, base: base.height, cropSide: cropSide)
                            )
                        }
                )
            )
        }
        .background(Color.black.ignoresSafeArea())
    }

    /// The sub-page bar pieces (`PSNavBarRow`, `PSNavTextButton`,
    /// `PSNavSaveButton`), in white over the black backdrop.
    private func chrome(cropSide: CGFloat, base: CGSize, topInset: CGFloat) -> some View {
        PSNavBarRow {
            PSNavTextButton(title: "Cancel", weight: .semibold, tint: .white, action: onCancel)
            Text("Crop photo")
                .foregroundStyle(.white)
                .font(PSFont.display(PSNavMetrics.title, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            PSNavSaveButton(title: "Done", enabled: !committing) {
                commit(cropSide: cropSide, base: base)
            }
        }
        .frame(minHeight: PSNavMetrics.button)
        .padding(.horizontal, 16)
        // GeometryReader's safeAreaInsets is non-zero when the GR is laid out
        // against the full screen (as happens inside .fullScreenCover) and
        // zero when the GR sits inside the safe area. Either way, adding an
        // explicit 16pt below that inset keeps the chrome clear of the status
        // bar / dynamic island with comfortable breathing room on every
        // supported iPhone form factor.
        .padding(.top, topInset + 16)
    }

    @ViewBuilder
    private func cropOverlay(canvas: CGSize, cropSide: CGFloat) -> some View {
        let frame = CGRect(
            x: (canvas.width - cropSide) / 2,
            y: (canvas.height - cropSide) / 2,
            width: cropSide,
            height: cropSide
        )
        ZStack {
            Path { p in
                p.addRect(CGRect(origin: .zero, size: canvas))
                p.addRect(frame)
            }
            .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))

            Path { p in p.addRect(frame) }
                .stroke(Color.white.opacity(0.85), lineWidth: 1.25)
        }
    }

    private func baseRenderedSize(for imgSize: CGSize, cropSide: CGFloat) -> CGSize {
        guard imgSize.width > 0, imgSize.height > 0 else {
            return CGSize(width: cropSide, height: cropSide)
        }
        // At scale = 1 the shorter side fills the crop outline; longer side overflows.
        if imgSize.width <= imgSize.height {
            let w = cropSide
            let h = cropSide * imgSize.height / imgSize.width
            return CGSize(width: w, height: h)
        } else {
            let h = cropSide
            let w = cropSide * imgSize.width / imgSize.height
            return CGSize(width: w, height: h)
        }
    }

    private func clampedOffset(_ proposed: CGFloat, scale: CGFloat, base: CGFloat, cropSide: CGFloat) -> CGFloat {
        let effective = base * scale
        let slack = max(0, (effective - cropSide) / 2)
        return min(slack, max(-slack, proposed))
    }

    /// Cuts the outlined square and encodes the JPEG off the main thread.
    private func commit(cropSide: CGFloat, base: CGSize) {
        guard !committing else { return }
        guard sourceImage.imageOrientation == .up, let cg = sourceImage.cgImage,
              let rect = PSPhotoCrop.cropRect(
                imagePixels: CGSize(width: cg.width, height: cg.height),
                base: base, scale: scale, offset: offset, cropSide: cropSide)
        else {
            onFailure()
            return
        }
        committing = true
        Task {
            let data = await Task.detached(priority: .userInitiated) {
                PSPhotoCrop.jpeg(from: cg, cropping: rect)
            }.value
            committing = false
            if let data { onCommit(data) } else { onFailure() }
        }
    }
}

/// The photo maths of the crop step, apart from the view so it is
/// unit-tested: preparing a picked or captured photo for the crop screen,
/// the square to cut, and the stored JPEG. Pure and thread-safe; the slow
/// parts run off the main actor.
nonisolated enum PSPhotoCrop {
    /// Longest edge, in pixels, of the image the crop screen works on: big
    /// enough to zoom in, small enough to decode and show quickly.
    static let maxSourceEdge: CGFloat = 4096
    /// Longest edge of the stored JPEG: ample for the hero slot
    /// (`PSContentColumn.maxWidth`) at 2×, where a 12 MP original would be
    /// a 3000 px blob every thumbnail has to decode.
    static let maxOutputEdge: CGFloat = 1200
    static let jpegQuality: CGFloat = 0.85

    /// Picked photo bytes, decoded for cropping: downsampled with ImageIO
    /// (the full-size bitmap is never made), EXIF orientation applied, scale
    /// 1. Nil when the bytes aren't an image this device can read.
    static func sourceImage(from data: Data) -> UIImage? {
        PSThumbnailCache.downsample(data, maxPixels: maxSourceEdge)
    }

    /// A camera capture, drawn upright at scale 1 and no larger than
    /// `maxSourceEdge`.
    static func sourceImage(from image: UIImage) -> UIImage? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixels.width >= 1, pixels.height >= 1 else { return nil }
        let factor = min(1, maxSourceEdge / max(pixels.width, pixels.height))
        let size = CGSize(width: (pixels.width * factor).rounded(), height: (pixels.height * factor).rounded())
        return render(size: size) { image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    /// The square, in pixels, under the crop outline: the image (upright,
    /// `imagePixels` big) is drawn `base` points big at `scale`, moved by
    /// `offset`, under an outline `cropSide` points across. Whole pixels, one
    /// side for both edges and always inside the image, so the crop is
    /// exactly square. Nil for an empty image or geometry.
    static func cropRect(imagePixels: CGSize, base: CGSize, scale: CGFloat, offset: CGSize,
                         cropSide: CGFloat) -> CGRect? {
        let width = imagePixels.width.rounded(.down), height = imagePixels.height.rounded(.down)
        guard width >= 1, height >= 1, base.width > 0, scale > 0, cropSide > 0 else { return nil }
        let pixelsPerPoint = width / (base.width * scale)
        let side = min(min(width, height), max(1, (cropSide * pixelsPerPoint).rounded()))
        let centerX = width / 2 - offset.width * pixelsPerPoint
        let centerY = height / 2 - offset.height * pixelsPerPoint
        let x = min(max(0, (centerX - side / 2).rounded()), width - side)
        let y = min(max(0, (centerY - side / 2).rounded()), height - side)
        return CGRect(x: x, y: y, width: side, height: side)
    }

    /// Cuts `rect` out of `image` and encodes the stored JPEG, scaled down to
    /// `maxOutputEdge` when bigger (never up).
    static func jpeg(from image: CGImage, cropping rect: CGRect) -> Data? {
        guard let cropped = image.cropping(to: rect) else { return nil }
        let side = CGFloat(cropped.width)
        if side <= maxOutputEdge {
            return UIImage(cgImage: cropped).jpegData(compressionQuality: jpegQuality)
        }
        let target = CGSize(width: maxOutputEdge, height: maxOutputEdge)
        let small = render(size: target) { UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: target)) }
        return small?.jpegData(compressionQuality: jpegQuality)
    }

    /// An opaque, scale-1 bitmap `size` pixels big, drawn by `draw`.
    private static func render(size: CGSize, draw: () -> Void) -> UIImage? {
        guard size.width >= 1, size.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw() }
    }
}
