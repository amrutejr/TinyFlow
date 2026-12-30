import AppKit

let folder = URL(fileURLWithPath:CommandLine.arguments[1])
for base in [16,32,128,256,512] {
    for factor in 1...2 {
        let side = base * factor
        let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:side,pixelsHigh:side,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
        let scale = CGFloat(side)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
        let background = NSBezierPath(roundedRect:NSRect(x:72,y:72,width:880,height:880),xRadius:202,yRadius:202)
        NSGradient(starting:NSColor(srgbRed:0.11,green:0.24,blue:0.23,alpha:1),ending:NSColor(srgbRed:0.04,green:0.06,blue:0.10,alpha:1))!.draw(in:background,angle:-70)
        for (i,h) in [160,352,552,252,420,210,110].enumerated() {
            NSColor(srgbRed:0.34+CGFloat(i)*0.04,green:0.94,blue:0.76,alpha:1).setFill()
            NSBezierPath(roundedRect:NSRect(x:208+90*i,y:512-h/2,width:68,height:h),xRadius:34,yRadius:34).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(base)x\(base)" + (factor == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
    }
}
