import AppKit

/// A small glass balloon beside the single bubble, the first time the group folds by itself,
/// saying what happened and how to bring it back or keep it open. Shown once per Mac
/// (`UserDefaults` `didShowAutoRetractHint`); it takes no clicks and goes away by itself.
final class RetractHintPanel: NSPanel {
    static let shownKey = "didShowAutoRetractHint"
    private static let width: CGFloat = 250
    private static let padding: CGFloat = 12
    private static let visibleFor: Duration = .seconds(7)

    private let face = GlassFaceView()
    private var hideTask: Task<Void, Never>?

    private static let title = NSAttributedString(string: "O Bilhetes se recolheu", attributes: [
        .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
        .foregroundColor: NSColor.labelColor,
    ])
    private static let message = NSAttributedString(
        string: "Passe o mouse na bolinha para abrir de novo. Para deixá-lo sempre aberto, fixe com o alfinete.",
        attributes: [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
    )

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        face.drawer = { bounds in
            let radius: CGFloat = 14
            Glass.fillLightBase(NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius))
            let inner = bounds.insetBy(dx: Self.padding, dy: Self.padding)
            let titleHeight = ceil(Self.title.size().height)
            Self.title.draw(in: CGRect(x: inner.minX, y: inner.maxY - titleHeight, width: inner.width, height: titleHeight))
            Self.message.draw(
                with: CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height - titleHeight - 3),
                options: [.usesLineFragmentOrigin]
            )
        }
        contentView = Glass.host(face, cornerRadius: 14)
    }

    private static var height: CGFloat {
        let inner = width - 2 * padding
        let messageHeight = ceil(message.boundingRect(
            with: CGSize(width: inner, height: 400),
            options: [.usesLineFragmentOrigin]
        ).height)
        return ceil(title.size().height) + 3 + messageHeight + 2 * padding
    }

    /// Shows the balloon beside `bubble`, toward the middle of its screen, unless it was
    /// already shown on this Mac.
    func showOnce(beside bubble: CGRect, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: Self.shownKey) else { return }
        defaults.set(true, forKey: Self.shownKey)
        hideTask?.cancel()
        // After the group has flown into the bubble.
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(GatherEffect.duration + 0.1))
            guard !Task.isCancelled else { return }
            self?.appear(beside: bubble)
        }
    }

    private func appear(beside bubble: CGRect) {
        let screen = Screens.visibleFrame(for: bubble)
        let size = CGSize(width: Self.width, height: Self.height)
        let onRight = bubble.midX < screen.midX
        var origin = CGPoint(
            x: onRight ? bubble.maxX + 10 : bubble.minX - 10 - size.width,
            y: bubble.midY - size.height / 2
        )
        origin.x = min(max(origin.x, screen.minX + 4), screen.maxX - size.width - 4)
        origin.y = min(max(origin.y, screen.minY + 4), screen.maxY - size.height - 4)
        setFrame(CGRect(origin: origin, size: size), display: true)
        contentView?.frame = CGRect(origin: .zero, size: size)
        face.frame = contentView?.bounds ?? .zero
        face.needsDisplay = true
        alphaValue = 0
        orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            animator().alphaValue = 1
        }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: Self.visibleFor)
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    /// Fades the balloon out (also when the group opens again).
    func dismiss() {
        hideTask?.cancel()
        hideTask = nil
        guard isVisible else { return }
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.2
            animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            Task { @MainActor in self?.orderOut(nil) }
        })
    }
}
