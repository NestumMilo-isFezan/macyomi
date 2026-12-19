import AppKit
import Observation

/// Entry point. A plain AppKit status item opens a custom panel (StatusPanel
/// with PanelView), in the style of a menu bar dashboard rather than a menu.
@main
@MainActor
enum MacyomiMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
        _ = delegate
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = ServerModel()
    private var statusItem: NSStatusItem!
    private var panel: StatusPanel!
    /// When the panel last closed. A click on the icon that closes the panel
    /// (by taking focus) must not open it again right away.
    private var lastClose = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePanel)
        statusItem.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])

        panel = StatusPanel(content: PanelView(model: model) { [weak self] in
            self?.panel.close()
        })
        panel.onClose = { [weak self] in
            self?.statusItem.button?.highlight(false)
            self?.lastClose = Date()
        }

        observeModel()
        observeLayout()
    }

    @objc private func togglePanel() {
        if panel.isVisible {
            panel.close()
            return
        }
        guard Date().timeIntervalSince(lastClose) > 0.25, let button = statusItem.button else { return }
        Task { await model.refresh() }
        panel.show(below: button)
        button.highlight(true)
    }

    /// Resizes the panel whenever something that adds or removes rows changes.
    private func observeLayout() {
        withObservationTracking {
            _ = model.lanAccess
            _ = model.networkAddress
            _ = model.lanQRCode
            _ = model.showFirewallHint
            _ = model.lastError
            _ = model.isOn
            _ = model.isBusy
            _ = model.tunnelEnabled
            _ = model.tunnelHasToken
            _ = model.tunnelHostname
            _ = model.tunnelStatus
            _ = model.tunnelQuickURL
            _ = model.tunnelQRCode
            _ = model.shareChoice
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.panel.refit()
                self?.observeLayout()
            }
        }
    }

    /// Redraws the icon whenever the dot or status changes.
    private func observeModel() {
        withObservationTracking {
            statusItem.button?.image = MenuBarIcon.image(dot: model.dot)
            statusItem.button?.setAccessibilityLabel("Macyomi: \(model.statusLine)")
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeModel() }
        }
    }
}

/// Book glyph with a colored status dot. The image isn't a template, so the
/// dot keeps its color; the glyph is drawn in the menu bar's text color.
enum MenuBarIcon {
    static func image(dot: Dot) -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
                .applying(.init(paletteColors: [.labelColor]))
            if let book = NSImage(systemSymbolName: "book.closed.fill", accessibilityDescription: nil)?
                .withSymbolConfiguration(config) {
                let b = book.size
                book.draw(in: NSRect(x: 0, y: (rect.height - b.height) / 2, width: b.width, height: b.height))
            }
            let d: CGFloat = 8
            let dotRect = NSRect(x: rect.width - d, y: 1, width: d, height: d)
            // Clear a ring around the dot so it reads on top of the glyph.
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: dotRect.insetBy(dx: -1.5, dy: -1.5)).fill()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            dot.color.setFill()
            NSBezierPath(ovalIn: dotRect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
