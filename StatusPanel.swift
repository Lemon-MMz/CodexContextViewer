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
    // The hosting view and its glass stay together inside one unflipped layer.
    private let surface = NSView()
    private var originX: CGFloat = 0
    private static let transitionKey = "viewer.menu"
    static let seed: CGFloat = 0.075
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
        if selection.superview !== b { b.addSubview(selection) }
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
        originX = min(rect.width, max(0, anchor.midX - rect.minX))
        if window.frame != rect { window.setFrame(rect, display: false) }
        window.ignoresMouseEvents = false
        content.layoutSubtreeIfNeeded()
        content.displayIfNeeded()
        transition(opening: true, fresh: !reversing)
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
    func close(animated: Bool = true) {
        guard opened else { return }
        opened = false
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

    // The panel keeps its proportions until the last part of the journey.
    // Round and shorten just the glass near the item, without stretching text.
    static func outline(in bounds: CGRect, scale: CGFloat) -> CGPath {
        let t = min(1, max(0, (scale - seed) / (0.43 - seed)))
        let fold = 1 - t * t * (3 - 2 * t)
        let height = bounds.height * (1 - 0.66 * fold)
        let rect = CGRect(x: bounds.minX, y: bounds.maxY - height, width: bounds.width, height: height)
        let radius = 16 + (min(height, bounds.width) * 0.49 - 16) * fold
        return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    private func animateOutline(on layer: CALayer, from: CGFloat, to: CGFloat, along scale: CABasicAnimation) {
        let mask = CAShapeLayer()
        mask.frame = layer.bounds
        let shape = CAKeyframeAnimation(keyPath: "path")
        shape.values = (0...24).map { i in
            Self.outline(in: mask.bounds, scale: from + (to - from) * CGFloat(i) / 24)
        }
        mask.path = Self.outline(in: mask.bounds, scale: to)
        shape.duration = scale.duration
        shape.timingFunction = scale.timingFunction
        layer.mask = mask
        mask.add(shape, forKey: Self.transitionKey)
    }

    private func transition(opening: Bool, fresh: Bool = false, animated: Bool = true) {
        let ticket = epoch
        let layer = surface.layer
        let live = fresh ? nil : layer?.presentation()
        let fromScale = fresh ? Self.seed : live?.transform.m11 ?? (opening ? Self.seed : 1)
        let toScale: CGFloat = opening ? 1 : Self.seed
        let distance = abs(toScale - fromScale) / (1 - Self.seed)
        let duration = (opening ? 0.34 : 0.275) * sqrt(distance)
        let moving = animated && !Motion.reduced && distance > 0.002 && layer != nil
        let finish = { [weak self] in
            guard let self, self.epoch == ticket else { return }
            self.epoch &+= 1
            self.surface.layer?.mask = nil
            guard !opening else { return }
            self.selection.removeFromSuperview()
            self.window.alphaValue = 0
            self.window.orderOut(nil)
            self.surface.layer?.removeAnimation(forKey: Self.transitionKey)
            self.window.ignoresMouseEvents = false
        }

        // Fade the readings before they turn into a tiny, illegible copy.
        let reveal = Animation.timingCurve(0.30, 0, 0.30, 1, duration: duration * 0.43)
        let hide = Animation.timingCurve(0.52, 0, 0.76, 1, duration: duration * 0.54)
        withAnimation(moving ? (opening ? reveal : hide) : nil) {
            viewModel.menuContentVisible = opening
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.mask = nil
        layer?.removeAnimation(forKey: Self.transitionKey)
        if fresh { window.alphaValue = 0 }
        if moving, let layer {
            let pivot = CGPoint(x: originX - layer.position.x, y: surface.bounds.height - layer.position.y)
            let scale = CABasicAnimation(keyPath: "transform")
            scale.fromValue = NSValue(caTransform3D: Self.transform(scale: fromScale, pivot: pivot))
            scale.toValue = NSValue(caTransform3D: Self.transform(scale: toScale, pivot: pivot))
            scale.duration = duration
            scale.timingFunction = opening
                ? CAMediaTimingFunction(controlPoints: 0.19, 0.51, 0.23, 1)
                : CAMediaTimingFunction(controlPoints: 0.26, 0.10, 0.32, 1)
            // Hold the final scale until AppKit has ordered the window out.
            scale.fillMode = .forwards
            scale.isRemovedOnCompletion = opening
            animateOutline(on: layer, from: fromScale, to: toScale, along: scale)
            layer.add(scale, forKey: Self.transitionKey)
        }
        if fresh {
            window.orderFrontRegardless()
            window.invalidateShadow()
        }
        CATransaction.commit()
        // The system shadow and the Liquid Glass backdrop are window-server
        // effects. Fading only the SwiftUI layer can leave their outline behind.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = moving ? duration : 0
            context.timingFunction = opening
                ? CAMediaTimingFunction(controlPoints: 0.05, 1, 0.22, 1)
                : CAMediaTimingFunction(controlPoints: 0.52, 0, 0.72, 0.94)
            window.animator().alphaValue = opening ? 1 : 0
            selection.animator().alphaValue = opening ? 1 : 0
        } completionHandler: {
            finish()
        }
        // A nested AppKit animation group can delay its completion callback even
        // after alpha reaches zero. Bound the lifetime of the transparent panel.
        if !opening {
            if moving {
                DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.035, execute: finish)
            } else {
                finish()
            }
        }
    }
}
