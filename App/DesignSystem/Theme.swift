import AppKit
import SwiftUI
import TeleprompterCore

/// The ONE place for colors, fonts, spacing, corners, shadows and motion (K2).
/// Screens and components never use raw values.
enum Theme {
    /// The main window is light. The teleprompter and floating camera sit over other apps and stay
    /// dark, so each color has a light and a dark value and follows the window it is drawn in.
    enum Palette {
        static let background = adaptive(light: 0xF7F5F0, dark: 0x0E0F12)
        static let sidebar = adaptive(light: 0xEFEBE3, dark: 0x131418)
        static let surface = adaptive(light: 0xFFFFFF, dark: 0x181A1F)
        static let surfaceRaised = adaptive(light: 0xF2EFE8, dark: 0x21242B)
        static let surfaceHover = adaptive(light: 0xE7E3DA, dark: 0x2A2E36)
        static let border = adaptive(light: 0x000000, lightAlpha: 0.09, dark: 0xFFFFFF, darkAlpha: 0.09)

        static let textPrimary = adaptive(light: 0x1F1D19, dark: 0xF2F3F5)
        static let textSecondary = adaptive(light: 0x6A655C, dark: 0xA7ACB6)
        static let textTertiary = adaptive(light: 0x9C968B, dark: 0x6E747F)

        /// Fills: primary buttons, the slider, the selected tab.
        static let accent = Color(hex: 0xF5A524)
        static let onAccent = Color(hex: 0x2B1A02)
        /// Icons and text in the accent color. Darker on light backgrounds so it stays readable.
        static let accentInk = adaptive(light: 0xA85F00, dark: 0xF2B544)
        static let accentSoft = adaptive(light: 0xFDEFD3, dark: 0x3A2E16)
        static let record = adaptive(light: 0xE5443A, dark: 0xF0483E)
        static let onRecord = Color.white
        /// Slider knobs and the trim playhead: white on any background.
        static let knob = Color.white
        static let warning = adaptive(light: 0xB25E07, dark: 0xF29B38)
        static let success = adaptive(light: 0x1E8A58, dark: 0x4CC38A)

        /// Behind video, and the teleprompter. Pure black blends into the physical notch (K4).
        static let stage = Color.black
        static let guide = Color.white.opacity(0.7)
        static let scrollTrack = Color.white.opacity(0.16)
        static let scrollThumb = Color.white.opacity(0.6)
        /// Keeps teleprompter text readable over light and dark apps (K9).
        static let textOutline = Color.black.opacity(0.95)

        /// C8
        static func prompter(_ color: PrompterColor) -> Color {
            switch color {
            case .white: Color(hex: 0xF7F8FA)
            case .yellow: Color(hex: 0xFFE066)
            case .green: Color(hex: 0x7CF0A8)
            case .cyan: Color(hex: 0x7FE3FF)
            }
        }
    }

    enum TextStyle {
        static let title = Font.system(size: 24, weight: .bold, design: .rounded)
        static let brand = Font.system(size: 15, weight: .bold, design: .rounded)
        static let sectionLabel = Font.system(size: 11, weight: .semibold)
        static let heading = Font.system(size: 15, weight: .semibold)
        static let body = Font.system(size: 13)
        static let editor = Font.system(size: 15)
        static let bodyStrong = Font.system(size: 13, weight: .medium)
        static let caption = Font.system(size: 11)
        static let timer = Font.system(size: 24, weight: .semibold, design: .rounded).monospacedDigit()
        static let roundIcon = Font.system(size: 16, weight: .semibold)
        static let countdown = Font.system(size: 72, weight: .bold, design: .rounded)

        static func prompter(size: Double) -> Font { .system(size: size, weight: .semibold) }
    }

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Corner {
        static let small: CGFloat = 6
        static let medium: CGFloat = 10
        static let large: CGFloat = 16
        static let prompter: CGFloat = 24
    }

    enum Stroke {
        static let hairline: CGFloat = 1
        static let focus: CGFloat = 2
        static let recordRing: CGFloat = 3
    }

    enum Opacity {
        static let disabled = 0.4
        static let pressed = 0.75
        static let tint = 0.16
        static let prompterOther = 0.5
        static let hoverBrightness = 0.06
        /// Fully clear windows ignore the mouse, so "clear" keeps a trace of color.
        static let prompterMinimumBackground = 0.04
        static let scrim = 0.55
        static let removedPart = 0.72
    }

    enum Shadow {
        static let color = Color.black.opacity(0.35)
        static let radius: CGFloat = 12
        static let y: CGFloat = 4
        /// The soft lift under cards in the light window.
        static let card = Color.black.opacity(0.06)
        static let cardRadius: CGFloat = 10
        static let cardY: CGFloat = 2
    }

    enum Motion {
        static let quick = Animation.easeOut(duration: 0.12)
        static let standard = Animation.easeInOut(duration: 0.22)
        static let panel = Animation.spring(duration: 0.32, bounce: 0.18)
        static let panelFade = 0.2
        static let pulse = Animation.easeInOut(duration: 0.8).repeatForever(autoreverses: true)
    }

    enum Control {
        static let height: CGFloat = 32
        static let iconSize: CGFloat = 28
        static let recordSize: CGFloat = 56
        static let recordDot: CGFloat = 40
        static let recordStop: CGFloat = 22
        static let dockRecord: CGFloat = 40
        static let dockButton: CGFloat = 34
        /// Pause, Retake and Next, beside the record button.
        static let transportButton: CGFloat = 42
        static let transportCaption: CGFloat = 52
        static let navIcon: CGFloat = 26
        static let sliderTrack: CGFloat = 4
        static let sliderKnob: CGFloat = 14
        static let statusDot: CGFloat = 7
        static let meterHeight: CGFloat = 6
        static let meterMarker: CGFloat = 2
        static let resizeGrip: CGFloat = 18
        static let colorSwatch: CGFloat = 20
        static let prompterSlider: CGFloat = 110
        static let sliderValue: CGFloat = 32
    }

    enum Layout {
        static let sidebarWidth: CGFloat = 236
        /// Room for the window buttons, since the title bar is hidden.
        static let titleBarInset: CGFloat = 38
        static let logoSize: CGFloat = 34
        static let sidebarTopicsHeight: CGFloat = 220
        static let topicCardWidth: CGFloat = 250
        static let trimSheet = CGSize(width: 820, height: 640)
        static let filmstripHeight: CGFloat = 64
        static let trimHandle: CGFloat = 14
        static let inspectorWidth: CGFloat = 300
        static let settingsWidth: CGFloat = 460
        static let emptyStateWidth: CGFloat = 420
        static let playerHeight: CGFloat = 220
        static let previewAspect: CGFloat = 16.0 / 9.0
        static let sectionsWidth: CGFloat = 220
        static let takesWidth: CGFloat = 270
        static let sheetWidth: CGFloat = 520
        static let sheetEditorHeight: CGFloat = 220
        static let sheetListHeight: CGFloat = 130
        static let playerSheet = CGSize(width: 760, height: 520)
        static let deletedListHeight: CGFloat = 130
        static let settingsHeight: CGFloat = 560
        static let shortcutFieldWidth: CGFloat = 120
        static let homeColumn: CGFloat = 620
    }

    enum Teleprompter {
        /// How far below the notch position free mode starts.
        static let freeModeDrop: CGFloat = 90
        /// The inward curve where the notch panel meets the top of the screen (K4).
        static let flare: CGFloat = 12
        /// How small the panel is when it starts to open.
        static let closedScale = CGSize(width: 0.4, height: 0.2)
        static let outlineRadius: CGFloat = 1.5
        static let controlsHeight: CGFloat = 28
        /// The strip that takes the mouse. It fits in the side margin.
        static let scrollbarWidth: CGFloat = 12
        static let scrollThumb: CGFloat = 4
        static let scrollThumbWide: CGFloat = 6
        static let scrollThumbMinimum: CGFloat = 24
    }

    enum CameraPreview {
        static let width: CGFloat = 320
        static let margin: CGFloat = 24
        static let corner: CGFloat = 18
        static let squareCorner: CGFloat = 6
        static let guideDash: [CGFloat] = [6, 4]
    }

    enum WindowSize {
        static let initial = CGSize(width: 1180, height: 760)
        static let minimum = CGSize(width: 1000, height: 640)
    }
}

extension Theme.Palette {
    /// A color with one value for light windows and one for dark ones.
    fileprivate static func adaptive(
        light: UInt32, lightAlpha: Double = 1, dark: UInt32, darkAlpha: Double = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(hex: dark, alpha: darkAlpha)
                : NSColor(hex: light, alpha: lightAlpha)
        })
    }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex, alpha: 1))
    }
}

extension NSColor {
    fileprivate convenience init(hex: UInt32, alpha: Double) {
        self.init(
            srgbRed: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            alpha: alpha
        )
    }
}
