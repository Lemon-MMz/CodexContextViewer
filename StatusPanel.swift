import AppKit
import SwiftUI

/// A separate, pre-laid-out panel keeps the HUD's anchor and visibility independent.
final class StatusPanel {
    let window = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    let viewModel = Model()
    lazy var content = NSHostingView(rootView: Viewer(model: viewModel))
    private var local: Any?
    private var global: Any?
    private var epoch = 0
    private(set) var opened = false
    private(set) var suppressesOverlay = false
    var menuTracking = false
    private weak var owner: App?

    func prepare(_ app: App) {
        owner = app
        viewModel.compact = false
        viewModel.isStatusPanel = true
        viewModel.toggle = { [weak self] in self?.close() }
        viewModel.hide = viewModel.toggle
        viewModel.options = { [weak app] in app?.menu(false) }
        viewModel.pick = { [weak app] in app?.menu(true) }
        viewModel.changeLength = { [weak self, weak app] in
            self?.close()
            app?.switchLength()
        }
        viewModel.selectChart = { [weak app, weak self] mode in
            app?.model.selectChart(mode)
            self?.sync()
        }
        viewModel.selectGroup = { [weak app, weak self] group in
            app?.chooseGroup(group)
            self?.sync()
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
            if self.opened { self.close() } else if event.window !== app.panel { app.collapseOutside() }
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
        viewModel.shortGroup = app.model.shortGroup
        viewModel.chart = app.model.chart
        window.appearance = app.panel.appearance
    }
    static func placement(anchor: CGRect, screen: CGRect, size: CGSize) -> CGRect {
        let x = max(screen.minX + 6, min(screen.maxX - size.width - 6, anchor.midX - size.width / 2))
        let y = min(screen.maxY, anchor.minY) - size.height - 5
        return CGRect(origin: CGPoint(x: x.rounded(), y: max(screen.minY + 4, y.rounded())), size: size)
    }
    func toggle() {
        if opened {
            close(fromIcon: true)
            return
        }
        guard let app = owner, let b = app.bar.button, let w = b.window,
            let screen = w.screen ?? NSScreen.main
        else { return }
        epoch &+= 1
        let reversing = window.isVisible
        suppressesOverlay = true
        opened = true
        sync()
        app.panel.cancelPendingClick()
        if app.panel.isVisible { app.conceal() }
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
        if !reversing { window.orderFrontRegardless() }
        CATransaction.commit()
        global = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) { [weak self] event in
            guard let self, !self.menuTracking, !self.isStatusClick(event) else { return }
            self.close()
        }
        app.scheduleData(after: 0.02)
    }
    func close(fromIcon: Bool = false) {
        guard opened else { return }
        opened = false
        epoch &+= 1
        if let global {
            NSEvent.removeMonitor(global)
            self.global = nil
        }
        window.ignoresMouseEvents = true
        let ticket = epoch
        let restore = { [weak self] in
            guard let self, self.epoch == ticket else { return }
            self.suppressesOverlay = false
            if self.owner?.testing == false { self.owner?.refreshFocus() }
        }
        let finish = { [weak self] in
            guard let self, self.epoch == ticket else { return }
            self.window.orderOut(nil)
            self.window.ignoresMouseEvents = false
            // Keep the HUD out of the gap between successive icon presses.
            // Reopening invalidates this callback without delaying the button.
            if fromIcon {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: restore)
            } else {
                restore()
            }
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
