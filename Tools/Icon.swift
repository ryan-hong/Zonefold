import AppKit
let directory = URL(fileURLWithPath:".build/Zonefold.iconset")
try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = points*scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)!
        let f = CGFloat(size)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:f,y:f)
        func tile(_ r: CGRect, _ radius: CGFloat, _ top: NSColor, _ bottom: NSColor) {
            let shape = NSBezierPath(roundedRect:r,xRadius:radius,yRadius:radius)
            NSGradient(starting:top,ending:bottom)!.draw(in:shape,angle:-90)
        }
        func rgb(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat)->NSColor {
            NSColor(srgbRed:r/255,green:g/255,blue:b/255,alpha:1)
        }
        tile(CGRect(x:90,y:90,width:844,height:844),192,rgb(30,65,109),rgb(9,20,45))
        tile(CGRect(x:201,y:211,width:320,height:602),58,rgb(235,255,255),rgb(71,201,255))
        tile(CGRect(x:562,y:533,width:261,height:280),54,rgb(94,224,255),rgb(41,161,250))
        tile(CGRect(x:562,y:211,width:261,height:280),54,rgb(50,145,250),rgb(66,85,222))
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appendingPathComponent(name))
    }
}

// Package the PNG renditions directly so the build also works without icon services.
func chunk(_ type: String, _ payload: Data) -> Data {
    var result = Data(type.utf8)
    var length = UInt32(payload.count + 8).bigEndian
    withUnsafeBytes(of:&length) { result.append(contentsOf:$0) }
    result.append(payload)
    return result
}

// Apple's small 1x renditions use separate alpha, red, green and blue planes.
// ICNS uses 0...127 for literal blocks and 128...255 for runs of 3...130 bytes.
func packed(_ bytes: [UInt8]) -> Data {
    var data = Data()
    var index = 0
    func count(at i: Int) -> Int {
        var n = 1
        while i+n < bytes.count && n < 130 && bytes[i+n] == bytes[i] { n += 1 }
        return n
    }
    while index < bytes.count {
        let n = count(at:index)
        if n >= 3 {
            data.append(UInt8(n+125))
            data.append(bytes[index])
            index += n
        } else {
            let start = index
            repeat { index += 1 }
            while index < bytes.count && index-start < 128 && count(at:index) < 3
            data.append(UInt8(index-start-1))
            data.append(contentsOf:bytes[start..<index])
        }
    }
    return data
}

func smallIcon(_ png: Data) -> Data {
    let rep = NSBitmapImageRep(data:png)!
    var channels = Array(repeating:[UInt8](),count:4)
    for y in 0..<rep.pixelsHigh {
        for x in 0..<rep.pixelsWide {
            let c = rep.colorAt(x:x,y:y)!.usingColorSpace(.sRGB)!
            for (i,v) in [c.alphaComponent,c.redComponent,c.greenComponent,c.blueComponent].enumerated() {
                channels[i].append(UInt8(clamping:Int((255*v).rounded())))
            }
        }
    }
    var data = Data("ARGB".utf8)
    for channel in channels { data.append(packed(channel)) }
    return data
}

var icons = Data()
for (points, standard, retina) in [(16,"ic04","ic11"), (32,"ic05","ic12"), (128,"ic07","ic13"), (256,"ic08","ic14"), (512,"ic09","ic10")] {
    for (suffix, type) in [("",standard),("@2x",retina)] {
        let file = directory.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        let png = try Data(contentsOf:file)
        icons.append(chunk(type, (type == "ic04" || type == "ic05") ? smallIcon(png) : png))
    }
}
let output = URL(fileURLWithPath:".build/ZonefoldApp.icns")
try chunk("icns", icons).write(to:output)

// Decode the same resource that ships in the bundle. Verify that macOS can
// read every scale and that the tile colors and transparent border survived.
let image = NSImage(contentsOf:output)!
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let px = points*scale
        guard let rep = image.representations.first(where:{
            $0.pixelsWide == px && $0.pixelsHigh == px && $0.size.width == CGFloat(points)
        }) as? NSBitmapImageRep else { fatalError("Missing icon at \(points) pt, \(scale)x") }
        precondition(rep.colorAt(x:0,y:0)!.alphaComponent < 0.02)
        let tile = rep.colorAt(x:px/3,y:px/2)!.usingColorSpace(.sRGB)!
        precondition(tile.alphaComponent > 0.98 && tile.blueComponent > 0.8 && tile.greenComponent > 0.6)
    }
}
print("All ten app icon sizes passed")
