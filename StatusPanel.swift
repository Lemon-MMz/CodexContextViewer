import AppKit
import SwiftUI

// Status items hosted by the system clear their pressed appearance on mouse-up.
// Draw the persistent selection without intercepting the button's events.
private final class StatusSelection: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {
        let rect = bounds.insetBy(dx: 0.5, dy: max(1, (bounds.height - 24) / 2))
        let contrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        NSColor.labelColor.withAlphaComponent(contrast ? 0.18 : 0.10).setFill()
        NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2).fill()
    }
}

/// A separate, pre-laid-out panel keeps the HUD's anchor and visibility independent.
final class StatusPanel {
    let window = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    let viewModel = Model()
    lazy var content = NSHostingView(rootView: Viewer(model: viewModel))
    private let selection = StatusSelection()
    var hasSelection: Bool { selection.superview != nil }
    private var local: Any?
    private var global: Any?
    private var epoch = 0
    private(set) var opened = false
    var menuTracking = false
    private weak var owner: App?

    func prepare(_ app: App) {
        owner = app
        viewModel.compact = false
        viewModel.isStatusPanel = true
        viewModel.layout = app.model.layout
        viewModel.selectLayout = app.model.selectLayout
        viewModel.toggle = { [weak self] in self?.close() }
        viewModel.hide = viewModel.toggle
        viewModel.options = { [weak app] in app?.menu(false) }
        viewModel.pick = { [weak app] in app?.menu(true) }
        viewModel.chart = UsageMode(rawValue: prefs.string(forKey: "statusChart") ?? "") ?? app.model.chart
        viewModel.selectChart = { [weak self] mode in
            guard let self else { return }
            withAnimation(Motion.reduced ? nil : .smooth(duration: Motion.chart)) {
                self.viewModel.chart = mode
            }
            if self.owner?.testing == false { prefs.set(mode.rawValue, forKey: "statusChart") }
        }
        window.level = .popUpMenu
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        window.hidesOnDeactivate = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.title = "Codex Usage · Menu"
        content.wantsLayer = true
        window.contentView = content
        sync()
        window.setContentSize(content.fittingSize)
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        local = NSEvent.addLocalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown,
        ]) { [weak self] event in
            guard let self, !self.menuTracking, let app = self.owner else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 && self.opened {
                    self.close()
                    return nil
                }
                return event
            }
            if event.window === self.window || self.isStatusClick(event) { return event }
            if event.window === app.panel { return event }
            self.close()
            app.collapseOutside()
            return event
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil)
    }
    // A system-hosted menu bar can report the same press as an outside
    // click before forwarding it to the status button. Only the button toggles.
    func isStatusClick(_ event: NSEvent) -> Bool {
        guard let button = owner?.bar.button, let host = button.window else { return false }
        if event.window === host { return true }
        let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        return host.convertToScreen(button.convert(button.bounds, to: nil)).contains(point)
    }

    @objc private func spaceChanged() { close() }

    func sync() {
        guard let app = owner else { return }
        viewModel.report = app.model.report
        window.appearance = app.panel.appearance
    }
    static func placement(anchor: CGRect, screen: CGRect, size: CGSize) -> CGRect {
        let x = max(screen.minX + 6, min(screen.maxX - size.width - 6, anchor.midX - size.width / 2))
        let y = min(screen.maxY, anchor.minY) - size.height - 5
        return CGRect(origin: CGPoint(x: x.rounded(), y: max(screen.minY + 4, y.rounded())), size: size)
    }
    func toggle() {
        if opened {
            close()
            return
        }
        guard let app = owner, let b = app.bar.button, let w = b.window,
            let screen = w.screen ?? NSScreen.main
        else { return }
        epoch &+= 1
        let reversing = window.isVisible
        opened = true
        selection.frame = b.bounds
        selection.autoresizingMask = [.width, .height]
        b.addSubview(selection)
        b.setAccessibilityExpanded(true)
        sync()
        var anchor = w.convertToScreen(b.convert(b.bounds, to: nil))
        var display = screen
        // Hidden-item menu bar utilities can temporarily host the button off-screen.
        if !screen.frame.intersects(anchor) || !w.isVisible {
            let cursor = NSEvent.mouseLocation
            if let pointerScreen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) {
                display = pointerScreen
                anchor = CGRect(x: cursor.x, y: pointerScreen.visibleFrame.maxY, width: 1, height: 1)
            }
        }
        let rect = Self.placement(anchor: anchor, screen: display.visibleFrame, size: content.fittingSize)
        window.setFrame(rect, display: false)
        window.ignoresMouseEvents = false
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        let layer = content.layer
        let opacity = reversing ? layer?.presentation()?.opacity ?? 0 : 0
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.alphaValue = 1
        layer?.removeAnimation(forKey: "viewer.opacity")
        if let layer, !Motion.reduced {
            Motion.animate(layer, key: "opacity", from: opacity, to: 1, duration: 0.11)
            if !reversing {
                Motion.animate(layer, key: "transform.translation.y", from: 5, to: 0, duration: 0.14)
            }
        }
        if !reversing {
            window.orderFrontRegardless()
            window.invalidateShadow()
        }
        CATransaction.commit()
        // Synthetic tests exercise outside dismissal with a local window.
        // Real desktop clicks must not race their scripted open/close sequence.
        guard !app.testing else { return }
        global = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) { [weak self] event in
            guard let self, !self.menuTracking, !self.isStatusClick(event) else { return }
            self.close()
        }
        app.scheduleData(after: 0.02)
    }
    func close() {
        guard opened else { return }
        opened = false
        selection.removeFromSuperview()
        owner?.bar.button?.setAccessibilityExpanded(false)
        epoch &+= 1
        if let global {
            NSEvent.removeMonitor(global)
            self.global = nil
        }
        window.ignoresMouseEvents = true
        let ticket = epoch
        let finish = { [weak self] in
            guard let self, self.epoch == ticket else { return }
            self.window.orderOut(nil)
            self.window.ignoresMouseEvents = false
        }
        guard !Motion.reduced, let layer = content.layer else {
            finish()
            return
        }
        let opacity = layer.presentation()?.opacity ?? layer.opacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock(finish)
        // Persist the final opacity even if the main queue is busy at completion.
        content.alphaValue = 0
        Motion.animate(layer, key: "opacity", from: opacity, to: 0, duration: 0.10)
        CATransaction.commit()
    }
}
