import AppKit
let app = NSApplication.shared
let bounds = CGRect(x:0,y:0,width:960,height:392)
let sample: [String:Any] = [
    kCGWindowNumber as String:NSNumber(value:181),
    kCGWindowOwnerPID as String:NSNumber(value:221),
    kCGWindowBounds as String:bounds.dictionaryRepresentation
]
let parsed = WindowSnapshot.read(sample)!
precondition(parsed.number == 181 && parsed.pid == 221 && parsed.frame == bounds)
let view = Preview(frame:bounds)
for preset in Layout.presets {
    view.cells = preset.zones.map { Layout.frame($0,in:bounds,gap:0) }
    for (i,r) in view.cells.enumerated() {
        view.selection = r
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(bounds.width),pixelsHigh:Int(bounds.height),
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.translateBy(x:0,y:bounds.height)
        ctx.scaleBy(x:1,y:-1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:true)
        view.draw(bounds)
        NSGraphicsContext.restoreGraphicsState()
        for (j,cell) in view.cells.enumerated() {
            let sample = rep.colorAt(x:Int(cell.minX+16),y:Int(cell.minY+18))!
            precondition(sample.alphaComponent > 0.1)
            precondition((sample.blueComponent > 0.5) == (i == j))
        }
        if preset.id == "focus" && i == 1 {
            try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/preview.png"))
        }
    }
}
print("Window metadata and all preset overlays passed")
