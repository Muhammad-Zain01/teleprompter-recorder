import AVFoundation
import SwiftUI
import TeleprompterCore

/// The live camera picture (E2). Only this preview is mirrored, never the saved file (E5).
struct CameraPreviewView: NSViewRepresentable {
    let source: CameraPreviewSource
    /// A new value means the session was set up again, so mirroring must be applied again.
    let configurationVersion: Int
    var isMirrored = true
    /// Fill crops the preview to its frame, for circle and square shapes. The file is not cropped.
    var fills = false
    var corner: CGFloat = 0
    var isCircle = false

    func makeNSView(context: Context) -> PreviewNSView {
        PreviewNSView(source: source)
    }

    func updateNSView(_ view: PreviewNSView, context: Context) {
        view.update(isMirrored: isMirrored, fills: fills, corner: corner, isCircle: isCircle)
    }

    static func dismantleNSView(_ view: PreviewNSView, coordinator: ()) {
        view.disconnect()
    }
}

final class PreviewNSView: NSView {
    private let previewLayer = AVCaptureVideoPreviewLayer()
    private let source: CameraPreviewSource
    private var isDisconnected = false
    private var corner: CGFloat = 0
    private var isCircle = false

    init(source: CameraPreviewSource) {
        self.source = source
        super.init(frame: .zero)
        wantsLayer = true
        layer?.addSublayer(previewLayer)
        // Never `AVCaptureVideoPreviewLayer(session:)` here: it can freeze the app.
        let preview = previewLayer
        source.change { preview.session = $0 }
    }

    #if DEBUG
    /// For the camera test: is live video flowing, and is it mirrored? It never reads the picture.
    var testState: (isLive: Bool, isMirrored: Bool) {
        let connection = previewLayer.connection
        return (connection?.isActive == true && previewLayer.session?.isRunning == true,
                connection?.isVideoMirrored == true)
    }
    #endif

    isolated deinit {
        disconnect()
    }

    /// Lets go of the camera. The closure keeps the layer alive until it is disconnected, so
    /// freeing this view never touches the camera on its own.
    func disconnect() {
        guard !isDisconnected else { return }
        isDisconnected = true
        let preview = previewLayer
        preview.removeFromSuperlayer()
        source.change { _ in preview.session = nil }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Clicks and drags go to the SwiftUI view around the preview.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        previewLayer.frame = bounds
        applyShape()
    }

    func update(isMirrored: Bool, fills: Bool, corner: CGFloat, isCircle: Bool) {
        self.corner = corner
        self.isCircle = isCircle
        // Normally show the whole picture, so what you see is what gets saved.
        previewLayer.videoGravity = fills ? .resizeAspectFill : .resizeAspect
        applyShape()
        let preview = previewLayer
        source.change { _ in
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = isMirrored
            }
        }
    }

    /// SwiftUI's clip shapes don't cut camera layers, so the layer rounds itself.
    private func applyShape() {
        previewLayer.cornerRadius = isCircle ? min(bounds.width, bounds.height) / 2 : corner
        previewLayer.masksToBounds = true
    }
}

/// E7: dashed outlines for 9:16 and 16:9. They are only guides and never crop the file.
struct FramingGuidesOverlay: View {
    let guides: FramingGuides
    /// Width ÷ height of the camera picture.
    let videoAspect: Double

    var body: some View {
        Canvas { context, size in
            let picture = FramingGeometry.fit(aspect: videoAspect, in: CGRect(origin: .zero, size: size))
            for aspect in guides.aspects {
                let frame = FramingGeometry.fit(aspect: aspect, in: picture)
                    .insetBy(dx: Theme.Stroke.hairline, dy: Theme.Stroke.hairline)
                context.stroke(
                    Path(frame), with: .color(Theme.Palette.guide),
                    style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: Theme.CameraPreview.guideDash)
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
