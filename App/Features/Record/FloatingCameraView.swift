import SwiftUI
import TeleprompterCore

/// What the floating camera window shows (E3, K6, K8).
struct FloatingCameraView: View {
    let app: AppState

    private var windows: CameraPanelController { app.cameraPanel }
    private var capture: any CaptureServicing { app.capture }
    private var isCircle: Bool { windows.shape == .circle }

    private var corner: CGFloat {
        switch windows.shape {
        case .rounded: Theme.CameraPreview.corner
        case .square: Theme.CameraPreview.squareCorner
        case .circle: 0
        }
    }

    var body: some View {
        ZStack {
            outline.fill(Theme.Palette.stage)
            if let source = capture.previewSource, capture.isPreviewReady {
                CameraPreviewView(
                    source: source, configurationVersion: capture.configurationVersion,
                    isMirrored: app.settings.value.mirrorsPreview,
                    fills: windows.shape != .rounded, corner: corner, isCircle: isCircle
                )
                // Guides don't fit a circle.
                if !isCircle {
                    FramingGuidesOverlay(
                        guides: app.settings.value.framingGuides,
                        videoAspect: windows.shape == .rounded
                            ? capture.videoSize.width / max(capture.videoSize.height, 1)
                            : 1
                    )
                }
            } else {
                Image(systemName: "video.slash")
                    .foregroundStyle(Theme.Palette.textSecondary)
                    .accessibilityLabel("No camera picture")
            }
        }
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
        .overlay(alignment: .top) {
            if app.recorder.isBusy, let badge {
                StatusBadge(kind: badge).padding(Theme.Spacing.m)
            }
        }
        .overlay(alignment: .bottom) {
            if windows.isHovering { controls.padding(Theme.Spacing.m) }
        }
        .overlay(alignment: .bottomTrailing) {
            if windows.isHovering {
                ResizeGrip(onChange: windows.continueResize, onEnd: windows.endResize)
                    .padding(Theme.Spacing.xs)
            }
        }
        .themeAnimation(value: windows.isHovering)
        .preferredColorScheme(.dark)
    }

    private var outline: AnyShape {
        isCircle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: corner))
    }

    private var controls: some View {
        HStack(spacing: Theme.Spacing.xs) {
            ForEach(PreviewShape.allCases, id: \.self) { shape in
                IconButton(systemName: icon(shape), label: "\(shape.rawValue.capitalized) preview",
                           isOn: windows.shape == shape) {
                    windows.setShape(shape)
                }
            }
            IconButton(systemName: "xmark", label: "Close camera preview") { windows.hide() }
        }
    }

    private func icon(_ shape: PreviewShape) -> String {
        switch shape {
        case .rounded: "rectangle.roundedtop"
        case .square: "square"
        case .circle: "circle"
        }
    }

    private var badge: StatusBadge.Kind? {
        switch capture.phase {
        case .recording, .pausing: .recording
        case .paused, .resuming: .paused
        case .idle, .starting, .saving: nil
        }
    }
}
