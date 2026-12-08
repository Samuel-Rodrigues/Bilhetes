import AppKit

/// Current screens, in the form `ScreenPlacement` works with.
enum Screens {
    static var visibleFrames: [CGRect] {
        NSScreen.screens.map(\.visibleFrame)
    }

    /// Visible frame of the screen with the menu bar (where the bubbles line up).
    static var primary: CGRect {
        NSScreen.screens.first?.visibleFrame ?? fallback
    }

    static var fallback: CGRect {
        NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
    }

    /// Visible frame of the screen `point` is on (the pointer's screen), or the main screen.
    static func visibleFrame(containing point: CGPoint) -> CGRect {
        NSScreen.screens.first { NSMouseInRect(point, $0.frame, false) }?.visibleFrame ?? primary
    }

    /// Visible frame of the screen `rect` overlaps most (the main screen if none).
    static func visibleFrame(for rect: CGRect) -> CGRect {
        ScreenPlacement.screen(for: rect, visibleFrames: visibleFrames, fallback: fallback)
    }

}
