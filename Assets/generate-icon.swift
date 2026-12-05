import AppKit
import CoreGraphics

// Reproducible vector drawing for the Evnia Control macOS application icon.
let size = 1024
let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                       bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
context.translateBy(x: 0, y: CGFloat(size))
context.scaleBy(x: 1, y: -1)
context.setAllowsAntialiasing(true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func gradient(_ colors: [CGColor], from: CGPoint, to: CGPoint, stops: [CGFloat]? = nil) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: stops)!
    context.drawLinearGradient(g, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func path(_ draw: (CGMutablePath) -> Void) -> CGPath {
    let p = CGMutablePath(); draw(p); return p
}
func fillGradient(_ p: CGPath, colors: [CGColor], from: CGPoint, to: CGPoint) {
    context.saveGState(); context.addPath(p); context.clip(); gradient(colors, from: from, to: to); context.restoreGState()
}
func halo(_ hex: UInt32, center: CGPoint, radius: CGFloat, alpha: CGFloat) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(hex, alpha), color(hex, 0)] as CFArray, locations: [0,1])!
    context.drawRadialGradient(g, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
}

let tile = CGPath(roundedRect: CGRect(x: 80, y: 80, width: 864, height: 864), cornerWidth: 185, cornerHeight: 185, transform: nil)
context.saveGState()
context.setShadow(offset: CGSize(width: 0, height: 20), blur: 34, color: color(0x000000, 0.23))
context.addPath(tile); context.setFillColor(color(0x111521)); context.fillPath()
context.restoreGState()
fillGradient(tile, colors: [color(0x303748),color(0x121725),color(0x090C15)], from: CGPoint(x: 280,y: 80),to: CGPoint(x: 680,y: 944))
context.saveGState(); context.addPath(tile); context.clip()
halo(0x15DBDC,center:CGPoint(x:280,y:470),radius:340,alpha:0.34)
halo(0x8955FC,center:CGPoint(x:645,y:390),radius:365,alpha:0.43)
halo(0xFA64D8,center:CGPoint(x:780,y:540),radius:280,alpha:0.28)
context.restoreGState()
context.addPath(tile); context.setStrokeColor(color(0xFFFFFF,0.12)); context.setLineWidth(2); context.strokePath()

// Metallic stem and foot, drawn behind the curved display.
let stem = path { p in
    p.move(to: CGPoint(x:474,y:575)); p.addLine(to:CGPoint(x:550,y:575))
    p.addCurve(to:CGPoint(x:576,y:747),control1:CGPoint(x:546,y:660),control2:CGPoint(x:554,y:714))
    p.addQuadCurve(to:CGPoint(x:448,y:747),control:CGPoint(x:512,y:769))
    p.addCurve(to:CGPoint(x:474,y:575),control1:CGPoint(x:470,y:714),control2:CGPoint(x:478,y:660)); p.closeSubpath()
}
fillGradient(stem, colors:[color(0xF8FBFF),color(0x9FAEBE),color(0xDBE4EF)],from:CGPoint(x:450,y:665),to:CGPoint(x:574,y:685))
let foot = path { p in
    p.move(to:CGPoint(x:403,y:742)); p.addQuadCurve(to:CGPoint(x:621,y:742),control:CGPoint(x:512,y:723))
    p.addQuadCurve(to:CGPoint(x:654,y:774),control:CGPoint(x:651,y:748))
    p.addQuadCurve(to:CGPoint(x:370,y:774),control:CGPoint(x:512,y:806))
    p.addQuadCurve(to:CGPoint(x:403,y:742),control:CGPoint(x:373,y:748)); p.closeSubpath()
}
context.saveGState(); context.setShadow(offset: CGSize(width:0,height:12),blur:18,color:color(0x000000,0.35))
context.addPath(foot); context.setFillColor(color(0xA6B4C6)); context.fillPath(); context.restoreGState()
fillGradient(foot,colors:[color(0xF6FAFF),color(0x9DAEBE)],from:CGPoint(x:512,y:735),to:CGPoint(x:512,y:790))

let bezel = path { p in
    p.move(to:CGPoint(x:174,y:315))
    p.addQuadCurve(to:CGPoint(x:850,y:315),control:CGPoint(x:512,y:375))
    p.addQuadCurve(to:CGPoint(x:872,y:337),control:CGPoint(x:871,y:311))
    p.addLine(to:CGPoint(x:872,y:583))
    p.addQuadCurve(to:CGPoint(x:852,y:607),control:CGPoint(x:872,y:605))
    p.addQuadCurve(to:CGPoint(x:172,y:607),control:CGPoint(x:512,y:679))
    p.addQuadCurve(to:CGPoint(x:152,y:583),control:CGPoint(x:152,y:605))
    p.addLine(to:CGPoint(x:152,y:337))
    p.addQuadCurve(to:CGPoint(x:174,y:315),control:CGPoint(x:152,y:311)); p.closeSubpath()
}
context.saveGState(); context.setShadow(offset: CGSize(width:0,height:20),blur:28,color:color(0x000000,0.42))
context.addPath(bezel); context.setFillColor(color(0xE7F0FA)); context.fillPath(); context.restoreGState()
fillGradient(bezel,colors:[color(0xFFFFFF),color(0xD5DFEB),color(0xA9BDCF)],from:CGPoint(x:512,y:315),to:CGPoint(x:512,y:650))
let screen = path { p in
    p.move(to:CGPoint(x:174,y:335)); p.addQuadCurve(to:CGPoint(x:850,y:335),control:CGPoint(x:512,y:395))
    p.addLine(to:CGPoint(x:850,y:581)); p.addQuadCurve(to:CGPoint(x:174,y:581),control:CGPoint(x:512,y:650)); p.closeSubpath()
}
fillGradient(screen,colors:[color(0x162439),color(0x090F21)],from:CGPoint(x:220,y:350),to:CGPoint(x:790,y:630))
context.saveGState(); context.addPath(screen); context.clip()
halo(0x00DBDA,center:CGPoint(x:205,y:518),radius:260,alpha:0.66)
halo(0x6555FF,center:CGPoint(x:650,y:475),radius:300,alpha:0.6)
halo(0xF25BD6,center:CGPoint(x:850,y:435),radius:210,alpha:0.66)
let ribbon = path { p in
    p.move(to:CGPoint(x:140,y:530))
    p.addCurve(to:CGPoint(x:890,y:417),control1:CGPoint(x:403,y:313),control2:CGPoint(x:558,y:660))
    p.addLine(to:CGPoint(x:890,y:514))
    p.addCurve(to:CGPoint(x:140,y:604),control1:CGPoint(x:582,y:717),control2:CGPoint(x:342,y:396)); p.closeSubpath()
}
fillGradient(ribbon,colors:[color(0x44F1CF),color(0x24CBE7),color(0x6571FF),color(0xC169FF),color(0xF58FD9)],from:CGPoint(x:170,y:470),to:CGPoint(x:870,y:560))
let glint = path { p in
    p.move(to:CGPoint(x:145,y:531))
    p.addCurve(to:CGPoint(x:888,y:419),control1:CGPoint(x:403,y:316),control2:CGPoint(x:557,y:659))
}
context.addPath(glint); context.setStrokeColor(color(0xFFFFFF,0.30)); context.setLineWidth(3); context.strokePath()
context.restoreGState()
context.addPath(screen); context.setStrokeColor(color(0x000000,0.55)); context.setLineWidth(2); context.strokePath()
// A small power indicator preserves the clean silhouette at Dock sizes.
context.setFillColor(color(0x54DBE0)); context.fillEllipse(in:CGRect(x:506,y:630,width:12,height:5))

let output = CommandLine.arguments.dropFirst().first ?? "Assets/AppIcon.png"
let image = context.makeImage()!
let bitmap = NSBitmapImageRep(cgImage:image)
try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:output))
