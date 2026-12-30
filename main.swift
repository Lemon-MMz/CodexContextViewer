import AppKit
import ServiceManagement
import SwiftUI

let prefs = UserDefaults.standard
class FloatPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    var prepareForInput: () -> Void = {}
    var didMovePanel: ((CGPoint) -> Void)?
    var canDoubleClickReattach: (CGPoint) -> Bool = { _ in false }
    var reattach: () -> Void = {}
    private var lastReattachTap: (time: TimeInterval, location: CGPoint)?
    private var secondPress = false
    var collapseTitle: () -> Void = {}
    private var pendingTitle: DispatchWorkItem?
    private var doubleInterval: TimeInterval { max(NSEvent.doubleClickInterval, 0.35) }

    // Only a detached title has a competing double-click. The normal path
    // (including the chevron, strip, and accessibility actions) stays immediate.
    private func scheduleTitleClick(_ timestamp: TimeInterval) {
        let action = DispatchWorkItem { [weak self] in
            guard let self, self.lastReattachTap?.time == timestamp, !self.tracking else { return }
            self.pendingTitle = nil
            self.collapseTitle()
        }
        pendingTitle = action
        DispatchQueue.main.asyncAfter(deadline: .now() + doubleInterval, execute: action)
    }

    func cancelPendingClick() {
        pendingTitle?.cancel()
        pendingTitle = nil
        lastReattachTap = nil
        secondPress = false
    }

    private func deliverClick(_ down: NSEvent, _ up: NSEvent) {
        // Keep mouse-up available to AppKit controls that track synchronously.
        NSApp.postEvent(up, atStart: true)
        super.sendEvent(down)
    }

    private var press: NSEvent?
    private var start = CGPoint.zero
    private var original = CGPoint.zero
    private var moving = false
    var tracking: Bool { press != nil }

    // Hold the press until a drag is distinguishable from a click. A button
    // never sees a mouse-down when the user moves the panel over it.
    // The title and non-button body accept double-clicks only when detached.
    // A second press always cancels any outstanding single-click action.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .leftMouseDown || event.type == .rightMouseDown {
            prepareForInput()
        }
        switch event.type {
        case .leftMouseDown:
            pendingTitle?.cancel()
            pendingTitle = nil
            let location = convertPoint(toScreen: event.locationInWindow)
            let eligible = canDoubleClickReattach(event.locationInWindow)
            let interval = doubleInterval
            let isDouble =
                eligible
                && (lastReattachTap.map { first in
                    let dt = event.timestamp - first.time
                    let distance = hypot(location.x - first.location.x, location.y - first.location.y)
                    return dt >= 0 && dt <= interval && (event.clickCount >= 2 || distance <= 10)
                } ?? false)
            if !eligible || isDouble { lastReattachTap = nil }
            press = nil
            guard !event.modifierFlags.contains(.control) else { break }
            secondPress = isDouble
            press = event
            start = location
            original = frame.origin
            moving = false
            return
        case .leftMouseDragged:
            guard press != nil else { break }
            let cursor = convertPoint(toScreen: event.locationInWindow)
            let dx = cursor.x - start.x
            let dy = cursor.y - start.y
            if !moving && hypot(dx, dy) < 4 { return }
            moving = true
            lastReattachTap = nil
            var next = CGPoint(x: original.x + dx, y: original.y + dy)
            if let area = (NSScreen.screens.first { $0.frame.contains(cursor) } ?? screen)?.visibleFrame {
                next.x = max(area.minX, min(area.maxX - frame.width, next.x))
                next.y = max(area.minY, min(area.maxY - frame.height, next.y))
            }
            setFrameOrigin(next)
            return
        case .leftMouseUp:
            guard let down = press else { break }
            press = nil
            if moving {
                moving = false
                secondPress = false
                lastReattachTap = nil
                didMovePanel?(CGPoint(x: frame.maxX, y: frame.maxY))
            } else if secondPress {
                secondPress = false
                lastReattachTap = nil
                if canDoubleClickReattach(event.locationInWindow) { reattach() }
            } else {
                if canDoubleClickReattach(event.locationInWindow) {
                    lastReattachTap = (event.timestamp, start)
                    // Never queue this first mouse-up in SwiftUI. A second press
                    // may reattach or start a drag before SwiftUI consumes it.
                    let fromTop = frame.height - event.locationInWindow.y - glassPad
                    if (7...42).contains(fromTop) {
                        scheduleTitleClick(event.timestamp)
                        return
                    }
                } else {
                    lastReattachTap = nil
                }
                deliverClick(down, event)
            }
            return
        case .rightMouseDown, .otherMouseDown:
            cancelPendingClick()
        default: break
        }
        super.sendEvent(event)
    }
}
final class App: NSObject, NSApplicationDelegate {
    let model = Model(), reader = Reader()
    let bar = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let panel = FloatPanel(
        contentRect: NSRect(x: 0, y: 0, width: 380, height: 38),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    // Window tests drive hover explicitly, independent of the desktop pointer.
    lazy var surface = PanelSurface(NSHostingView(rootView: Viewer(model: model, tracksPointer: !testing)))
    var host: NSHostingView<Viewer> { surface.host }
    var revealID = 0
    var pin = prefs.string(forKey: "pin") ?? ""
    var hidden = prefs.bool(forKey: "hidden"), always = prefs.bool(forKey: "always")
    let statusPanel = StatusPanel()
    let signals = WindowSignals(), files = ChangeWatch()
    let worker = DispatchQueue(label: "context.viewer.reader", qos: .utility)
    var activePID: pid_t?, hostPID: pid_t?, targetID: Int?, lastTitle: String?
    var didCheckLegacyPoint = false
    var win: CGRect?, point: CGPoint?, fraction: CGPoint?, layoutSize: CGSize?
    var busy = false, pendingRead = false, generation = 0, lastDraw = Date.distantPast
    var quotaSync = QuotaSync()
    var quotaOpening = true, quotaManual = false
    var quotaResetTimer: Timer?
    var automaticQuotas: Bool { prefs.bool(forKey: "automaticQuotas") }
    var counters = [String: Int]()
    let profile = ProcessInfo.processInfo.arguments.contains("--profile")
    func count(_ name: String) { if profile { counters[name, default: 0] += 1 } }
    var blocked = false, pointerDrag = false, follow = FollowState()
    var trackingTimer: Timer?, readTimer: Timer?, monitor: Any?
    var displayLink: CADisplayLink?
    var fastUntil = 0.0, lastFullProbe = 0.0, lastChange = 0.0
    var controlWatchUntil = 0.0
    var inspectUntil = Date.distantPast
    var testing = CommandLine.arguments.contains("--window-test")
    func applicationDidFinishLaunching(_ note: Notification) {
        bar.button?.target = self
        bar.button?.action = #selector(status)
        bar.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.title = L("Codex 用量", "Codex Usage")
        model.compact = !prefs.bool(forKey: "expanded")
        if !testing {
            model.shortened = prefs.bool(forKey: "shortStrip")
            model.shortGroup = ShortGroup(rawValue: prefs.string(forKey: "shortGroup") ?? "") ?? .session
            model.chart = UsageMode(rawValue: prefs.string(forKey: "usageChart") ?? "") ?? .fresh
        }
        model.layout = .saved(in: prefs)
        model.selectLayout = { [weak self] in self?.chooseLayout($0) }
        model.changeLength = { [weak self] in self?.switchLength() }
        model.selectGroup = { [weak self] in self?.chooseGroup($0) }
        model.selectChart = { [weak self] mode in
            guard let self else { return }
            withAnimation(Motion.reduced ? nil : .smooth(duration: Motion.chart)) {
                self.model.chart = mode
            }
            if !self.testing { prefs.set(mode.rawValue, forKey: "usageChart") }
        }
        model.toggle = { [weak self] in self?.toggle() }
        panel.collapseTitle = { [weak self] in
            guard let self, !self.model.compact, !self.hidden else { return }
            self.toggle()
        }
        model.options = { [weak self] in self?.menu(false) }
        model.pick = { [weak self] in self?.menu(true) }
        model.hide = { [weak self] in self?.setHide(true) }
        model.reattach = { [weak self] in self?.restoreAnchor() }
        panel.isMovableByWindowBackground = false
        panel.didMovePanel = { [weak self] end in
            guard let self else { return }
            self.remember(end)
        }
        panel.canDoubleClickReattach = { [weak self] pt in
            guard let self else { return false }
            return self.canDoubleClickReattach(at: pt)
        }
        panel.reattach = { [weak self] in self?.restoreAnchor() }
        panel.prepareForInput = { [weak self] in self?.surface.settle() }
        panel.contentView = surface
        if let value = prefs.string(forKey: "position") { point = NSPointFromString(value) }
        model.detached = !model.isStatusPanel && (point != nil || fraction != nil)
        if CommandLine.arguments.contains("--status-test") {
            testing = true
            model.report = demoReport()
            appearance()
            barText()
            statusPanel.prepare(self)
            Task { @MainActor in await self.testStatus() }
            return
        }
        if testing {
            model.report = demoReport()
            model.compact = true
            always = true
            hidden = false
            point = nil
            fraction = nil
            model.detached = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
                Task { @MainActor in
                    print("compact", panel.isVisible, panel.frame, model.report.mode)
                    testDrag()
                    await testReattach()
                    testClick(CGPoint(x: 108 + glassPad, y: 18 + glassPad))
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    position()
                    print("expanded", panel.frame)
                    let ok = panel.frame.height > 400 && panel.frame.width >= 343 + glassPad * 2
                    precondition(!model.compact && ok)
                    testDrag()
                    await testReattach()
                    testClick(CGPoint(x: 291 + glassPad, y: panel.frame.height - 25 - glassPad))
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    position()
                    print("return", panel.frame)
                    precondition(ok && panel.frame.height < 44 + glassPad * 2)
                    await self.testShortStrip()
                }
            }
        }
        appearance()
        barText()
        if !testing {
            statusPanel.prepare(self)
            // Realize both SwiftUI trees while hidden, before the first user click.
            _ = host.fittingSize
        }
        installTracking()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCard()
        return true
    }

    func appearance() {
        let val = prefs.integer(forKey: "theme")
        panel.appearance = val == 0 ? nil : NSAppearance(named: val == 1 ? .aqua : .darkAqua)
    }
    func barText() {
        guard let b = bar.button else { return }
        let r = model.report
        let context = pct(r.current?.occupancy)
        let cache = pct(r.current?.rate)
        let h = pct(r.limits[300]?.remaining)
        let w = pct(r.limits[10080]?.remaining)
        let modes = [
            "", " " + context, " 5h " + h + L("  周 ", "  7d ") + w,
            " " + context + "  ⚡" + cache + "  5h " + h + L("  周 ", "  7d ") + w,
        ]
        b.image = NSImage(
            systemSymbolName: "waveform.path.ecg", accessibilityDescription: L("Codex 用量", "Codex Usage"))
        b.imagePosition = .imageLeading
        b.title = modes[min(3, max(0, prefs.integer(forKey: "barMode")))]
        b.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        b.toolTip = nil
    }
    func canDoubleClickReattach(at pt: CGPoint) -> Bool {
        guard !model.compact, point != nil || fraction != nil else { return false }
        let h = panel.frame.height
        let w = panel.frame.width
        let x = pt.x - glassPad
        let innerW = w - glassPad * 2
        let fromTop = h - pt.y - glassPad
        guard x >= 0, x <= innerW, fromTop >= 0, fromTop <= h - glassPad * 2 else { return false }
        // Header row: exclude left 4-dot grip and right circular action buttons (↗, ..., ^, ×).
        if fromTop <= 42 {
            return x >= 44 && x <= innerW - 134
        }
        // Session picker capsule row.
        if fromTop > 42 && fromTop <= 84 { return false }
        // Chart mode tabs row (Fresh / Total / 7 days).
        if (PanelLayout.chartTop...(PanelLayout.chartTop + 42)).contains(fromTop) { return false }
        // All other module areas (KPI squircles, quotas, chart bars, footer) have no click action.
        return true
    }
    func restoreAnchor() {
        panel.cancelPendingClick()
        surface.settle()
        point = nil
        fraction = nil
        didCheckLegacyPoint = true
        if model.detached {
            model.detached = false
            layoutSize = nil
            host.layoutSubtreeIfNeeded()
        }
        if !testing {
            prefs.removeObject(forKey: "position")
            prefs.removeObject(forKey: "anchorFraction")
            if foreground {
                lastFullProbe = 0
                sample()
            }
        }
        position(returning: !testing)
    }
    func setHide(_ flag: Bool) {
        if !flag && panel.ignoresMouseEvents {
            revealID &+= 1
            panel.ignoresMouseEvents = false
            surface.reveal()
        }
        hidden = flag
        if !testing { prefs.set(flag, forKey: "hidden") }
        if flag && panel.isVisible && !Motion.reduced {
            surface.settle()
            panel.cancelPendingClick()
            revealID &+= 1
            let token = revealID
            panel.ignoresMouseEvents = true
            surface.dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + Motion.dismiss) { [weak self] in
                guard let self, self.hidden, token == self.revealID else { return }
                self.refreshFocus()
            }
        } else {
            refreshFocus()
        }
    }

    func switchLength() {
        changeShape {
            model.shortened = !model.shortVisible
            model.compact = true
        }
    }
    func chooseGroup(_ group: ShortGroup) {
        guard model.shortGroup != group else { return }
        if model.shortVisible {
            changeShape { model.shortGroup = group }
        } else {
            model.shortGroup = group
        }
        if !testing { prefs.set(group.rawValue, forKey: "shortGroup") }
    }
    func toggle() {
        changeShape { model.compact.toggle() }
    }
    func changeShape(_ update: () -> Void) {
        panel.cancelPendingClick()
        surface.settle()
        let wasCard = !model.compact
        let before = wasCard ? nil : surface.snapshot()
        update()
        if !testing {
            prefs.set(model.shortened, forKey: "shortStrip")
            prefs.set(!model.compact, forKey: "expanded")
        }
        if model.compact {
            inspectUntil = .distantPast
            if !testing && !foreground && !always {
                refreshFocus()
                layoutSize = nil
                return
            }
        }
        layoutSize = nil
        if wasCard && model.compact { surface.stageCardExit() }
        // Resolve the new content and its containing panel in the same display
        // transaction. Deferring to a later run loop exposes a wrong-sized frame.
        host.layoutSubtreeIfNeeded()
        position(outgoing: before)
        if !surface.transitioning { surface.discardCard() }
        if !testing { scheduleData(after: 0.02) }
    }
    func showCard() {
        inspectUntil = foreground && panel.isVisible ? .distantPast : .distantFuture
        if hidden || !panel.isVisible {
            if model.compact {
                model.compact = false
                layoutSize = nil
                if !testing { prefs.set(true, forKey: "expanded") }
            }
            host.layoutSubtreeIfNeeded()
            setHide(false)
            position()
        } else if model.compact {
            toggle()
        }
    }
    func collapseOutside() {
        guard !testing, !statusPanel.menuTracking, panel.isVisible, !model.compact,
            !panel.tracking
        else { return }
        toggle()
    }
    @objc func status() {
        if NSApp.currentEvent?.type == .rightMouseDown {
            statusPanel.withBarMenu { menu(false, fromBar: true) }
        } else {
            statusPanel.toggle()
        }
    }
    func chooseLayout(_ layout: PanelLayout) {
        guard model.layout != layout else { return }
        // Both designs have identical outer geometry. Never move or reopen a window here.
        withAnimation(Motion.reduced ? nil : .easeInOut(duration: 0.18)) {
            model.layout = layout
            statusPanel.viewModel.layout = layout
        }
        if !testing { prefs.set(layout.rawValue, forKey: "panelLayout") }
    }

    func menu(_ sessions: Bool, fromBar: Bool = false) {
        panel.cancelPendingClick()
        statusPanel.menuTracking = true
        defer {
            statusPanel.menuTracking = false
            if statusPanel.opened { statusPanel.sync() }
        }
        let m = NSMenu()
        func add(_ title: String, _ id: String, _ on: Bool = false) {
            let i = m.addItem(withTitle: title, action: #selector(act(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = id
            i.state = on ? .on : .off
        }
        if sessions {
            add(L("自动跟随 Codex 会话", "Follow active Codex session"), "auto", pin.isEmpty)
            m.addItem(.separator())
            for c in model.report.chats {
                add(String(c.title.prefix(34)) + "  ·  " + String(c.id.prefix(8)), "pin:" + c.id, pin == c.id)
            }
        } else {
            add(hidden ? L("显示悬浮窗", "Show overlay") : L("隐藏悬浮窗", "Hide overlay"), "hide")
            add(model.compact ? L("展开面板", "Expand panel") : L("收起为状态条", "Collapse to strip"), "toggle")
            let layouts = NSMenu()
            m.addItem(withTitle: PanelLayout.menuTitle, action: nil, keyEquivalent: "").submenu = layouts
            for layout in PanelLayout.allCases {
                let item = layouts.addItem(withTitle: layout.title, action: #selector(act(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = layout
                item.state = model.layout == layout ? .on : .off
            }
            add(model.lengthAction, "length")
            let halves = NSMenu()
            let root = m.addItem(withTitle: L("短条保留", "Short strip shows"), action: nil, keyEquivalent: "")
            root.submenu = halves
            for group in ShortGroup.allCases {
                let item = halves.addItem(
                    withTitle: group.title, action: #selector(act(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = "half." + group.rawValue
                item.state = model.shortGroup == group ? .on : .off
            }
            add(L("切换或锁定会话…", "Choose or pin a session…"), "pick")
            add(L("通过 Codex 联网同步额度", "Sync limits online via Codex"), "quota.auto", automaticQuotas)
            if automaticQuotas {
                add(L("立即刷新额度", "Refresh limits now"), "quota.refresh")
                m.items.last?.isEnabled = quotaSync.started == nil
            }
            add(L("在其他应用上方也显示", "Show over other apps"), "always", always)
            add(L("恢复贴靠窗口", "Reattach to window"), "reset")
            m.addItem(.separator())
            m.addItem(withTitle: L("菜单栏显示", "Menu bar"), action: nil, keyEquivalent: "")
            for (n, k) in [
                L("仅图标", "Icon only"), L("上下文占用", "Context used"), L("两项剩余额度", "Remaining limits"),
                L("全部四项", "All four metrics"),
            ].enumerated() {
                add(k, "bar" + String(n), prefs.integer(forKey: "barMode") == n)
            }
            m.addItem(.separator())
            for (n, k) in [L("跟随系统外观", "Match system appearance"), L("浅色", "Light"), L("深色", "Dark")]
                .enumerated()
            {
                add(k, "theme" + String(n), prefs.integer(forKey: "theme") == n)
            }
            m.addItem(.separator())
            add(L("登录时启动", "Open at login"), "login", SMAppService.mainApp.status == .enabled)
            add(L("退出 Codex 用量", "Quit Codex Usage"), "quit")
        }
        if fromBar, let b = bar.button {
            m.popUp(positioning: nil, at: NSPoint(x: 0, y: b.bounds.maxY + 4), in: b)
        } else {
            m.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }
    @objc func act(_ item: NSMenuItem) {
        if let layout = item.representedObject as? PanelLayout { chooseLayout(layout); return }
        guard let id = item.representedObject as? String else { return }
        switch id {
        case "hide": if hidden { showCard() } else { setHide(true) }
        case "quota.auto":
            let enabled = !automaticQuotas
            prefs.set(enabled, forKey: "automaticQuotas")
            quotaSync = QuotaSync()
            quotaManual = enabled
        case "quota.refresh":
            quotaManual = true
        case "always":
            always.toggle()
            prefs.set(always, forKey: "always")
            inspectUntil = .distantPast
        case "reset": restoreAnchor()
        case "length":
            switchLength()
            if hidden { setHide(false) }
            return
        case "half.session":
            chooseGroup(.session)
            return
        case "half.quotas":
            chooseGroup(.quotas)
            return
        case "toggle": if hidden { showCard() } else { toggle() }
        case "pick": DispatchQueue.main.async { self.menu(true) }
        case "quit": NSApp.terminate(nil)
        case "login":
            do {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                } else if SMAppService.mainApp.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                } else {
                    try SMAppService.mainApp.register()
                }
            } catch { NSAlert(error: error).runModal() }
        default:
            if id.hasPrefix("theme") {
                prefs.set(Int(id.suffix(1)), forKey: "theme")
                appearance()
            } else if id.hasPrefix("bar") {
                prefs.set(Int(id.suffix(1)), forKey: "barMode")
                barText()
            } else {
                pin = id == "auto" ? "" : String(id.dropFirst(4))
                prefs.set(pin, forKey: "pin")
            }
        }
        generation &+= 1
        refreshFocus()
        scheduleData(after: 0)
    }
}
let application = NSApplication.shared
application.setActivationPolicy(.accessory)
if CommandLine.arguments.contains("--test") {
    try MainActor.assumeIsolated {
        let model = Model()
        let data = demoReport()
        model.report = data
        print(
            data.mode, data.chat?.id.prefix(8) ?? "", data.chats.count, data.samples.count, data.days,
            pct(data.current?.occupancy, dec: true), pct(data.current?.rate, dec: true),
            pct(data.limits[300]?.remaining), pct(data.limits[10080]?.remaining))
        let full = fullPercentageFixture()
        var reference = data
        let now = Date()
        reference.samples.append(Sample(at: now, input: 421700, cached: 421300, output: 100,
                                        context: 421800, window: 475000, cumulative: 5000000))
        reference.limits[300] = Quota(used: 16, reset: now.addingTimeInterval(16140), at: now)
        reference.limits[10080] = Quota(used: 18, reset: now.addingTimeInterval(579600), at: now)
        reference.days = [2900000, 900000, 1200000, 12300000, 10200000, 6800000, 12156561]
        reference.dailyOutput = [2000, 700, 900, 9000, 8300, 5300, 8300]
        for layout in PanelLayout.allCases {
            model.layout = layout
            let prefix = layout == .braun ? "braun-" : ""
            for name in [
                "panel", "total", "days", "reference", "panel-100", "empty", "strip", "short-session", "short-quotas",
                "strip-100", "short-session-100", "short-quotas-100",
            ] {
                model.report = name.hasSuffix("-100") ? full : (name == "empty" ? Report() : data)
                if name == "reference" { model.report = reference }
                model.compact = name.contains("short") || name.hasPrefix("strip")
                model.shortened = name.contains("short")
                model.shortGroup = name.hasPrefix("short-quotas") ? .quotas : .session
                model.chart = name == "reference" ? .days : (UsageMode(rawValue: name) ?? .fresh)
                if name.hasSuffix("-100") {
                    let viewer = Viewer(model: model)
                    let sizes = [9.0, 62.0, 99.9, 100.0].map { value in
                        NSHostingView(rootView: viewer.item(L("缓存", "Hit"), value, MeterStyle.session)).fittingSize
                    }
                    precondition(
                        sizes.allSatisfy { $0 == sizes[0] }, "Percentage label wrapped or resized in " + name)
                }
                for dark in [true, false] {
                    let renderer = ImageRenderer(
                        content: Viewer(model: model, offscreenPreview: true).environment(\.colorScheme, dark ? .dark : .light))
                    renderer.scale = 2
                    let rep = NSBitmapImageRep(cgImage: renderer.cgImage!)
                    let file = "build/\(prefix)\(name)-\(dark ? "dark":"light").png"
                    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
                }
            }
        }
    }
    exit(0)
}
let controller = App()
application.delegate = controller
application.run()
