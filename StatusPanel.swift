import AppKit
import SwiftUI

#if compiler(>=6.4)
@available(macOS 27.0, *)
extension App: NSStatusItemExpandedInterfaceDelegate {
    func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
        statusPanel.open()
        if !statusPanel.opened { session.cancel() }
    }

    func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
        statusPanel.close(animated: animated)
    }
}
#endif

/// A separate, pre-laid-out panel keeps the HUD's anchor and visibility independent.
final class StatusPanel {
    let window = NSPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
        backing: .buffered, defer: false)
    let viewModel = Model()
    lazy var content = NSHostingView(rootView: Viewer(model: viewModel))
    // The hosting view and its glass stay together inside one unflipped layer.
    private let surface = NSView()
    private var originX: CGFloat = 0
    private static let transitionKey = "viewer.menu"
    // Only the glass reaches the 28-point capsule at the status item.
    static let seed: CGFloat = 0.08
    static let openTime: TimeInterval = 0.38
    static let closeTime: TimeInterval = 0.34
    private var cleanup: DispatchWorkItem?
    private var local: Any?
    private var global: Any?
    private var epoch = 0
    private(set) var opened = false
    var menuTracking = false
    private weak var owner: App?

    // AppKit owns the highlight for the entire expanded interface session.
    // Older systems and direct button actions use the standard button highlight.
    private var usesSystemSession: Bool {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) { return owner?.bar.expandedInterfaceDelegate != nil }
        #endif
        return false
    }

    func withBarMenu(_ showMenu: () -> Void) {
        close(animated: false)
        let button = owner?.bar.button
        button?.highlight(true)
        defer { button?.highlight(false) }
        showMenu()
    }

    func prepare(_ app: App) {
        owner = app
        #if compiler(>=6.4)
        if #available(macOS 27.0, *), !app.testing {
            app.bar.expandedInterfaceDelegate = app
        }
        #endif
        viewModel.compact = false
        viewModel.isStatusPanel = true
        viewModel.menuContentVisible = false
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
        let container = NSView()
        container.wantsLayer = true
        surface.wantsLayer = true
        window.contentView = container
        sync()
        window.setContentSize(content.fittingSize)
        surface.frame = container.bounds
        surface.autoresizingMask = [.width, .height]
        container.addSubview(surface)
        content.frame = surface.bounds
        content.autoresizingMask = [.width, .height]
        surface.addSubview(content)
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        local = NSEvent.addLocalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown,
        ]) { [weak self] event in
            guard let self, !self.menuTracking, let app = self.owner else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 && self.opened {
                    self.close(animated: false)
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
    // click before forwarding it to the status button.
    func isStatusClick(_ event: NSEvent) -> Bool {
        guard let button = owner?.bar.button, let host = button.window else { return false }
        if event.window === host { return true }
        let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        return host.convertToScreen(button.convert(button.bounds, to: nil)).contains(point)
    }

    @objc private func spaceChanged() { close(animated: false) }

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
        if opened { close() } else { open() }
    }

    fileprivate func open() {
        guard !opened, let app = owner, let b = app.bar.button, let w = b.window,
            let screen = w.screen ?? NSScreen.main
        else { return }
        epoch &+= 1
        let reversing = window.isVisible
        opened = true
        if !usesSystemSession { b.highlight(true) }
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
        // Changing the item width during a reversal must not move the material
        // out from under the pointer. Do a fresh placement only on a new open.
        if !reversing {
            let rect = Self.placement(anchor: anchor, screen: display.visibleFrame, size: content.fittingSize)
            originX = min(rect.width, max(0, anchor.midX - rect.minX))
            if window.frame != rect { window.setFrame(rect, display: false) }
        }
        window.ignoresMouseEvents = false
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        transition(opening: true, fresh: !reversing)
        // Synthetic tests exercise outside dismissal with a local window.
        // Real desktop clicks must not race their scripted open/close sequence.
        guard !app.testing else { return }
        let openedAt = ProcessInfo.processInfo.systemUptime
        global = NSEvent.addGlobalMonitorForEvents(matching: [
            .leftMouseDown, .rightMouseDown, .otherMouseDown,
        ]) { [weak self] event in
            guard let self, !self.menuTracking, event.timestamp >= openedAt else { return }
            if self.isStatusClick(event) {
                // The menu bar host can consume a second press without a button action.
                #if compiler(>=6.4)
                if #available(macOS 27.0, *), event.type == .leftMouseDown {
                    self.owner?.bar.expandedInterfaceSession?.cancel()
                }
                #endif
                return
            }
            self.close()
        }
        app.quotaOpening = true
        app.scheduleData(after: 0.02)
    }
    func close(animated: Bool = true) {
        guard opened else { return }
        opened = false
        if usesSystemSession {
            #if compiler(>=6.4)
            if #available(macOS 27.0, *) { owner?.bar.expandedInterfaceSession?.cancel() }
            #endif
        } else {
            owner?.bar.button?.highlight(false)
        }
        owner?.bar.button?.setAccessibilityExpanded(false)
        epoch &+= 1
        if let global {
            NSEvent.removeMonitor(global)
            self.global = nil
        }
        window.ignoresMouseEvents = true
        transition(opening: false, animated: animated)
    }

    // Expand out of the menu item, even when the panel is clamped to a screen edge.
    // Scaling the complete surface avoids resizing text or laying out glass on each frame.
    static func transform(scale: CGFloat, pivot: CGPoint) -> CATransform3D {
        var t = CATransform3DMakeScale(scale, scale, 1)
        t.m41 = pivot.x * (1 - scale)
        t.m42 = pivot.y * (1 - scale)
        return t
    }

    // The content has its full bounds until the readings fade. The glass
    // then folds toward the top edge without stretching the text.
    static func outline(in bounds: CGRect, expanded: Bool) -> CGPath {
        let height = expanded ? bounds.height : min(bounds.height, bounds.width * 0.54)
        let rect = CGRect(x: bounds.minX, y: bounds.maxY - height, width: bounds.width, height: height)
        let radius: CGFloat = expanded ? 22 : height * 0.49
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func animate(_ layer: CALayer, key: String, from: Any, to: Any,
                         duration: TimeInterval, timing: CAMediaTimingFunction, delay: TimeInterval = 0) {
        let motion = CABasicAnimation(keyPath: key)
        motion.fromValue = from
        motion.toValue = to
        if delay > 0 { motion.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay }
        motion.duration = duration
        motion.timingFunction = timing
        // Keep the rendered endpoints until the window has finished fading.
        motion.fillMode = .both
        motion.isRemovedOnCompletion = false
        layer.add(motion, forKey: Self.transitionKey)
    }

    private func finishTransition(ticket: Int) {
        guard ticket == epoch else { return }
        epoch &+= 1
        cleanup?.cancel()
        cleanup = nil
        if !opened {
            window.alphaValue = 0
            window.orderOut(nil)
            viewModel.menuContentVisible = false
            window.ignoresMouseEvents = false
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        surface.layer?.mask = nil
        surface.layer?.removeAnimation(forKey: Self.transitionKey)
        CATransaction.commit()
    }

    private func transition(opening: Bool, fresh: Bool = false, animated: Bool = true) {
        cleanup?.cancel()
        cleanup = nil
        let ticket = epoch
        let layer = surface.layer
        let bounds = surface.bounds
        // Sample both presentation layers before replacing either animation.
        // A second click can arrive even before the first frame has committed.
        let active = fresh ? nil : layer?.mask as? CAShapeLayer
        let currentScale = active == nil ? nil : layer?.presentation()?.transform.m11
        let notYetVisible = !opening && active != nil && window.alphaValue == 0
        let from = notYetVisible ? Self.seed : (currentScale ?? (opening ? Self.seed : 1))
        let to: CGFloat = opening ? 1 : Self.seed
        let fraction = abs(to - from) / (1 - Self.seed)
        let reduced = Motion.reduced
        let moving = animated && !reduced && fraction > 0.002 && layer != nil
        let duration = (opening ? Self.openTime : Self.closeTime) * sqrt(min(1, fraction))
        let fadeTime = moving ? duration : (reduced && animated ? 0.125 : 0)
        let finish = { [weak self] in self?.finishTransition(ticket: ticket) }

        // A shared trigger-anchored reveal keeps the type legible. The exit
        // fades the readings early, leaving only glass near the button.
        let reveal = Animation.easeInOut(duration: duration * 0.62)
        let hide = Animation.easeInOut(duration: duration * 0.52)
        withAnimation(moving ? (opening ? reveal : hide) : nil) {
            viewModel.menuContentVisible = opening || (reduced && animated)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if fresh { window.alphaValue = 0 }
        if moving, let layer {
            let pivot = CGPoint(x: originX - layer.position.x, y: bounds.maxY - layer.position.y)
            let contour = active ?? CAShapeLayer()
            let startPath = contour.presentation()?.path ?? contour.path ?? Self.outline(in: bounds, expanded: !opening)
            let endPath = Self.outline(in: bounds, expanded: opening)
            let timing = opening ? Motion.unfold : Motion.fold
            contour.frame = bounds
            contour.path = startPath
            if active == nil { layer.mask = contour }
            // Don't clip the title during dismissal. If we reverse near the
            // item the fold has already started, so continue it immediately.
            let delay = opening ? 0 : duration * 0.40 * max(0, (from - 0.4) / 0.6)
            animate(contour, key: "path", from: startPath, to: endPath,
                    duration: opening ? duration * 0.34 : duration - delay,
                    timing: Motion.blend, delay: delay)
            animate(layer, key: "transform",
                    from: NSValue(caTransform3D: Self.transform(scale: from, pivot: pivot)),
                    to: NSValue(caTransform3D: Self.transform(scale: to, pivot: pivot)),
                    duration: duration, timing: timing)
        }
        if fresh {
            window.orderFrontRegardless()
            window.invalidateShadow()
        }
        CATransaction.commit()

        // Fade at the window level so the native shadow never trails the material.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = fadeTime
            context.timingFunction = opening ? Motion.unfold : Motion.blend
            window.animator().alphaValue = opening ? 1 : 0
        } completionHandler: {
            finish()
        }
        // The completion callback can wait on an enclosing AppKit transaction.
        if fadeTime == 0 {
            finish()
        } else if ticket == epoch {
            let task = DispatchWorkItem { finish() }
            cleanup = task
            DispatchQueue.main.asyncAfter(deadline: .now() + fadeTime + 0.035, execute: task)
        }
    }
}
