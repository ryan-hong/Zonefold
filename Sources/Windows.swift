import AppKit
import ApplicationServices
import Carbon.HIToolbox

extension WindowSnapshot {
    static func read(_ row: [String:Any]) -> WindowSnapshot? {
        guard let number = row[kCGWindowNumber as String] as? UInt32,
              let pid = row[kCGWindowOwnerPID as String] as? Int32,
              let bounds = row[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation:bounds),
              frame.width > 0, frame.height > 0 else { return nil }
        return WindowSnapshot(number:number,pid:pid,frame:frame)
    }
    static func under(_ point: CGPoint) -> WindowSnapshot? {
        guard let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],
                                                     kCGNullWindowID) as? [[String:Any]] else { return nil }
        for row in rows {
            guard row[kCGWindowLayer as String] as? Int == 0,
                  (row[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let info = read(row), info.frame.contains(point) else { continue }
            return info.pid == getpid() ? nil : info
        }
        return nil
    }
    func current() -> WindowSnapshot? {
        guard let rows = CGWindowListCopyWindowInfo(.optionIncludingWindow,number) as? [[String:Any]],
              let row = rows.first, let result = Self.read(row),
              result.number == number, result.pid == pid else { return nil }
        return result
    }
}

// All calls to other applications happen on a serial worker, never on the UI thread.
struct ManagedWindow {
    let element: AXUIElement

    static func read(_ object: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(object, key as CFString, &value) == .success else { return nil }
        return value
    }
    static func window(_ object: AXUIElement, _ key: String) -> AXUIElement? {
        guard let result = read(object, key), CFGetTypeID(result) == AXUIElementGetTypeID() else { return nil }
        return (result as! AXUIElement)
    }
    static func usable(_ object: AXUIElement?) -> ManagedWindow? {
        guard let object else { return nil }
        AXUIElementSetMessagingTimeout(object, 0.22)
        var pid: pid_t = 0
        guard AXUIElementGetPid(object, &pid) == .success, pid != getpid(),
              read(object, kAXRoleAttribute) as? String == kAXWindowRole,
              read(object, "AXFullScreen") as? Bool != true,
              read(object, kAXMinimizedAttribute) as? Bool != true else { return nil }
        return ManagedWindow(element: object)
    }
    static func focused(pid: pid_t) -> ManagedWindow? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.22)
        return usable(window(app, kAXFocusedWindowAttribute))
    }
    static func matching(_ snapshot: WindowSnapshot) -> ManagedWindow? {
        let app = AXUIElementCreateApplication(snapshot.pid)
        AXUIElementSetMessagingTimeout(app,0.35)
        func match(_ object: AXUIElement?) -> ManagedWindow? {
            guard let object, let rect = ManagedWindow(element:object).frame,
                  snapshot.matches(rect) else { return nil }
            return usable(object)
        }
        if let focused = match(window(app,kAXFocusedWindowAttribute)) { return focused }
        if let windows = read(app,kAXWindowsAttribute) as? [AXUIElement] {
            for w in windows.prefix(64) {
                if let result = match(w) { return result }
            }
        }
        return nil
    }
    var frame: CGRect? {
        guard let pos = Self.read(element, kAXPositionAttribute), CFGetTypeID(pos) == AXValueGetTypeID(),
              let size = Self.read(element, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        guard AXValueGetValue(pos as! AXValue, .cgPoint, &p),
              AXValueGetValue(size as! AXValue, .cgSize, &s) else { return nil }
        return CGRect(origin: p, size: s)
    }
    func apply(_ target: CGRect) -> Bool {
        var p = target.origin, s = target.size
        guard let origin = AXValueCreate(.cgPoint, &p), let size = AXValueCreate(.cgSize, &s) else { return false }
        func set(_ key: String, _ value: AXValue) -> Bool {
            AXUIElementSetAttributeValue(element, key as CFString, value) == .success
        }
        // Shrink before crossing screens, then reapply the size on the destination.
        _ = set(kAXSizeAttribute, size)
        let moved = set(kAXPositionAttribute, origin)
        let sized = set(kAXSizeAttribute, size)
        guard let actual = frame else { return moved && sized }
        if abs(actual.minX-target.minX) > 2 || abs(actual.minY-target.minY) > 2 {
            return set(kAXPositionAttribute, origin) && sized
        }
        return moved && sized
    }
}

final class WindowWorker {
    private let queue = DispatchQueue(label: "Zonefold.windows", qos: .userInitiated)
    private var history: [(ManagedWindow, CGRect)] = []
    var historyChanged: ((Bool) -> Void)?
    private func report() {
        let available = !history.isEmpty
        DispatchQueue.main.async { self.historyChanged?(available) }
    }
    private func snap(_ window: ManagedWindow, from original: CGRect, to target: CGRect) {
        let applied = window.apply(target)
        Thread.sleep(forTimeInterval:0.06)
        let goal = WindowSnapshot(number:0,pid:0,frame:target)
        var actual = window.frame
        if let frame = actual, !goal.matches(frame,tolerance:2) {
            _ = window.apply(target)
            Thread.sleep(forTimeInterval:0.08)
            actual = window.frame
        }
        if let actual, goal.matches(actual,tolerance:2) {
            notify("Window snapped")
        } else if applied && actual != original {
            notify("Window moved but didn’t fit the zone.")
        } else {
            notify("Resize failed. Check Accessibility access.")
        }
        if let actual, actual != original {
            history.append((window, original))
            if history.count > 24 { history.removeFirst() }
            report()
        } else { DispatchQueue.main.async { NSSound.beep() } }
    }
    var outcome: ((String) -> Void)?
    private func notify(_ text: String) {
        DispatchQueue.main.async { self.outcome?(text) }
    }
    // Wait for the remote app to commit the final drag position before resizing.
    func drop(_ original: WindowSnapshot, target: CGRect) {
        queue.asyncAfter(deadline:.now()+0.055) {
            for attempt in 0...2 {
                if attempt > 0 { Thread.sleep(forTimeInterval:0.075) }
                guard let current = original.current() else { break }
                guard let w = ManagedWindow.matching(current) else { continue }
                self.snap(w, from:original.frame, to:target)
                return
            }
            self.notify("Couldn’t access that window. Try Finder.")
        }
    }
    func focus(pid: pid_t, index: Int, displays: [(CGRect, Layout)], gap: CGFloat) {
        queue.async {
            guard let w = ManagedWindow.focused(pid: pid), let frame = w.frame else { return }
            func overlap(_ r: CGRect) -> CGFloat {
                let common = r.intersection(frame)
                return common.isNull ? 0 : common.width * common.height
            }
            guard let (area, layout) = displays.max(by: { overlap($0.0) < overlap($1.0) }),
                  layout.zones.indices.contains(index) else { return }
            self.snap(w, from: frame, to: Layout.frame(layout.zones[index], in: area, gap: gap))
        }
    }
    func undo() {
        queue.async {
            while let (w, old) = self.history.popLast() {
                if w.frame != nil && w.apply(old) { break }
            }
            self.report()
        }
    }
}

// Register only the shortcuts in use. No general keyboard or text listener.
final class HotKeys {
    private var refs = [EventHotKeyRef]()
    private var handler: EventHandlerRef?
    var action: ((Int) -> Void)?
    private let signature: OSType = 0x5A464C44
    init() {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, pointer in
            guard let event, let pointer else { return OSStatus(eventNotHandledErr) }
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let owner = Unmanaged<HotKeys>.fromOpaque(pointer).takeUnretainedValue()
            guard status == noErr, id.signature == owner.signature else { return OSStatus(eventNotHandledErr) }
            owner.action?(Int(id.id))
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
    func configure(_ count: Int) -> Bool {
        clear()
        guard count > 0 else { return true }
        guard handler != nil else { return false }
        let codes = [kVK_ANSI_0,kVK_ANSI_1,kVK_ANSI_2,kVK_ANSI_3,kVK_ANSI_4,kVK_ANSI_5,kVK_ANSI_6,kVK_ANSI_7,kVK_ANSI_8,kVK_ANSI_9]
        for number in 0...min(count,9) {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: signature, id: UInt32(number))
            let result = RegisterEventHotKey(UInt32(codes[number]), UInt32(controlKey | optionKey), id,
                                             GetApplicationEventTarget(), 0, &ref)
            guard result == noErr, let ref else { clear(); return false }
            refs.append(ref)
        }
        return true
    }
    private func clear() {
        for ref in refs { UnregisterEventHotKey(ref) }
        refs.removeAll()
    }
    deinit {
        clear()
        if let handler { RemoveEventHandler(handler) }
    }
}
