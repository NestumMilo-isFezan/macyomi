import AppKit
import SwiftUI

/// A borderless panel that drops down from the status item, like a menu but
/// with custom content. It closes on Escape, on a click outside, or when
/// another app comes forward.
@MainActor
final class StatusPanel: NSPanel {
    private let hostingView: NSHostingView<AnyView>
    private var clickMonitor: Any?
    /// Top-left point the panel hangs from, in screen coordinates.
    private var anchor: NSPoint = .zero
    var onClose: (() -> Void)?

    init(content: some View) {
        let relay = ResizeRelay()
        hostingView = NSHostingView(rootView: AnyView(
            content
                // Take the full ideal height whatever height the window
                // proposes, so a taller or shorter panel is measured below
                // instead of being squeezed or padded to the old size.
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { geometry in
                    Color.clear.preference(key: ContentSizeKey.self, value: geometry.size)
                })
                .onPreferenceChange(ContentSizeKey.self) { size in relay.fire(size) }
        ))
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 400),
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        isReleasedWhenClosed = false
        isFloatingPanel = true
        level = .popUpMenu
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        isMovable = false
        hidesOnDeactivate = false
        collectionBehavior = [.transient, .ignoresCycle, .moveToActiveSpace]

        let background = NSVisualEffectView()
        background.material = .menu
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.cornerCurve = .continuous
        background.layer?.masksToBounds = true
        background.layer?.borderWidth = 1
        background.layer?.borderColor = NSColor.white.withAlphaComponent(0.12).cgColor

        background.addSubview(hostingView)
        contentView = background

        // Follow the SwiftUI content's size (an error row can appear),
        // keeping the top edge in place.
        relay.action = { [weak self] _ in self?.refit() }
    }

    override var canBecomeKey: Bool { true }

    /// Shows the panel under a status item button.
    func show(below button: NSStatusBarButton) {
        guard let buttonWindow = button.window, let screen = buttonWindow.screen else { return }
        let buttonFrame = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
        let size = hostingView.fittingSize
        let x = min(max(buttonFrame.minX, screen.visibleFrame.minX + 6),
                    screen.visibleFrame.maxX - size.width - 6)
        anchor = NSPoint(x: x, y: buttonFrame.minY - 5)
        hostingView.frame = NSRect(origin: .zero, size: size)
        setFrame(NSRect(x: anchor.x, y: anchor.y - size.height,
                        width: size.width, height: size.height), display: true)
        makeKeyAndOrderFront(nil)
        refit()

        clickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    /// Measures the content again after SwiftUI has applied a model change:
    /// once on the next turn of the run loop, and once more a moment later
    /// for changes that settle in two steps.
    func refit() {
        DispatchQueue.main.async { [weak self] in self?.fitToContent() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.fitToContent() }
    }

    private func fitToContent() {
        guard isVisible else { return }
        hostingView.layoutSubtreeIfNeeded()
        let size = hostingView.fittingSize
        guard size.height > 0, size != frame.size else { return }
        hostingView.frame = NSRect(origin: .zero, size: size)
        setFrame(NSRect(x: anchor.x, y: anchor.y - size.height,
                        width: size.width, height: size.height), display: true)
        invalidateShadow()
    }

    override func cancelOperation(_ sender: Any?) { close() }

    override func resignKey() {
        super.resignKey()
        close()
    }

    override func close() {
        guard isVisible else { return }
        if let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
        orderOut(nil)
        onClose?()
    }
}

private struct ContentSizeKey: PreferenceKey {
    static let defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}

/// Lets the SwiftUI content call back into the panel, which doesn't exist yet
/// when the content is built.
@MainActor
private final class ResizeRelay {
    var action: ((CGSize) -> Void)?
    nonisolated func fire(_ size: CGSize) {
        MainActor.assumeIsolated { action?(size) }
    }
}
