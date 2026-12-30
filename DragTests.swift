import AppKit

// Send synthetic window-local mouse events only to our test panel.
extension App {
    @MainActor func testShortStrip() async {
        let full = panel.frame
        func verifyShort(_ group: ShortGroup) {
            position()
            let rect = panel.frame
            print("short strip", group, rect)
            precondition(model.shortVisible && model.shortGroup == group)
            precondition(
                abs((rect.width - glassPad * 2) - (full.width - glassPad * 2) / 2) < 2
                    && rect.height == full.height)
            precondition(abs(rect.maxX - full.maxX) < 2)
        }
        precondition(MeterStyle.quota(76) == MeterStyle.capacity)
        precondition(MeterStyle.quota(20) == MeterStyle.warning)
        precondition(MeterStyle.quota(10) == MeterStyle.critical)
        precondition(MeterStyle.quota(nil) == .unavailable)
        precondition(MeterStyle.context(79) == MeterStyle.session)
        precondition(MeterStyle.context(80) == MeterStyle.warning)
        precondition(MeterStyle.context(90) == MeterStyle.critical)
        print("PASS session and quota color thresholds")
        let demo = model.report
        let week = UsageBar.series(demo, mode: .days)
        precondition(week.compactMap { $0?.total } == demo.days)
        precondition(week.compactMap { $0?.output } == demo.dailyOutput)
        let fresh = UsageBar.series(demo, mode: .fresh)
        let total = UsageBar.series(demo, mode: .total)
        precondition(fresh.count == 24 && total.count == 24)
        for i in demo.samples.indices {
            let s = demo.samples[i]
            precondition(fresh[i]?.total == s.input - s.cached + s.output)
            precondition(total[i]?.total == s.input + s.output)
        }
        var missing = Report()
        missing.samples = [
            Sample(at: Date(), input: 100, cached: -1, output: 24, context: 124, window: 500, cumulative: 124)
        ]
        precondition(UsageBar.series(missing, mode: .fresh)[0] == nil)
        precondition(UsageBar.series(missing, mode: .total)[0]?.total == 124)
        func settle() async {
            try? await Task.sleep(nanoseconds: 380_000_000)
        }
        // Measure dispatch to state change, not the end of the animation.
        // Both attached and detached strips must dispatch immediately (0 ms click delay).
        func timeDot(detached: Bool) async {
            let start = CACurrentMediaTime()
            testClick(CGPoint(x: 16 + glassPad, y: 19 + glassPad))
            while !model.shortened && CACurrentMediaTime() - start < 0.25 {
                try? await Task.sleep(nanoseconds: 2_000_000)
            }
            let elapsed = CACurrentMediaTime() - start
            print("Single-click dispatch ms", detached ? "detached" : "attached", elapsed * 1000)
            precondition(model.shortened && elapsed < 0.08)
            await settle()
            switchLength()
            await settle()
        }
        await timeDot(detached: false)
        let grip = CGPoint(x: 16 + glassPad, y: 19 + glassPad)
        sendMouse(.leftMouseDown, grip)
        sendMouse(.leftMouseDragged, CGPoint(x: -48, y: 0))
        sendMouse(.leftMouseUp, grip)
        precondition(model.detached && panel.frame.width > full.width + 20)
        await timeDot(detached: true)
        model.pointerInside = true
        await settle()
        // Clicking the dynamic floating ↗ liquid droplet on the detached strip reattaches immediately.
        testClick(CGPoint(x: panel.frame.width - 19 - glassPad, y: 19 + glassPad))
        try? await Task.sleep(nanoseconds: 50_000_000)
        precondition(!model.detached && point == nil && panel.frame == full && !model.shortened && model.compact)
        // Magnetic snap: dragging near the top-right anchor (<= 28 pt) snaps back cleanly.
        let spot = CGPoint(x: 100 + glassPad, y: 19 + glassPad)
        sendMouse(.leftMouseDown, spot)
        sendMouse(.leftMouseDragged, CGPoint(x: spot.x - 16, y: spot.y - 10))
        sendMouse(.leftMouseUp, spot)
        precondition(!model.detached && point == nil && panel.frame == full)
        print("PASS 0ms single-click (attached & detached), dynamic reattach button, and magnetic snap")
        testClick(CGPoint(x: 16 + glassPad, y: 19 + glassPad))
        await settle()
        verifyShort(.session)
        testDrag()
        await testReattach()
        let menuItem = NSMenuItem()
        menuItem.representedObject = "half.quotas"
        act(menuItem)
        await settle()
        verifyShort(.quotas)
        testClick(CGPoint(x: 105 + glassPad, y: 19 + glassPad))
        await settle()
        precondition(!model.compact && panel.frame.height > 400)
        let detailFrame = panel.frame
        let beforeSwitch = model.layout
        func clickTitle(_ x: CGFloat) async {
            let startTime = CACurrentMediaTime()
            testClick(CGPoint(x: x + glassPad, y: panel.frame.height - 25 - glassPad))
            while !model.compact && CACurrentMediaTime() - startTime < 0.20 {
                try? await Task.sleep(nanoseconds: 2_000_000)
            }
            let elapsed = CACurrentMediaTime() - startTime
            precondition(model.compact && elapsed < 0.08, "title should collapse immediately")
            print("Header dispatch ms", elapsed * 1000)
            await settle()
            precondition(surface.subviews.count == 1 && surface.subviews.first === host)
        }
        for layout in PanelLayout.allCases {
            model.selectLayout(layout)
            await settle()
            precondition(model.layout == layout && panel.frame == detailFrame)
            await clickTitle(layout == .overview ? 103 : 201)
            verifyShort(.quotas)
            testClick(CGPoint(x: 105 + glassPad, y: 19 + glassPad))
            await settle()
            precondition(!model.compact && panel.frame == detailFrame)
            for (x, mode) in [
                (useChinese ? 93.0 : 98.0, UsageMode.total), (useChinese ? 136.0 : 150.0, .days), (48.0, .fresh),
            ] {
                testClick(CGPoint(x: x + glassPad, y: panel.frame.height - PanelLayout.chartTop - 25 - glassPad))
                await settle()
                precondition(model.chart == mode, "Incorrect chart tab")
            }
        }
        model.selectLayout(beforeSwitch)
        await settle()
        testClick(CGPoint(x: 291 + glassPad, y: panel.frame.height - 25 - glassPad))
        await settle()
        verifyShort(.quotas)
        testClick(CGPoint(x: 16 + glassPad, y: 19 + glassPad))
        await settle()
        precondition(panel.frame == full && !model.shortened)
        testClick(CGPoint(x: 105 + glassPad, y: 19 + glassPad))
        await settle()
        precondition(!model.compact)
        await clickTitle(111)
        precondition(panel.frame == full && !model.shortened)
        toggle()
        await settle()
        let title = CGPoint(x: 105 + glassPad, y: panel.frame.height - 25 - glassPad)
        sendMouse(.leftMouseDown, title)
        sendMouse(.leftMouseDragged, CGPoint(x: title.x - 75, y: title.y - 45))
        sendMouse(.leftMouseUp, title)
        await settle()
        precondition(!model.compact && model.detached, "title drag collapsed the panel")
        testClick(title)
        try? await Task.sleep(nanoseconds: UInt64((max(NSEvent.doubleClickInterval, 0.35) + 0.38) * 1e9))
        precondition(model.compact && model.detached && !model.shortened, "detached single title click")
        restoreAnchor()
        await settle()
        toggle()
        await settle()
        precondition(!model.compact && !model.detached)
        print("PASS title returns to prior width, attached and detached")
        testClick(CGPoint(x: 27 + glassPad, y: panel.frame.height - 25 - glassPad))
        await settle()
        verifyShort(.quotas)
        print("PASS chart tabs and values, both halves, four-dot button, detail and restore")
        let start = panel.frame
        toggle()
        precondition(surface.transitioning == !Motion.reduced)
        try? await Task.sleep(nanoseconds: 50_000_000)
        toggle()
        await settle()
        precondition(panel.frame == start && !surface.transitioning)
        toggle()
        try? await Task.sleep(nanoseconds: 55_000_000)
        conceal()
        precondition(!panel.isVisible && !surface.transitioning)
        position()
        await settle()
        precondition(panel.isVisible && panel.frame.height > 400 && surface.layer?.mask == nil)
        toggle()
        await settle()
        precondition(panel.frame == start)
        panel.setFrameOrigin(CGPoint(x: start.minX - 100, y: start.minY - 60))
        position(returning: true)
        await settle()
        precondition(panel.frame == start)
        print(
            "PASS interrupted reversal, conceal/reopen, and return to anchor; reduced motion:", Motion.reduced
        )
        exit(0)
    }
    func testDrag() {
        let compact = model.compact
        let saved = panel.frame
        let oldPoint = point
        let oldFraction = fraction
        var unexpected = 0
        let toggle = model.toggle
        let options = model.options
        let pick = model.pick
        let hide = model.hide
        model.toggle = { unexpected += 1 }
        model.options = { unexpected += 1 }
        model.pick = { unexpected += 1 }
        model.hide = { unexpected += 1 }
        defer {
            model.toggle = toggle
            model.options = options
            model.pick = pick
            model.hide = hide
        }
        let positions: [CGPoint] =
            compact
            ? [
                CGPoint(x: 15, y: 20), CGPoint(x: 105, y: 18), CGPoint(x: saved.width * 0.67, y: 17),
                CGPoint(x: saved.width - 20, y: 21),
            ]
            : [
                CGPoint(x: 40, y: 25), CGPoint(x: 96, y: 32), CGPoint(x: 195, y: 32),
                CGPoint(x: 320, y: 26), CGPoint(x: 200, y: 63),
                CGPoint(x: 110, y: 126), CGPoint(x: 130, y: 269), CGPoint(x: 60, y: 345),
                CGPoint(x: 190, y: 396), CGPoint(x: 313, y: 470),
            ]
        for pos in positions {
            let pt = CGPoint(x: pos.x, y: saved.height - pos.y)
            sendMouse(.leftMouseDown, pt)
            sendMouse(.leftMouseDragged, CGPoint(x: pt.x - 2, y: pt.y - 1))
            precondition(panel.frame == saved)
            sendMouse(.leftMouseDragged, CGPoint(x: pt.x - 30, y: pt.y - 15))
            sendMouse(.leftMouseDragged, CGPoint(x: pt.x - 12, y: pt.y - 5))
            sendMouse(.leftMouseUp, pt)
            position()
            precondition(
                abs(panel.frame.minX - saved.minX + 42) < 1.5 && abs(panel.frame.minY - saved.minY + 20) < 1.5
            )
            precondition(unexpected == 0 && model.compact == compact && !panel.tracking)
            point = oldPoint
            fraction = oldFraction
            model.detached = !model.isStatusPanel && (oldPoint != nil || oldFraction != nil)
            layoutSize = nil
            host.layoutSubtreeIfNeeded()
            position()
        }
        print("drag tests passed", positions.count)
    }
    @MainActor func testReattach() async {
        let start = panel.frame
        let compact = model.compact
        if compact {
            // Strip mode: detached shows floating ↗ droplet; clicking it reattaches cleanly,
            // and releasing within the 28pt magnetic zone snaps back automatically.
            let spot = CGPoint(x: 108 + glassPad, y: 18 + glassPad)
            sendMouse(.leftMouseDown, spot)
            sendMouse(.leftMouseDragged, CGPoint(x: spot.x - 74, y: spot.y - 27))
            sendMouse(.leftMouseUp, spot)
            try? await Task.sleep(nanoseconds: 50_000_000)
            precondition(
                point != nil && model.detached && panel.frame.width > start.width + 20,
                "Expected detached strip width > \(start.width + 20), got \(panel.frame.width), detached=\(model.detached)"
            )
            let detachedFrame = panel.frame
            for inside in [false, true, false, true] {
                model.pointerInside = inside
                host.layoutSubtreeIfNeeded()
                precondition(model.showsReturn == inside && panel.frame == detachedFrame)
                precondition(ceil(host.fittingSize.width) == detachedFrame.width)
            }
            try? await Task.sleep(nanoseconds: 80_000_000)
            testClick(CGPoint(x: panel.frame.width - 19 - glassPad, y: 18 + glassPad))
            try? await Task.sleep(nanoseconds: 80_000_000)
            precondition(
                point == nil && fraction == nil && !model.detached && panel.frame == start
                    && model.compact == compact && panel.isVisible,
                "Expected reattached strip after clicking ↗: point=\(String(describing: point)) frame=\(panel.frame) start=\(start)"
            )
            // Drag out then drag back within magnetic snap radius.
            sendMouse(.leftMouseDown, spot)
            sendMouse(.leftMouseDragged, CGPoint(x: spot.x - 74, y: spot.y - 27))
            sendMouse(.leftMouseUp, spot)
            try? await Task.sleep(nanoseconds: 50_000_000)
            precondition(model.detached)
            let snapStart = CGPoint(x: 108 + glassPad, y: 18 + glassPad)
            sendMouse(.leftMouseDown, snapStart)
            sendMouse(.leftMouseDragged, CGPoint(x: snapStart.x + 64, y: snapStart.y + 20))
            sendMouse(.leftMouseUp, snapStart)
            try? await Task.sleep(nanoseconds: 50_000_000)
            precondition(
                point == nil && !model.detached && panel.frame == start,
                "Expected magnetic snap back to start: point=\(String(describing: point)) frame=\(panel.frame) start=\(start)"
            )
            print("strip reattach button and magnetic snap passed")
            return
        }
        // Expanded card mode: native full-interval double-click on title bar & card body,
        // plus one-click header ↗ reattach button.
        let spots = [
            CGPoint(x: 90 + glassPad, y: start.height - 25 - glassPad),
            CGPoint(x: 105 + glassPad, y: 220 + glassPad),
        ]
        for spot in spots {
            sendMouse(.leftMouseDown, spot)
            sendMouse(.leftMouseDragged, CGPoint(x: spot.x - 74, y: spot.y - 27))
            sendMouse(.leftMouseUp, spot)
            precondition(point != nil && model.detached && panel.frame != start)
            let t0 = ProcessInfo.processInfo.systemUptime
            sendMouse(.leftMouseDown, spot, count: 1, timestamp: t0)
            sendMouse(.leftMouseUp, spot, count: 1, timestamp: t0 + 0.04)
            precondition(panel.frame != start && model.compact == compact)
            // Simulate a 220 ms trackpad tap-to-click double-tap with slight drift (count resets to 1).
            let shifted = CGPoint(x: spot.x + 6, y: spot.y - 2)
            sendMouse(.leftMouseDown, shifted, count: 1, timestamp: t0 + 0.26)
            sendMouse(.leftMouseUp, shifted, count: 1, timestamp: t0 + 0.30)
            precondition(
                point == nil && fraction == nil && !model.detached && panel.frame == start
                    && model.compact == compact && panel.isVisible)
        }
        // Dragging on the second press must win over reattachment.
        let spot = spots[0]
        sendMouse(.leftMouseDown, spot)
        sendMouse(.leftMouseDragged, CGPoint(x: spot.x - 74, y: spot.y - 27))
        sendMouse(.leftMouseUp, spot)
        testClick(spot)
        sendMouse(.leftMouseDown, spot, count: 2)
        sendMouse(.leftMouseDragged, CGPoint(x: spot.x - 24, y: spot.y), count: 2)
        sendMouse(.leftMouseUp, spot, count: 2)
        precondition(point != nil && panel.frame.minX < start.minX - 90 && model.compact == compact)
        restoreAnchor()
        print("expanded double-click (220ms trackpad gap) and second-press drag passed", spots.count)
    }
    func sendMouse(
        _ type: NSEvent.EventType, _ pt: CGPoint, count: Int = 1,
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        panel.sendEvent(
            NSEvent.mouseEvent(
                with: type, location: pt, modifierFlags: [], timestamp: timestamp,
                windowNumber: panel.windowNumber, context: nil, eventNumber: 1, clickCount: count, pressure: 1
            )!)
    }
    func testClick(_ pt: CGPoint) {
        sendMouse(.leftMouseDown, pt)
        sendMouse(.leftMouseDragged, CGPoint(x: pt.x + 1, y: pt.y))
        sendMouse(.leftMouseUp, pt)
    }
}

// All previews and view tests deliberately use fictional data.
func demoReport() -> Report {
    let now = Date()
    let chat = Chat(
        id: "demo", title: L("示例 · 整理项目资料", "Demo · Review a pull request"), path: "", model: "gpt")
    var r = Report(chats: [chat], chat: chat, mode: L("跟随窗口", "Following"))
    r.dailyOutput = [24000, 73000, 98000, 31000, 87000, 49000, 64000]
    r.days = [210000, 620000, 920000, 415000, 806000, 288000, 514000]
    for (i, rate) in [
        32, 63, 45, 76, 55, 77, 81, 90, 65, 73, 88, 98, 94, 89, 68, 90, 96, 85, 78, 75, 90, 98, 82, 92,
    ].enumerated() {
        let n = 31000 + 1500 * i
        r.samples.append(
            Sample(
                at: now.addingTimeInterval(Double(i - 23) * 55), input: n, cached: rate * n / 100,
                output: 350, context: n + 350, window: 200000, cumulative: n * 10))
    }
    r.limits[300] = Quota(used: 24, reset: now.addingTimeInterval(8320), at: now)
    r.limits[10080] = Quota(used: 38, reset: now.addingTimeInterval(343000), at: now)
    return r
}

// Exercise all four labels at the rounding boundary, including 99.9% → 100%.
func fullPercentageFixture() -> Report {
    var report = demoReport()
    let now = Date()
    report.samples = [
        Sample(at: now, input: 999, cached: 998, output: 1, context: 1000, window: 1000, cumulative: 1000)
    ]
    for span in [300, 10080] {
        report.limits[span] = Quota(used: 0, reset: now.addingTimeInterval(3600), at: now)
    }
    return report
}

extension App {
    @MainActor func testStatus() async {
        func delay() async {
            let settleTime = max(StatusPanel.openTime, StatusPanel.closeTime) + 0.10
            try? await Task.sleep(nanoseconds: UInt64(settleTime * 1e9))
        }
        let bounds = CGRect(x: 1512, y: 50, width: 1440, height: 850)
        let size = CGSize(width: 350, height: 539)
        let local = CGRect(origin: .zero, size: size)
        let seed = StatusPanel.outline(in: local, expanded: false).boundingBoxOfPath
        let expanded = StatusPanel.outline(in: local, expanded: true).boundingBoxOfPath
        precondition(expanded == local && seed.maxY == local.maxY && seed.width == local.width)
        precondition(seed.height < seed.width / 1.5)
        precondition(StatusPanel.closeTime > 0 && StatusPanel.closeTime < StatusPanel.openTime)
        print("PASS anchored glass capsule and asymmetric menu timing")
        for x in [1513.0, 2150, 2940] {
            let anchor = CGRect(x: x, y: 900, width: 20, height: 30)
            let rect = StatusPanel.placement(anchor: anchor, screen: bounds, size: size)
            precondition(bounds.contains(rect) && rect.maxY == 895)
            if x == 2150 { precondition(rect.midX == anchor.midX) }
            let pivot = CGPoint(x: min(rect.width, max(0, x - rect.minX)), y: rect.height)
            for scale in [StatusPanel.seed, 0.4, 1.0] {
                let t = StatusPanel.transform(scale: scale, pivot: pivot)
                let fixed = pivot.applying(CATransform3DGetAffineTransform(t))
                precondition(hypot(fixed.x - pivot.x, fixed.y - pivot.y) < 0.01, "menu anchor drift")
            }
        }
        await delay()
        // System-hosted status items also send a windowless screen-space press.
        let button = bar.button!
        let frame = button.window!.convertToScreen(button.convert(button.bounds, to: nil))
        func screenPress(_ x: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(
                with: .leftMouseDown, location: CGPoint(x: x, y: frame.midY), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: 0,
                context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!
        }
        precondition(!button.isHighlighted)
        precondition(statusPanel.isStatusClick(screenPress(frame.midX)))
        precondition(!statusPanel.isStatusClick(screenPress(frame.maxX + 5)))
        model.compact = false
        model.shortened = true
        model.chart = .total
        position()
        let original = panel.frame
        func verifyOverlay() {
            precondition(panel.isVisible && panel.frame == original)
            precondition(!model.compact && model.shortened && model.chart == .total)
        }
        verifyOverlay()
        let start = CACurrentMediaTime()
        status()
        let popup = statusPanel.window
        print("First status action ms", 1000 * (CACurrentMediaTime() - start), popup.frame)
        await delay()
        precondition(statusPanel.opened && popup.isVisible && popup.frame.width >= 343)
        precondition(popup.hasShadow && button.isHighlighted && statusPanel.viewModel.menuContentVisible)
        statusPanel.viewModel.selectChart(.fresh)
        statusPanel.sync()
        precondition(statusPanel.viewModel.chart == .fresh)
        verifyOverlay()
        let originalLayout = model.layout
        let popupFrame = popup.frame
        let fit = statusPanel.content.fittingSize
        let menu = NSMenuItem()
        menu.representedObject = originalLayout == .overview ? PanelLayout.braun : PanelLayout.overview
        act(menu)
        await delay()
        precondition(model.layout != originalLayout && statusPanel.viewModel.layout == model.layout)
        precondition(statusPanel.opened && popup.frame == popupFrame && statusPanel.content.fittingSize == fit)
        verifyOverlay()
        statusPanel.viewModel.selectLayout(originalLayout)
        await delay()
        precondition(model.layout == originalLayout && statusPanel.viewModel.layout == originalLayout)
        precondition(statusPanel.viewModel.chart == .fresh && popup.frame == popupFrame)
        verifyOverlay()
        print("PASS live layout switching in both directions with independent charts and fixed frames")
        func send(_ w: NSWindow, _ point: CGPoint) {
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                NSApp.postEvent(
                    NSEvent.mouseEvent(
                        with: type, location: point, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!, atStart: false)
            }
        }
        send(popup, CGPoint(x: 190, y: popup.frame.height - 25))
        await delay()
        precondition(!statusPanel.opened && !popup.isVisible && !button.isHighlighted, "header")
        status()
        await delay()
        status()
        await delay()
        precondition(!statusPanel.opened && !popup.isVisible && popup.alphaValue == 0, "status icon")
        precondition(!button.isHighlighted && !popup.ignoresMouseEvents && !statusPanel.viewModel.menuContentVisible)
        // Two clicks in the same run-loop cycle must not leave a visible shadow or a stale completion.
        status()
        status()
        await delay()
        precondition(!popup.isVisible && popup.alphaValue == 0)
        for _ in 0..<3 {
            status()
            try? await Task.sleep(nanoseconds: 45_000_000)
            status()
            verifyOverlay()
            try? await Task.sleep(nanoseconds: 45_000_000)
        }
        status()
        await delay()
        precondition(statusPanel.opened && popup.isVisible && popup.alphaValue == 1)
        precondition(statusPanel.content.alphaValue == 1)
        status()
        try? await Task.sleep(nanoseconds: 100_000_000)
        if !Motion.reduced {
            precondition(popup.ignoresMouseEvents && popup.isVisible)
            precondition(!button.isHighlighted, "selection ends when dismissal begins")
        }
        status()
        await delay()
        precondition(statusPanel.opened && popup.isVisible && popup.alphaValue == 1)
        precondition(button.isHighlighted && !popup.ignoresMouseEvents && statusPanel.viewModel.menuContentVisible)
        status()
        await delay()
        precondition(!popup.isVisible && popup.alphaValue == 0)
        verifyOverlay()
        for fraction in [0.3, 0.7] {
            status()
            try? await Task.sleep(nanoseconds: UInt64(StatusPanel.openTime * fraction * 1e9))
            status()
            await delay()
            precondition(!popup.isVisible && popup.alphaValue == 0 && !button.isHighlighted)
            status()
            await delay()
            status()
            try? await Task.sleep(nanoseconds: UInt64(StatusPanel.closeTime * fraction * 1e9))
            status()
            await delay()
            precondition(statusPanel.opened && popup.isVisible && popup.alphaValue == 1)
            precondition(statusPanel.viewModel.menuContentVisible && !popup.ignoresMouseEvents)
            precondition(statusPanel.content.superview?.layer?.mask == nil)
            status()
            await delay()
        }
        print("PASS 30% and 70% reversals, independent overlay geometry and charts")
        status()
        await delay()
        for _ in 0..<4 {
            status()
            try? await Task.sleep(nanoseconds: 75_000_000)
            precondition(!button.isHighlighted && !statusPanel.opened)
            status()
            try? await Task.sleep(nanoseconds: 100_000_000)
            precondition(button.isHighlighted && statusPanel.opened)
        }
        await delay()
        precondition(button.isHighlighted && popup.isVisible)
        statusPanel.withBarMenu {
            precondition(button.isHighlighted && !statusPanel.opened)
            precondition(!popup.isVisible, "settings should replace the panel")
        }
        precondition(!button.isHighlighted)
        statusPanel.withBarMenu { precondition(button.isHighlighted && !popup.isVisible) }
        precondition(!button.isHighlighted)
        verifyOverlay()
        print("PASS native button highlight across repeated clicks and panel-to-menu handoff")
        panel.orderOut(nil)
        status()
        await delay()
        let other = NSPanel(
            contentRect: CGRect(x: 100, y: 100, width: 40, height: 40),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        other.orderFrontRegardless()
        send(other, CGPoint(x: 15, y: 15))
        await delay()
        other.orderOut(nil)
        precondition(!statusPanel.opened && !popup.isVisible, "outside")
        precondition(!panel.isVisible)
        print("PASS menu placement, title, icon and outside click")
        exit(0)
    }
}
