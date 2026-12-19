import AppKit
import ApplicationServices

struct Target: Equatable {
    let id: Int
    let frame: CGRect
    let title: String?
}
struct DesktopSample {
    var target: Target?
    var overview = false

    // Live dragging does not need the full list, only the already identified
    // host. Recheck identity, visibility and scaling before using its position.
    static func movingTarget(id: Int, pid: pid_t, last: CGRect, title: String?) -> Target? {
        guard
            let w =
                (CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(id))
                as? [NSDictionary])?.first, w["kCGWindowOwnerPID"] as? Int32 == pid,
            w["kCGWindowIsOnscreen"] as? Bool == true,
            let b = w["kCGWindowBounds"] as? [String: Double],
            let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"],
            abs(width - last.width) < 42, abs(height - last.height) < 42
        else { return nil }
        let top = (NSScreen.screens.first?.frame.maxY ?? 0) - y
        guard abs(top - last.maxY) < 80, abs(x - last.minX) < 80 else { return nil }
        return Target(
            id: id, frame: CGRect(x: x, y: top - height, width: width, height: height), title: title)
    }

    // CG coordinates during Mission Control include the animated presentation
    // transforms. Never use a transformed thumbnail as a layout anchor.
    static func read(pid: pid_t?) -> DesktopSample {
        let rows =
            CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], 0)
            as? [NSDictionary] ?? []
        var result = DesktopSample()
        let top = NSScreen.screens.first?.frame.maxY ?? 0
        for w in rows {
            guard let layer = w["kCGWindowLayer"] as? Int else { continue }
            // During a horizontal Space transition the system menu bar travels
            // with its Space. Suppress the overlay until both Spaces have stopped.
            if layer == 24 && w["kCGWindowOwnerName"] as? String == "Window Server",
                let b = w["kCGWindowBounds"] as? [String: Double], let x = b["X"], let width = b["Width"],
                width > 400,
                !NSScreen.screens.contains(where: {
                    abs($0.frame.minX - x) < 1 && abs($0.frame.width - width) < 1
                })
            {
                result.overview = true
                return result
            }
            if layer != 0 {
                guard (12...22).contains(layer), let owner = w["kCGWindowOwnerName"] as? String,
                    owner == "WindowManager" || owner == "Dock"
                else { continue }
                let title = w["kCGWindowName"] as? String ?? ""
                if title == "ExposeShieldWindow" || title == "Spaces Bar" || title == "Mission Control"
                    || (title.isEmpty && (layer == 19 || layer == 18)
                        && ((w["kCGWindowBounds"] as? [String: Double])?["Height"] ?? 0) > 300)
                {
                    result.overview = true
                    return result
                }
                continue
            }
            guard result.target == nil, let pid, w["kCGWindowOwnerPID"] as? Int32 == pid,
                let n = w["kCGWindowNumber"] as? Int,
                let b = w["kCGWindowBounds"] as? [String: Double],
                let x = b["X"], let y = b["Y"], let width = b["Width"], let height = b["Height"],
                width >= 400, height >= 220, (w["kCGWindowAlpha"] as? Double ?? 1) > 0.1
            else { continue }
            result.target = Target(
                id: n, frame: CGRect(x: x, y: top - y - height, width: width, height: height),
                title: w["kCGWindowName"] as? String)
        }
        return result
    }
}

struct FollowState {
    enum Action: Equatable { case hide, wait, show }
    private var previous: Target?
    private var stableSince = 0.0
    private var settling = false
    private var suspended = false
    private var recovery = false
    private var confirmations = 0
    var needsCheck: Bool { settling && !suspended }
    var recovering: Bool { recovery && settling }

    // On reactivation the Dock can hand back the same window ID and a
    // temporarily plausible full-sized frame. Validate before ordering in.
    mutating func resumed(_ sample: DesktopSample) {
        guard !suspended else { return }
        if previous?.id != sample.target?.id || previous?.frame != sample.target?.frame
            || sample.target == nil
        {
            suspend(recovering: true)
        }
    }

    mutating func suspend(recovering: Bool = false) {
        if recovering { recovery = true }
        confirmations = 0
        suspended = true
        settling = true
        previous = nil
    }
    mutating func observe(_ sample: DesktopSample, now: Double, dragging: Bool) -> Action {
        guard !sample.overview, let next = sample.target else {
            suspend(recovering: !sample.overview)
            return .hide
        }
        let old = previous
        previous = next
        let changed = next.frame != old?.frame || next.id != old?.id
        if changed {
            stableSince = now
            confirmations = 0
        } else {
            confirmations = min(3, confirmations + 1)
        }
        if suspended {
            suspended = false
            settling = true
        }
        if let prior = old, changed, !dragging {
            let a = prior.frame
            let b = next.frame
            let scaledAndMoved =
                abs(a.width - b.width) > 3 && abs(a.height - b.height) > 3
                && (abs(a.minX - b.minX) > 2 || abs(a.maxY - b.maxY) > 2)
            // The first frames of a Dock minimize may only move downward
            // and squeeze the width, before the height starts to change.
            let shrinkingDown = a.maxY - b.maxY > 3 && a.width - b.width >= 1 && b.height <= a.height + 2
            if shrinkingDown && prior.id == next.id { recovery = true }
            if prior.id != next.id || scaledAndMoved || shrinkingDown { settling = true }
        }
        // A Dock restore can publish its final-sized frame for a single
        // sample before the genie animation starts. Never reveal on that sample.
        if settling && (now - stableSince < (recovery ? 0.17 : 0.092) || (recovery && confirmations < 3)) {
            return .wait
        }
        settling = false
        recovery = false
        return .show
    }
}

// Observes just the target process if accessibility permission already exists.
// Never requests it; pointer events and window-list snapshots also work alone.
final class WindowSignals {
    var change: ((String) -> Void)?
    private var observer: AXObserver?
    private var observed: pid_t?
    func connect(_ pid: pid_t?) {
        guard pid != observed else { return }
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        observed = pid
        guard let pid, AXIsProcessTrusted() else { return }
        var ref: AXObserver?
        let result = AXObserverCreate(
            pid,
            { _, _, event, context in
                guard let context else { return }
                Unmanaged<WindowSignals>.fromOpaque(context).takeUnretainedValue().change?(event as String)
            }, &ref)
        guard result == .success, let ref else { return }
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.06)
        for event in [
            kAXWindowMovedNotification, kAXWindowResizedNotification,
            kAXMovedNotification, kAXResizedNotification, kAXFocusedWindowChangedNotification,
            kAXWindowMiniaturizedNotification,
            kAXWindowDeminiaturizedNotification, kAXTitleChangedNotification,
        ] {
            AXObserverAddNotification(
                ref, element, event as CFString, Unmanaged.passUnretained(self).toOpaque())
        }
        observer = ref
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(ref), .commonModes)
    }
}

final class ChangeWatch {
    private var sources = [String: DispatchSourceFileSystemObject]()
    var signal: (() -> Void)?
    func update(_ names: [String]) {
        let paths = Set(names)
        for path in Array(sources.keys) where !paths.contains(path) {
            sources.removeValue(forKey: path)?.cancel()
        }
        for path in paths where sources[path] == nil {
            let fd = open(path, O_EVTONLY | O_CLOEXEC)
            guard fd >= 0 else { continue }
            let source = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: fd, eventMask: [.write, .rename, .delete, .revoke], queue: .main)
            source.setEventHandler { [weak self] in
                if !source.data.intersection([.rename, .delete, .revoke]).isEmpty {
                    self?.sources.removeValue(forKey: path)?.cancel()
                }
                self?.signal?()
            }
            source.setCancelHandler { close(fd) }
            sources[path] = source
            source.resume()
        }
    }
    deinit { for s in sources.values { s.cancel() } }
}
