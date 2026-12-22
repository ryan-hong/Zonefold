import Foundation
import CoreGraphics

// Fractions of the display work area, measured down from the top left.
struct Layout: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var zones: [CGRect]

    static let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
    static let minimum: CGFloat = 0.11
    static let limit = 9
    static func same(_ a: CGFloat, _ b: CGFloat) -> Bool { abs(a-b) < 0.00001 }

    static let presets: [Layout] = {
        func columns(_ id: String, _ name: String, _ edges: [CGFloat]) -> Layout {
            let rects = zip(edges, edges.dropFirst()).map { CGRect(x: $0, y: 0, width: $1-$0, height: 1) }
            return Layout(id: id, name: name, zones: rects)
        }
        var quarters = columns("quarters", "Quarters", [0, 0.5, 1])
        _ = quarters.split(1, vertical: false)
        _ = quarters.split(0, vertical: false)
        var side = columns("stack", "Side stack", [0, 0.62, 1])
        _ = side.split(1, vertical: false)
        return [
            columns("halves", "Halves", [0, 0.5, 1]),
            columns("thirds", "Thirds", [0, 1/3, 2/3, 1]),
            columns("focus", "Center focus", [0, 0.25, 0.75, 1]),
            quarters, side,
            columns("wide", "Wide left", [0, 2/3, 1]),
            Layout(id: "rows", name: "Rows", zones: [CGRect(x: 0, y: 0, width: 1, height: 0.5), CGRect(x: 0, y: 0.5, width: 1, height: 0.5)]),
            columns("fill", "Fill", [0,1])
        ]
    }()

    var valid: Bool {
        guard (1...Self.limit).contains(zones.count) else { return false }
        var area: CGFloat = 0
        for (i,r) in zones.enumerated() {
            guard r.size.width >= Self.minimum-0.00001, r.size.height >= Self.minimum-0.00001,
                  Self.unit.insetBy(dx: -0.00001, dy: -0.00001).contains(r) else { return false }
            for other in zones.prefix(i) {
                let common = other.intersection(r)
                if !common.isNull && common.width * common.height > 0.00001 { return false }
            }
            area += r.width * r.height
        }
        return Self.same(area, 1)
    }

    mutating func sortZones() {
        zones.sort { Self.same($0.minY, $1.minY) ? $0.minX < $1.minX : $0.minY < $1.minY }
    }

    @discardableResult mutating func split(_ index: Int, vertical: Bool) -> Int? {
        guard zones.indices.contains(index), zones.count < Self.limit else { return nil }
        let r = zones[index]
        let distance = (vertical ? r.width : r.height) / 2
        guard distance >= Self.minimum else { return nil }
        let pair = r.divided(atDistance: distance, from: vertical ? .minXEdge : .minYEdge)
        zones[index] = pair.slice
        zones.append(pair.remainder)
        sortZones()
        return zones.firstIndex(of: pair.slice)
    }

    func canMerge(_ i: Int, _ j: Int) -> Bool {
        guard i != j, zones.indices.contains(i), zones.indices.contains(j) else { return false }
        let a = zones[i], b = zones[j], u = a.union(b)
        return Self.same(u.width*u.height, a.width*a.height + b.width*b.height)
    }

    @discardableResult mutating func merge(_ i: Int, _ j: Int) -> Int? {
        guard canMerge(i,j) else { return nil }
        let u = zones[i].union(zones[j])
        zones[i] = u
        zones.remove(at: j)
        sortZones()
        return zones.firstIndex(of: u)
    }

    struct Seam: Identifiable {
        let id: Int
        let vertical: Bool
        let edge: CGFloat
        let start: CGFloat
        let end: CGFloat
    }

    // Collinear dividers move together only if their segments touch.
    var seams: [Seam] {
        var result = [Seam]()
        for v in [true, false] {
            var remaining = zones.filter { (v ? $0.maxX : $0.maxY) < 0.99999 }
            while let r = remaining.popLast() {
                let edge = v ? r.maxX : r.maxY
                var lo = v ? r.minY : r.minX, hi = v ? r.maxY : r.maxX
                while let i = remaining.firstIndex(where: {
                    Self.same(v ? $0.maxX : $0.maxY, edge) &&
                    (v ? $0.minY : $0.minX) <= hi+0.00001 &&
                    (v ? $0.maxY : $0.maxX) >= lo-0.00001
                }) {
                    let s = remaining.remove(at:i)
                    lo = min(lo, v ? s.minY : s.minX)
                    hi = max(hi, v ? s.maxY : s.maxX)
                }
                result.append(Seam(id: result.count, vertical: v, edge: edge, start: lo, end: hi))
            }
        }
        return result
    }

    mutating func move(_ seam: Seam, to position: CGFloat) {
        let v = seam.vertical
        var near = [Int](), far = [Int]()
        var lo: CGFloat = 0, hi: CGFloat = 1
        for (i,r) in zones.enumerated() {
            guard (v ? r.maxY : r.maxX) > seam.start+0.00001,
                  (v ? r.minY : r.minX) < seam.end-0.00001 else { continue }
            let a = v ? r.minX : r.minY, b = v ? r.maxX : r.maxY
            if Self.same(b, seam.edge) { near.append(i); lo = max(lo, a + Self.minimum) }
            if Self.same(a, seam.edge) { far.append(i); hi = min(hi, b - Self.minimum) }
        }
        let p = min(hi, max(lo, position))
        for i in near {
            if v { zones[i].size.width = p-zones[i].minX }
            else { zones[i].size.height = p-zones[i].minY }
        }
        for i in far {
            let r = zones[i]
            if v { zones[i] = CGRect(x: p, y: r.minY, width: r.maxX-p, height: r.height) }
            else { zones[i] = CGRect(x: r.minX, y: p, width: r.width, height: r.maxY-p) }
        }
    }

    func hit(_ point: CGPoint, area: CGRect) -> Int? {
        guard area.width > 0, area.height > 0 else { return nil }
        let p = CGPoint(x: min(0.999999,max(0,(point.x-area.minX)/area.width)),
                        y: min(0.999999,max(0,(point.y-area.minY)/area.height)))
        return zones.firstIndex { $0.contains(p) }
    }

    static func frame(_ zone: CGRect, in area: CGRect, gap: CGFloat) -> CGRect {
        let space = max(0, min(gap, min(area.width, area.height) * minimum / 2)).rounded()
        let x = (area.minX + (area.width-space)*zone.minX).rounded()
        let y = (area.minY + (area.height-space)*zone.minY).rounded()
        let right = (area.minX + (area.width-space)*zone.maxX).rounded()
        let bottom = (area.minY + (area.height-space)*zone.maxY).rounded()
        return CGRect(x: x+space, y: y+space, width: right-x-space, height: bottom-y-space)
    }

    static func flip(_ r: CGRect, primaryHeight h: CGFloat) -> CGRect {
        CGRect(x:r.minX, y:h-r.maxY, width:r.width, height:r.height)
    }
}

enum Trigger: String, Codable, CaseIterable {
    case shift = "Shift", control = "Control", option = "Option"
}

struct Preferences: Codable, Equatable {
    var custom = [Layout]()
    var assignments = [String:String]()
    var trigger = Trigger.shift
    var gap: CGFloat = 8
    var shortcuts = false
    var all: [Layout] { Layout.presets + custom }
    func layout(for display: String) -> Layout {
        all.first { $0.id == assignments[display] } ?? Layout.presets[0]
    }
    mutating func remove(_ id: String) {
        custom.removeAll { $0.id == id }
        assignments = assignments.filter { $0.value != id }
    }
}

struct DragCheck {
    let initial: CGRect
    func moved(to now: CGRect) -> Bool {
        abs(initial.width-now.width) < 2 && abs(initial.height-now.height) < 2 &&
        max(abs(now.minX-initial.minX), abs(now.minY-initial.minY)) >= 3
    }
}

// Window-server geometry is available while a title-bar drag is in progress,
// even if the target app defers Accessibility requests until mouse-up.
struct WindowSnapshot {
    let number: UInt32
    let pid: Int32
    let frame: CGRect

    func moved(to other: WindowSnapshot) -> Bool {
        number == other.number && pid == other.pid && DragCheck(initial:frame).moved(to:other.frame)
    }

    func matches(_ rect: CGRect, tolerance: CGFloat = 8) -> Bool {
        abs(rect.minX-frame.minX) <= tolerance && abs(rect.minY-frame.minY) <= tolerance &&
        abs(rect.width-frame.width) <= tolerance && abs(rect.height-frame.height) <= tolerance
    }
}
