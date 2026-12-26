import AppKit
let pixels = 1024
let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:bitmap)
func color(_ rgb:Int) -> NSColor {
    NSColor(srgbRed:CGFloat(rgb >> 16)/255, green:CGFloat((rgb >> 8)&255)/255, blue:CGFloat(rgb&255)/255,alpha:1)
}
func shape(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
}
let panel=shape(100,100,824,824,189)
NSGradient(colors:[color(0x213049),color(0x0c111d),color(0x040813)])!.draw(in:panel,angle:-74)
panel.lineWidth=5
color(0x334766).setStroke()
panel.stroke()
for (x,y,h,up):(CGFloat,CGFloat,CGFloat,Bool) in [(305,314,184,true),(512,382,209,false),(719,503,216,true)] {
    let top=color(up ? 0x94efff : 0xffcd77), bottom=color(up ? 0x00ace9 : 0xff7a31)
    top.setFill()
    shape(x-13,y-74,26,h+148,13).fill()
    let body=shape(x-64,y,128,h,26)
    NSGradient(starting:top,ending:bottom)!.draw(in:body,angle:-90)
}
try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
