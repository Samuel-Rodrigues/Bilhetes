import AppKit

/// Current screens, in the form `ScreenPlacement` works with.
enum Screens {
    static var visibleFrames: [CGRect] {
        NSScreen.screens.map(\.visibleFrame)
    }

    static var fallback: CGRect {
        NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// Visible frame of the screen `rect` overlaps most (the main screen if none).
    static func visibleFrame(for rect: CGRect) -> CGRect {
        ScreenPlacement.screen(for: rect, visibleFrames: visibleFrames, fallback: fallback)
    }

    static func fitted(_ rect: CGRect) -> CGRect {
        ScreenPlacement.fitted(rect, visibleFrames: visibleFrames, fallback: fallback)
    }
}
