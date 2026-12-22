import AppKit
import ApplicationServices

extension NSScreen {
    var zoneID: String {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return localizedName }
        if let uuid = CGDisplayCreateUUIDFromDisplayID(number.uint32Value)?.takeRetainedValue() {
            return CFUUIDCreateString(nil, uuid) as String
        }
        return number.stringValue
    }
    static var primaryTop: CGFloat { screens.first?.frame.maxY ?? 0 }
    var workArea: CGRect { Layout.flip(visibleFrame, primaryHeight: Self.primaryTop) }
}

extension Trigger {
    var flag: NSEvent.ModifierFlags {
        switch self {
        case .shift: return .shift
        case .control: return .control
        case .option: return .option
        }
    }
}

class Preview: NSView {
    var cells = [CGRect]()
    var selection = CGRect.zero
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let accent = NSColor(srgbRed: 0.22, green: 0.78, blue: 0.99, alpha: 1)
        func tile(_ r: CGRect, active: Bool) {
            let path = NSBezierPath(roundedRect:r.insetBy(dx:2,dy:2), xRadius:14,yRadius:14)
            (active ? accent.withAlphaComponent(0.34) : NSColor.black.withAlphaComponent(0.21)).setFill()
            path.fill()
            (active ? accent : NSColor.white.withAlphaComponent(0.66)).setStroke()
            path.lineWidth = active ? 3 : 1.5
            path.stroke()
        }
        for r in cells where !selection.contains(r) { tile(r, active:false) }
        tile(selection, active:true)
        for (i,r) in cells.enumerated() {
            let selected = selection.contains(r)
            let side: CGFloat = min(50,min(r.width,r.height)-4)
            let box = CGRect(x:r.midX-side/2,y:r.midY-side/2,width:side,height:side)
            (selected ? accent : NSColor.black.withAlphaComponent(0.72)).setFill()
            NSBezierPath(roundedRect:box,xRadius:side*0.31,yRadius:side*0.31).fill()
            let label = NSAttributedString(string: String(i+1), attributes: [
                .foregroundColor: selected ? NSColor.black : NSColor.white,
                .font: NSFont.monospacedDigitSystemFont(ofSize:side*0.49,weight:.semibold)])
            label.draw(at:CGPoint(x:r.midX-label.size().width/2,y:r.midY-label.size().height/2))
        }
    }
}

private final class Overlay {
    private let panel = NSPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],
                                backing:.buffered,defer:false)
    private let preview = Preview()
    init() {
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
        panel.contentView = preview
        panel.animationBehavior = .none
    }
    func show(screen: NSScreen, cells: [CGRect], target: CGRect) {
        let area = screen.workArea
        if panel.frame != screen.visibleFrame { panel.setFrame(screen.visibleFrame, display:false) }
        preview.frame = CGRect(origin:.zero,size:area.size)
        let local = cells.map { $0.offsetBy(dx:-area.minX,dy:-area.minY) }
        let selected = target.offsetBy(dx:-area.minX,dy:-area.minY)
        if preview.selection != selected || preview.cells != local {
            preview.cells = local
            preview.selection = selected
            preview.needsDisplay = true
        }
        if !panel.isVisible {
            panel.orderFrontRegardless()
            preview.displayIfNeeded()
        }
    }
    func hide() { if panel.isVisible { panel.orderOut(nil) } }
}

final class Tiling {
    let windows = WindowWorker()
    var preferences = Preferences()
    private let overlay = Overlay()
    private var monitor: Any?
    private var timer: Timer?
    private var fallback: Timer?
    private var original: WindowSnapshot?
    private var startPoint: CGPoint?
    private var confirmed = false
    private var anchor: (String, CGRect)?
    private var lastPoint: CGPoint?
    private var lastFlags: NSEvent.ModifierFlags = []
    private var missedReleaseTicks = 0
    private var previewID = 0
    private(set) var status = "Ready to drag"

    init() {
        windows.outcome = { [weak self] text in self?.status = text }
    }

    private var pointer: CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x:p.x, y:NSScreen.primaryTop-p.y)
    }

    func listen(_ enabled: Bool) {
        if enabled && fallback == nil {
            monitor = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDragged,.leftMouseUp,.flagsChanged,.leftMouseDown]) { [weak self] e in
                self?.receive(e)
            }
            // A native window move can consume drag events. Also sample the
            // physical button and modifier state so those moves are tracked.
            let poll = Timer(timeInterval:0.06,repeats:true) { [weak self] _ in
                guard let self, self.timer == nil,
                      NSEvent.pressedMouseButtons & 1 != 0,
                      NSEvent.modifierFlags.contains(self.preferences.trigger.flag) else { return }
                self.begin(self.pointer, flags:NSEvent.modifierFlags)
            }
            poll.tolerance = 0.01
            RunLoop.main.add(poll,forMode:.common)
            fallback = poll
        } else if !enabled {
            if let monitor { NSEvent.removeMonitor(monitor) }
            self.monitor = nil
            fallback?.invalidate()
            fallback = nil
            clear()
        }
    }

    func preview(on screen:NSScreen) {
        clear()
        let layout = preferences.layout(for:screen.zoneID)
        let cells = layout.zones.map { Layout.frame($0,in:screen.workArea,gap:preferences.gap) }
        guard let first = cells.first else { return }
        overlay.show(screen:screen,cells:cells,target:first)
        let id = previewID
        DispatchQueue.main.asyncAfter(deadline:.now()+2) { [weak self] in
            guard let self, self.previewID == id else { return }
            self.overlay.hide()
        }
    }

    private func begin(_ p: CGPoint, flags: NSEvent.ModifierFlags) {
        clear()
        original = WindowSnapshot.under(p)
        startPoint = p
        lastPoint = p
        lastFlags = flags
        let poll = Timer(timeInterval:1.0/40,repeats:true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(poll,forMode:.common)
        timer = poll
    }

    private func tick() {
        guard NSEvent.pressedMouseButtons & 1 != 0 else {
            missedReleaseTicks += 1
            // Give a queued mouse-up the first chance to provide its exact coordinates.
            if missedReleaseTicks >= 3 { drop() }
            return
        }
        missedReleaseTicks = 0
        lastPoint = pointer
        lastFlags = NSEvent.modifierFlags
        update()
    }

    private func receive(_ e: NSEvent) {
        let p = e.cgEvent?.location ?? pointer
        if e.type == .leftMouseDown || (e.type == .leftMouseDragged && timer == nil) {
            begin(p,flags:e.modifierFlags)
            return
        }
        guard timer != nil else { return }
        lastFlags = e.modifierFlags
        lastPoint = e.type == .flagsChanged ? pointer : p
        if e.type == .leftMouseUp { drop() }
        else if confirmed || e.type == .flagsChanged { update() }
    }

    private func detectMove() {
        guard !confirmed, let startPoint, let p = lastPoint,
              max(abs(p.x-startPoint.x),abs(p.y-startPoint.y)) >= 3 else { return }
        guard let original else { status = "No other app window under the pointer"; return }
        guard let current = original.current(), original.moved(to:current) else {
            status = "Drag detected. Window hasn’t moved."
            return
        }
        confirmed = true
        status = "Window movement detected"
    }

    private func update() {
        guard lastFlags.contains(preferences.trigger.flag) else {
            anchor = nil
            overlay.hide()
            return
        }
        detectMove()
        if confirmed { _ = target(show:true) }
    }

    private func drop() {
        defer { clear() }
        guard lastFlags.contains(preferences.trigger.flag) else { return }
        detectMove()
        guard confirmed, let original, let destination = target(show:false) else { return }
        status = "Placing window…"
        windows.drop(original,target:destination)
    }

    private func clear() {
        previewID += 1
        timer?.invalidate()
        timer = nil
        original = nil
        confirmed = false
        missedReleaseTicks = 0
        startPoint = nil
        lastPoint = nil
        anchor = nil
        overlay.hide()
    }

    private func target(show: Bool) -> CGRect? {
        guard lastFlags.contains(preferences.trigger.flag), let p = lastPoint,
              let screen = NSScreen.screens.first(where: { Layout.flip($0.frame, primaryHeight:NSScreen.primaryTop).contains(p) })
        else { overlay.hide(); return nil }
        let id = screen.zoneID, layout = preferences.layout(for:id), area = screen.workArea
        guard let i = layout.hit(p,area:area) else { overlay.hide(); return nil }
        let cells = layout.zones.map { Layout.frame($0, in:area, gap:preferences.gap) }
        if !lastFlags.contains(.command) || anchor?.0 != id { anchor = (id,cells[i]) }
        let selection = (anchor?.1 ?? cells[i]).union(cells[i])
        if show { overlay.show(screen:screen, cells:cells, target:selection) }
        return selection
    }
    func shortcut(_ number: Int) {
        guard timer == nil else { return }
        if number == 0 { windows.undo(); return }
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        windows.focus(pid:pid,index:number-1,displays:NSScreen.screens.map {
            ($0.workArea, preferences.layout(for:$0.zoneID))
        },gap:preferences.gap)
    }
}
