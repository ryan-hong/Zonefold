import Foundation
import CoreGraphics

var count = 0
func check(_ ok: Bool, line: Int = #line) {
    precondition(ok,"Failed at line \(line)")
    count += 1
}
let areas = [CGRect(x:0,y:24,width:1728,height:1024), CGRect(x:-1920,y:-280,width:1920,height:1055),
             CGRect(x:200,y:-1200,width:1080,height:1170),CGRect(x:1728,y:140,width:1439,height:877)]
for base in Layout.presets {
    check(base.valid)
    for area in areas {
        check(Layout.flip(Layout.flip(area,primaryHeight:1100),primaryHeight:1100) == area)
        for gap in [CGFloat(0),8,17,32] {
            let cells = base.zones.map { Layout.frame($0,in:area,gap:gap) }
            for (i,r) in cells.enumerated() {
                check(r.width > 0 && r.height > 0 && area.contains(r))
                check(base.hit(CGPoint(x:r.midX,y:r.midY),area:area) == i)
                for other in cells.prefix(i) {
                    check(!other.intersects(r) || other.intersection(r).width*other.intersection(r).height == 0)
                }
            }
            let union = cells.reduce(CGRect.null) { $0.union($1) }
            check(union == area.insetBy(dx:gap,dy:gap))
        }
    }
    for s in base.seams {
        for p in [-1.0,0.22,0.5,0.92,1.3] {
            var layout = base
            layout.move(s,to:p)
            check(layout.valid)
        }
    }
    for i in base.zones.indices {
        for v in [true,false] {
            var layout = base
            if let new = layout.split(i,vertical:v) {
                check(layout.valid)
                let pair = layout.zones.indices.first { layout.canMerge(new,$0) && base.zones[i].insetBy(dx:-0.00001,dy:-0.00001).contains(layout.zones[new].union(layout.zones[$0])) }
                check(pair != nil)
                _ = layout.merge(new,pair!)
                check(layout.valid)
            }
        }
    }
}
var prefs = Preferences()
var copy = Layout.presets[0]
copy.id = "mine"
copy.move(copy.seams[0],to:0.71)
prefs.custom = [copy]
prefs.assignments = ["A":"mine","B":"stack"]
let data = try JSONEncoder().encode(prefs)
let decoded = try JSONDecoder().decode(Preferences.self,from:data)
check(prefs == decoded && decoded.layout(for:"A") == copy)
prefs.remove("mine")
check(prefs.layout(for:"A").id == "halves" && prefs.layout(for:"B").id == "stack")
let start = CGRect(x:10,y:12,width:400,height:250)
let drag = DragCheck(initial:start)
check(!drag.moved(to:start))
check(!drag.moved(to:start.insetBy(dx:10,dy:10)))
check(drag.moved(to:start.offsetBy(dx:-60,dy:50)))
check(!drag.moved(to:start.offsetBy(dx:1,dy:1)))

let captured = WindowSnapshot(number:88,pid:123,frame:start)
let shifted = start.offsetBy(dx:340,dy:57)
check(captured.moved(to:WindowSnapshot(number:88,pid:123,frame:shifted)))
check(!captured.moved(to:WindowSnapshot(number:88,pid:124,frame:shifted)))
check(!captured.moved(to:WindowSnapshot(number:89,pid:123,frame:shifted)))
check(!captured.moved(to:captured))
check(!captured.moved(to:WindowSnapshot(number:88,pid:123,frame:start.insetBy(dx:20,dy:20))))
check(captured.matches(start.offsetBy(dx:1,dy:2)))
check(!captured.matches(shifted))
let focus = Layout.presets.first { $0.id == "focus" }!
let wide = CGRect(x:0,y:30,width:3840,height:1570)
for x in [0,959,960,1920,2879,2880,3839] {
    let expected = x < 960 ? 0 : x < 2880 ? 1 : 2
    let pt = CGPoint(x:x,y:131)
    check(focus.hit(pt,area:wide) == expected)
    check(Layout.frame(focus.zones[expected],in:wide,gap:0).contains(pt))
}
print("Passed \(count) checks")
