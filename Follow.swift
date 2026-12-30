import AppKit
import SwiftUI

extension App {
    var foreground: Bool { activePID != nil }
    var inspecting: Bool { inspectUntil > Date() }
    var watching: Bool { !hidden && (foreground || inspecting || always) }

    func installTracking() {
        panel.animationBehavior = .none
        panel.collectionBehavior.insert(.transient)
        if let v = prefs.string(forKey: "anchorFraction"), !testing {
            fraction = NSPointFromString(v)
        }
        let ws = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didActivateApplicationNotification, NSWorkspace.didHideApplicationNotification,
            NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didWakeNotification,
        ] {
            ws.addObserver(self, selector: #selector(focusChanged), name: name, object: nil)
        }
        ws.addObserver(
            self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil)
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(spaceChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(
            self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification,
            object: panel)
        signals.change = { [weak self] event in
            guard let self, self.watching else { return }
            if event == kAXWindowMiniaturizedNotification {
                self.follow.suspend(recovering: true)
                self.conceal()
            }
            if event == kAXWindowDeminiaturizedNotification && !self.panel.isVisible {
                self.follow.suspend(recovering: true)
                self.lastFullProbe = 0
            }
            self.count(event)
            if event == kAXTitleChangedNotification {
                self.arm(after: 0.025)
                return
            }
            self.burst(for: 0.09)
        }
        files.signal = { [weak self] in
            self?.count("file")
            self?.scheduleData(after: 0.35)
        }
        if testing {
            win = NSScreen.main?.visibleFrame
            position()
            return
        }
        refreshFocus()
        if profile {
            let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
                guard let self else { return }
                NSLog("viewer counters %@", self.counters.description)
                self.counters = [:]
            }
            RunLoop.main.add(timer, forMode: .common)
        }
        let periodic = Timer(timeInterval: 15, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.watching || self.prefsNeedData || self.statusPanel.opened { self.scheduleData(after: 0) }
            if !self.foreground
                && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.openai.codex"
            {
                self.refreshFocus()
            }
        }
        periodic.tolerance = 2
        RunLoop.main.add(periodic, forMode: .common)
        requestData()
    }

    var prefsNeedData: Bool { prefs.integer(forKey: "barMode") != 0 }

    @objc func focusChanged(_ n: Notification) {
        guard !testing else { return }
        if n.name == NSWorkspace.didActivateApplicationNotification && statusPanel.opened
            && !statusPanel.menuTracking
        {
            statusPanel.close()
        }
        if n.name == NSWorkspace.didWakeNotification {
            quotaOpening = true
            scheduleData(after: 0.05)
        }
        count("focus")
        if n.name == NSWorkspace.didActivateApplicationNotification { inspectUntil = .distantPast }
        refreshFocus()
    }
    @objc func spaceChanged() {
        guard !testing, watching else { return }
        count("space")
        // macOS can emit this at the *end* of the animation. A second
        // unconditional orderOut here made the restored panel flash twice.
        lastFullProbe = 0
        burst(for: 0.2)
    }
    @objc func visibilityChanged() {
        guard !testing, watching, panel.isVisible else { return }
        count("occlusion")
        // Check the system presentation state without changing order in a notification.
        DispatchQueue.main.async { [weak self] in self?.burst(for: 0.12) }
    }
    func refreshFocus() {
        let wasForeground = foreground
        let front = NSWorkspace.shared.frontmostApplication
        let isHost = front?.bundleIdentifier == "com.openai.codex"
        if isHost && !wasForeground { quotaOpening = true }
        activePID = isHost ? front?.processIdentifier : nil
        if let pid = activePID { hostPID = pid }
        if hostPID == nil {
            hostPID =
                NSRunningApplication.runningApplications(withBundleIdentifier: "com.openai.codex").first?
                .processIdentifier
        }
        signals.connect(watching ? activePID : nil)
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        guard watching else {
            if !testing {
                trackingTimer?.invalidate()
                trackingTimer = nil
                stopLink()
                if win == nil || follow.needsCheck { follow.suspend(recovering: true) }
                fastUntil = 0
                pointerDrag = false
                pendingRead = false
                generation &+= 1
                files.update([])
                conceal()
            }
            return
        }
        if foreground || always || inspecting {
            monitor = NSEvent.addGlobalMonitorForEvents(matching: [
                .leftMouseDown, .leftMouseDragged, .leftMouseUp,
            ]) { [weak self] e in
                guard let self else { return }
                if e.type == .leftMouseDown {
                    // A system-hosted status button also emits a global mouse-down.
                    if self.statusPanel.isStatusClick(e) { return }
                    self.collapseOutside()
                }
                guard self.foreground else { return }
                self.count("mouse")
                switch e.type {
                case .leftMouseDragged:
                    self.pointerDrag = true
                    self.burst(for: 0.11)
                case .leftMouseUp:
                    let wasDragging = self.pointerDrag
                    self.pointerDrag = false
                    self.burst(for: wasDragging ? 0.15 : 0.09)
                    self.scheduleData(after: 0.09)
                default:
                    // The system may own the mouse-up after a traffic-light click.
                    // Arm a short observation window; a click alone never hides the panel.
                    if let rect = self.win {
                        let mouse = NSEvent.mouseLocation
                        if CGRect(x: rect.minX, y: rect.maxY - 40, width: 94, height: 40).contains(mouse) {
                            self.controlWatchUntil = ProcessInfo.processInfo.systemUptime + 0.85
                            self.burst(for: 0.85)
                            return
                        }
                    }
                    self.burst(for: 0.08)
                }
            }
        }
        let resume = foreground && !wasForeground && win != nil
        if resume {
            lastFullProbe = 0
            // Dock activation can precede the first changing window frame.
            if !panel.isVisible
                && !NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSEvent.mouseLocation) })
            {
                follow.suspend(recovering: true)
            }
        }
        sample(resuming: resume)
        scheduleData(after: 0.045)
    }

    // One coalesced wakeup per frame during movement. No geometry polling in background.
    func burst(for seconds: Double) {
        guard !testing, watching else { return }
        let now = ProcessInfo.processInfo.systemUptime
        fastUntil = max(fastUntil, now + seconds)
        if displayLink == nil { arm(after: 0.001) }
    }
    func startLink() {
        guard displayLink == nil, let screen = panel.screen ?? NSScreen.main else { return }
        let link = screen.displayLink(target: self, selector: #selector(frameTick))
        let hz = Float(screen.maximumFramesPerSecond)
        if hz >= 60 {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: hz, preferred: hz)
        }
        displayLink = link
        link.add(to: .main, forMode: .common)
    }
    func stopLink() {
        displayLink?.invalidate()
        displayLink = nil
    }
    @objc func frameTick() {
        if !watching {
            stopLink()
            return
        }
        sample()
    }
    func arm(after delay: Double) {
        guard watching, !testing else { return }
        if let timer = trackingTimer, timer.isValid && timer.fireDate.timeIntervalSinceNow <= delay + 0.001 {
            return
        }
        trackingTimer?.invalidate()
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.sample() }
        timer.tolerance = delay > 0.25 ? 0.06 : 0.001
        trackingTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func sample(resuming: Bool = false) {
        guard watching, !testing else { return }
        trackingTimer?.invalidate()
        trackingTimer = nil
        let now = ProcessInfo.processInfo.systemUptime
        count("probe")
        let snapshot: DesktopSample
        if now - lastFullProbe < 0.10, now - lastChange < 0.085,
            !blocked, let id = targetID, let pid = activePID, let rect = win,
            let t = DesktopSample.movingTarget(id: id, pid: pid, last: rect, title: lastTitle)
        {
            snapshot = DesktopSample(target: t)
        } else {
            lastFullProbe = now
            snapshot = DesktopSample.read(pid: hostPID)
        }
        defer {
            let interval: Double
            if fastUntil > now && !snapshot.overview && now - lastChange < 0.080 {
                startLink()
                if displayLink == nil { arm(after: 1.0 / 60) }
            } else {
                stopLink()
                if snapshot.overview {
                    interval = 0.064
                } else if follow.needsCheck {
                    interval = 0.020
                } else if fastUntil > now {
                    interval = 0.022
                } else if !foreground {
                    interval = 1.5
                } else if snapshot.target == nil {
                    interval = 0.31
                } else {
                    interval = 0.28
                }
                arm(after: interval)
            }
        }
        if panel.tracking { return }
        if !snapshot.overview
            && ((!foreground && (always || inspecting)) || (snapshot.target == nil && inspecting))
        {
            blocked = false
            position()
            return
        }
        if let target = snapshot.target, let rect = win, now < controlWatchUntil, !pointerDrag,
            !snapshot.overview, !blocked, target.id == targetID, target.frame.maxY < rect.maxY - 1
        {
            follow.suspend(recovering: true)
            controlWatchUntil = 0
            conceal()
        }
        if snapshot.target == nil { controlWatchUntil = 0 }
        if resuming { follow.resumed(snapshot) }
        let action = follow.observe(snapshot, now: now, dragging: pointerDrag && now < fastUntil)
        guard action == .show, let target = snapshot.target else {
            if action == .wait { fastUntil = max(fastUntil, now + 0.12) }
            if snapshot.overview || snapshot.target == nil { fastUntil = 0 }
            conceal()
            return
        }
        let changed = target.id != targetID || target.title != lastTitle
        if changed {
            targetID = target.id
            lastTitle = target.title
            generation &+= 1
            scheduleData(after: 0.012)
        }
        if target.frame != win || !panel.isVisible || changed {
            count("change")
            if win != nil && target.frame != win {
                lastChange = now
                fastUntil = max(fastUntil, now + 0.115)
            }
            blocked = false
            win = target.frame
            if let point, fraction == nil && !didCheckLegacyPoint {
                position()
                remember(point)
            }
            position()
        }
    }
    func conceal() {
        panel.cancelPendingClick()
        blocked = true
        revealID &+= 1
        if panel.isVisible { panel.orderOut(nil) }
        surface.settle()
        surface.clearVisibilityAnimation()
        panel.ignoresMouseEvents = false
    }
    func defaultAnchorPoint() -> CGPoint? {
        let rect = win ?? NSScreen.main?.visibleFrame ?? .zero
        let screen = NSScreen.screens.max { a, b in
            func area(_ s: NSScreen) -> CGFloat {
                let r = s.visibleFrame.intersection(rect)
                return r.width * r.height
            }
            return area(a) < area(b)
        }
        guard let bounds = screen?.visibleFrame else { return nil }
        let use = rect.intersection(bounds)
        return CGPoint(
            x: use.isEmpty ? bounds.maxX - 16 + glassPad : use.maxX - 16 + glassPad,
            y: use.isEmpty ? bounds.maxY - 12 + glassPad : use.maxY - 60 + glassPad)
    }
    func remember(_ end: CGPoint) {
        // Magnetic snap: releasing near the default top-right anchor reattaches cleanly.
        if let home = defaultAnchorPoint(), hypot(end.x - home.x, end.y - home.y) <= 28 {
            restoreAnchor()
            return
        }
        let wasDetached = model.detached
        let oldWidth = panel.frame.width
        var targetEnd = end
        if !wasDetached && !model.isStatusPanel {
            model.detached = true
            layoutSize = nil
            host.layoutSubtreeIfNeeded()
            let newWidth = ceil(host.fittingSize.width)
            // Keep the strip's left edge steady under the pointer as the trailing ↗ button appears.
            if model.compact && newWidth > oldWidth {
                targetEnd.x += newWidth - oldWidth
            }
        }
        let w = layoutSize?.width ?? ceil(host.fittingSize.width)
        let h = layoutSize?.height ?? ceil(host.fittingSize.height)
        point = targetEnd
        didCheckLegacyPoint = true
        if !testing { prefs.set(NSStringFromPoint(targetEnd), forKey: "position") }
        if let rect = win, rect.width > w + 12, rect.height > h + 12,
            rect.intersects(CGRect(x: targetEnd.x - w, y: targetEnd.y - h, width: w, height: h))
        {
            let f = CGPoint(
                x: (targetEnd.x - rect.minX - w) / (rect.width - w),
                y: (rect.maxY - targetEnd.y) / (rect.height - h))
            fraction = f
            if !testing { prefs.set(NSStringFromPoint(f), forKey: "anchorFraction") }
        } else {
            fraction = nil
            if !testing { prefs.removeObject(forKey: "anchorFraction") }
        }
        if !wasDetached && model.detached { position() }
    }

    func position(outgoing: CGImage? = nil, returning: Bool = false) {
        guard !panel.tracking else { return }
        guard testing || watching else {
            conceal()
            return
        }
        if !testing && blocked { return }
        let rect = win ?? NSScreen.main?.visibleFrame ?? .zero
        let screen =
            (fraction == nil ? point : nil).flatMap { p in NSScreen.screens.first { $0.frame.contains(p) } }
            ?? NSScreen.screens.max { a, b in
                func area(_ s: NSScreen) -> CGFloat {
                    let r = s.visibleFrame.intersection(rect)
                    return r.width * r.height
                }
                return area(a) < area(b)
            }
        guard let bounds = screen?.visibleFrame else { return }
        let use = rect.intersection(bounds)
        let fit = layoutSize ?? host.fittingSize
        let size = CGSize(width: ceil(fit.width), height: ceil(fit.height))
        guard size.width > 50, size.height > 10 else { return }
        layoutSize = size
        var anchor =
            point.flatMap { p in NSScreen.screens.contains(where: { $0.frame.contains(p) }) ? p : nil }
            ?? CGPoint(
                x: use.isEmpty ? bounds.maxX - 16 + glassPad : use.maxX - 16 + glassPad,
                y: use.isEmpty ? bounds.maxY - 12 + glassPad : use.maxY - 60 + glassPad)
        if let p = fraction {
            anchor.x = rect.minX + size.width + max(0, rect.width - size.width) * p.x
            anchor.y = rect.maxY - max(0, rect.height - size.height) * p.y
        }
        let frame = CGRect(
            x: max(bounds.minX, min(bounds.maxX - size.width, anchor.x - size.width)).rounded(),
            y: max(bounds.minY, min(bounds.maxY - size.height, anchor.y - size.height)).rounded(),
            width: ceil(size.width), height: ceil(size.height))
        surface.place(frame, outgoing: outgoing, returning: returning)
        blocked = false
        if !panel.isVisible {
            count("show")
            revealID &+= 1
            panel.ignoresMouseEvents = false
            surface.layoutSubtreeIfNeeded()
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            surface.reveal()
            panel.orderFrontRegardless()
        }
    }
    func scheduleData(after delay: Double) {
        guard !testing else { return }
        let due = Date().addingTimeInterval(delay)
        if let old = readTimer, old.isValid && old.fireDate <= due { return }
        readTimer?.invalidate()
        let timer = Timer(fire: due, interval: 0, repeats: false) { [weak self] _ in self?.requestData() }
        readTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    // Called on the main thread after each local read. Disk reads and CLI work never block one another.
    func withAccountLimits(_ local: Report) -> Report {
        var report = local
        let now = Date()
        let visible = watching || statusPanel.opened || prefs.integer(forKey: "barMode") >= 2
        if automaticQuotas && !testing {
            report.limits = quotaSync.merged(with: local.limits)
            if visible || quotaManual {
                let begin = quotaSync.begin(report.limits, now: now, opening: quotaOpening, manual: quotaManual)
                quotaOpening = false
                quotaManual = false
                if begin {
                    DispatchQueue.global(qos: .utility).async { [weak self] in
                        let values = CodexLimits.read(at: now)
                        DispatchQueue.main.async { [weak self] in
                            guard let self, self.automaticQuotas, self.quotaSync.started == now else { return }
                            self.quotaSync.finish(values, now: Date())
                            self.scheduleData(after: 0)
                        }
                    }
                }
            }
            if quotaSync.started != nil {
                report.quotaState = .syncing
            } else if quotaSync.needsFallback(report.limits, now: now) {
                report.quotaState = .fallback
            }
        }
        let next = report.limits.values.map(\.reset).filter { $0 > now }.min()
        if quotaResetTimer?.isValid != true || quotaResetTimer?.fireDate != next {
            quotaResetTimer?.invalidate()
            quotaResetTimer = nil
            if let next {
                let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
                    self?.scheduleData(after: 0)
                }
                quotaResetTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
        }
        return report
    }
    func requestData() {
        guard !testing else { return }
        if busy {
            pendingRead = true
            return
        }
        busy = true
        pendingRead = false
        count("read")
        let version = generation
        let key = pin
        let title = lastTitle
        worker.async { [self] in
            let local = autoreleasepool { reader.load(pin: key, title: title) }
            DispatchQueue.main.async { [self] in
                busy = false
                defer { if pendingRead { requestData() } }
                guard version == generation, key == pin else { return }
                let report = withAccountLimits(local)
                let shouldTick =
                    (model.report.limits.values.contains { $0.reset > lastDraw && $0.reset <= Date() })
                    || (panel.isVisible && !model.compact && Date().timeIntervalSince(lastDraw) > 30)
                if model.report != report || shouldTick {
                    count("render")
                    lastDraw = Date()
                    model.report = report
                    if statusPanel.opened { statusPanel.sync() }
                    barText()
                }
                if watching {
                    var paths = report.chats.prefix(3).map { $0.path }
                    if let c = report.chat { paths.append(c.path) }
                    paths.append(home.appendingPathComponent("session_index.jsonl").path)
                    files.update(paths)
                }
            }
        }
    }
}
