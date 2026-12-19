import AppKit
import QuartzCore
import SwiftUI

/// All shapes live in a single panel. Only a user-initiated change of shape
/// starts a transition. Tracking and system window animations bypass it.
enum Motion {
    static var reduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            || CommandLine.arguments.contains("--reduce-motion")
    }
    static let resize: TimeInterval = 0.21
    static let open: TimeInterval = 0.26
    static let reveal: TimeInterval = 0.15
    static let dismiss: TimeInterval = 0.12
    static let chart: TimeInterval = 0.18
    static let ease = CAMediaTimingFunction(controlPoints: 0.2, 0.72, 0.18, 1)
    static func animate(
        _ layer: CALayer, key: String, from: Any, to: Any, duration: TimeInterval,
        delay: TimeInterval = 0, spring: Bool = false
    ) {
        let a: CABasicAnimation
        if spring {
            let s = CASpringAnimation(keyPath: key)
            let omega = 9.5 / duration
            s.mass = 1
            s.stiffness = omega * omega
            s.damping = 2 * omega
            s.initialVelocity = 0
            a = s
        } else {
            a = CABasicAnimation(keyPath: key)
            a.timingFunction = ease
        }
        a.fromValue = from
        a.toValue = to
        a.duration = duration
        if delay > 0 {
            a.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
            a.fillMode = .backwards
        }
        layer.add(a, forKey: "viewer." + key)
    }
}

/// The live SwiftUI view is laid out only once, at its final size. A moving
/// rounded mask reveals it without stretching type or resizing the window on
/// every display refresh. Only the outgoing view's own pixels are kept, in RAM.
final class PanelSurface: NSView {
    let host: NSHostingView<Viewer>
    // Keep one live glass layer beneath both content states. The animation
    // mask clips the glass too, but the fading snapshots never include it.
    private let backing = NSHostingView(rootView: GlassBackground())
    private var cover: CALayer?
    private var finalFrame: CGRect?
    private var completion: DispatchWorkItem?
    var transitioning: Bool { finalFrame != nil }
    private var returnLink: CADisplayLink?
    private var flight: (from: CGPoint, to: CGPoint, start: TimeInterval)?

    // Only deliberate "restore anchor" moves glide. Direct manipulation and
    // ordinary following always use the actual pointer / host position.
    func stopReturn() {
        returnLink?.invalidate()
        returnLink = nil
        flight = nil
    }

    @objc private func stepReturn(_ link: CADisplayLink) {
        guard let f = flight, let w = window, w.isVisible else {
            stopReturn()
            return
        }
        let t = min(1, max(0, (link.targetTimestamp - f.start) / Motion.resize))
        if t >= 1 {
            stopReturn()
            w.setFrameOrigin(f.to)
            return
        }
        let u = 9.5 * t
        let p = 1 - (1 + u) * exp(-u)
        let point = CGPoint(x: f.from.x + (f.to.x - f.from.x) * p, y: f.from.y + (f.to.y - f.from.y) * p)
        w.setFrameOrigin(point)
    }

    init(_ host: NSHostingView<Viewer>) {
        self.host = host
        super.init(frame: .zero)
        wantsLayer = true
        backing.sizingOptions = []
        backing.frame = bounds
        backing.autoresizingMask = [.width, .height]
        addSubview(backing)
        host.wantsLayer = true
        host.autoresizingMask = []
        host.sizingOptions = [.intrinsicContentSize]
        addSubview(host)
    }

    required init?(coder: NSCoder) { fatalError("programmatic view") }

    func clearVisibilityAnimation() {
        guard let base = layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.removeAnimation(forKey: "viewer.opacity")
        base.opacity = 1
        CATransaction.commit()
    }

    func reveal() {
        clearVisibilityAnimation()
        guard !Motion.reduced, let base = layer else { return }
        // Keep the backing store transparent through the initial compositor commit.
        Motion.animate(base, key: "opacity", from: 0, to: 1, duration: Motion.reveal, delay: 0.018)
    }

    func dismiss() {
        guard let base = layer else { return }
        let start = base.presentation()?.opacity ?? 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        base.opacity = 0
        Motion.animate(base, key: "opacity", from: start, to: 0, duration: Motion.dismiss)
        CATransaction.commit()
    }

    func snapshot() -> CGImage? {
        guard !Motion.reduced, let w = window, w.isVisible, !host.bounds.isEmpty,
            let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)
        else { return nil }
        host.cacheDisplay(in: host.bounds, to: rep)
        return rep.cgImage
    }

    func settle() {
        stopReturn()
        guard let target = finalFrame else { return }
        completion?.cancel()
        completion = nil
        finalFrame = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.mask = nil
        cover?.removeFromSuperlayer()
        cover = nil
        host.layer?.removeAnimation(forKey: "viewer.opacity")
        host.layer?.removeAnimation(forKey: "viewer.transform.translation.y")
        window?.setFrame(target, display: false)
        host.frame = CGRect(origin: .zero, size: target.size)
        backing.frame = bounds
        window?.invalidateShadow()
        CATransaction.commit()
    }

    func place(_ target: CGRect, outgoing: CGImage? = nil, returning: Bool = false) {
        guard let w = window else { return }
        if let flight {
            if flight.to == target.origin && w.frame.size == target.size && outgoing == nil { return }
            stopReturn()
        }
        if let end = finalFrame {
            if target == end { return }
            settle()
        }
        let old = w.frame
        if returning && !Motion.reduced && w.isVisible && old.origin != target.origin,
            let screen = w.screen, screen.frame.contains(target)
        {
            var startOrigin = old.origin
            if old.size != target.size {
                w.setFrame(CGRect(origin: startOrigin, size: target.size), display: false)
                w.invalidateShadow()
                let local = CGRect(origin: .zero, size: target.size)
                if host.frame != local { host.frame = local }
                if backing.frame != local { backing.frame = local }
                startOrigin = w.frame.origin
            }
            let link = screen.displayLink(target: self, selector: #selector(stepReturn(_:)))
            flight = (startOrigin, target.origin, CACurrentMediaTime())
            returnLink = link
            link.add(to: .main, forMode: .common)
            return
        }
        guard let image = outgoing, !Motion.reduced, w.isVisible, let base = layer, let content = host.layer
        else {
            if w.frame.size != target.size {
                w.setFrame(target, display: false)
                w.invalidateShadow()
            } else if w.frame.origin != target.origin {
                w.setFrameOrigin(target.origin)
            }
            let local = CGRect(origin: .zero, size: target.size)
            if host.frame != local { host.frame = local }
            if backing.frame != local { backing.frame = local }
            return
        }
        let union = old.union(target)
        let start = old.offsetBy(dx: -union.minX, dy: -union.minY)
        let end = target.offsetBy(dx: -union.minX, dy: -union.minY)
        let tall = abs(start.height - end.height) > 50
        let duration = tall ? Motion.open : Motion.resize
        finalFrame = target
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        w.setFrame(union, display: false)
        host.frame = end
        host.layoutSubtreeIfNeeded()
        backing.frame = bounds
        backing.layoutSubtreeIfNeeded()
        let mask = CALayer()
        mask.backgroundColor = NSColor.black.cgColor
        mask.cornerRadius = 19
        mask.cornerCurve = .continuous
        mask.frame = end
        base.mask = mask
        let before = CALayer()
        before.frame = start
        before.contents = image
        before.contentsScale = w.backingScaleFactor
        before.opacity = 0
        before.zPosition = 1
        base.addSublayer(before)
        cover = before
        Motion.animate(
            mask, key: "bounds", from: CGRect(origin: .zero, size: start.size),
            to: mask.bounds, duration: duration, spring: true)
        Motion.animate(
            mask, key: "position", from: CGPoint(x: start.midX, y: start.midY),
            to: mask.position, duration: duration, spring: true)
        Motion.animate(before, key: "opacity", from: 1, to: 0, duration: duration * 0.39)
        Motion.animate(
            content, key: "opacity", from: 0, to: 1, duration: duration * 0.70, delay: duration * 0.25)
        if tall {
            Motion.animate(
                content, key: "transform.translation.y", from: end.height > start.height ? 8 : -4,
                to: 0, duration: duration)
        }
        CATransaction.commit()
        let task = DispatchWorkItem { [weak self, weak before] in
            guard let self, let before, self.cover === before else { return }
            self.settle()
        }
        completion = task
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: task)
    }
}
