import Cocoa
let path="build/AppIcon.iconset"
try FileManager.default.createDirectory(atPath:path,withIntermediateDirectories:true)
for n in [16,32,128,256,512] {
    for k in [1,2] {
        let size=n*k
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:bitmap)
        let scale=CGFloat(size)/1024
        NSGraphicsContext.current!.cgContext.scaleBy(x:scale,y:scale)
        let base=NSBezierPath(roundedRect:NSRect(x:90,y:90,width:844,height:844),xRadius:195,yRadius:195)
        NSGradient(starting:NSColor(srgbRed:0.12,green:0.68,blue:0.94,alpha:1),ending:NSColor(srgbRed:0.12,green:0.21,blue:0.71,alpha:1))!.draw(in:base,angle:-60)
        for (i,r) in [NSRect(x:225,y:236,width:282,height:552),NSRect(x:550,y:535,width:249,height:253),NSRect(x:550,y:236,width:249,height:253)].enumerated(){
            NSColor.white.withAlphaComponent([1,0.83,0.55][i]).setFill()
            NSBezierPath(roundedRect:r,xRadius:42,yRadius:42).fill()
        }
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"\(path)/icon_\(n)x\(n)\(k==2 ? "@2x":"").png"))
    }
}
