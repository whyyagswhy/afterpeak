// Original vector artwork. Render oversize, then downsample each ICNS representation.
import AppKit

let side = 2048
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
let graphics = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.current = graphics
let ctx = graphics.cgContext
ctx.scaleBy(x: 2, y: 2)
ctx.translateBy(x: 0, y: 1024)
ctx.scaleBy(x: 1, y: -1)
typealias P = CGPoint

func color(_ rgb: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8) & 255)/255,
            blue: CGFloat(rgb & 255)/255, alpha: a)
}

func gradient(_ path: CGPath, _ colors: [Int], _ a: P, _ b: P) {
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                          colors: colors.map { color($0) } as CFArray, locations: nil)!
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(grad, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}
func shadow(_ path: CGPath, _ offset: CGSize, _ blur: CGFloat, _ alpha: CGFloat) {
    ctx.saveGState()
    ctx.setShadow(offset: offset, blur: blur, color: color(0x210f04, alpha))
    ctx.addPath(path)
    ctx.setFillColor(color(0x492512))
    ctx.fillPath()
    ctx.restoreGState()
}
func rim(_ path: CGPath, _ width: Double, _ rgb: Int, _ opacity: Double) {
    ctx.setLineWidth(width)
    ctx.addPath(path)
    ctx.setStrokeColor(color(rgb,opacity))
    ctx.strokePath()
}
func tile(_ dy: CGFloat, _ inset: CGFloat = 0) -> CGPath {
    let p = CGMutablePath()
    let r = 412 - inset
    let c = 512.0
    let q = c - r, w = c + r, k = r * 0.52, u = k * 0.67
    p.move(to: P(x:q+k,y:q))
    p.addLine(to:P(x:w-k,y:q))
    p.addCurve(to:P(x:w,y:q+k), control1:P(x:w-k+u,y:q),control2:P(x:w,y:q+k-u))
    p.addLine(to:P(x:w,y:w-k))
    p.addCurve(to:P(x:w-k,y:w), control1:P(x:w,y:w-k+u), control2:P(x:w-k+u,y:w))
    p.addLine(to:P(x:q+k,y:w))
    p.addCurve(to:P(x:q,y:w-k), control1:P(x:q+k-u,y:w),control2:P(x:q,y:w-k+u))
    p.addLine(to:P(x:q,y:q+k))
    p.addCurve(to:P(x:q+k,y:q),control1:P(x:q,y:q+k-u),control2:P(x:q+k-u,y:q))
    p.closeSubpath()
    var t = CGAffineTransform(translationX: 0, y: dy)
    return p.copy(using: &t)!
}

let base = tile(0)
shadow(base, CGSize(width: 0,height: -20), 24, 0.29)
gradient(base,[0xf6f3de,0xbdb49e],P(x:190,y:160),P(x:795,y:915))
let top = tile(-7, 4)
gradient(top, [0xfffffb,0xf6f1de,0xe8e0c7], P(x:305,y:120),P(x:705,y:922))
rim(top, 3, 0xffffff, 0.8)

func contour(_ level: Int, _ drop: CGFloat = 0) -> CGPath {
    let path = CGMutablePath()
    let t = CGFloat(level) / 5
    let rx = 336 - t * 251
    let ry = 210 - t * 153
    for i in 0..<240 {
        let a = Double(i) * Double.pi / 120
        let radius = 0.993 + (0.084 - 0.05*t)*sin(3*a + 1.8*t) + (0.08-0.05*t)*cos(5*a - 0.4*t)
            + (0.045-0.015*t)*sin(7*a + t)
        let x = radius*cos(a)*rx
        let y = radius*sin(a)*ry
        let at = P(x: 502 + x + 41*t, y: 603 - 207*t + y + drop - x*0.125)
        if i == 0 {path.move(to:at)} else {path.addLine(to:at)}
    }
    path.closeSubpath()
    return path
}

let palette = [
    [0x55c0ae,0x1f8d83,0x11605c,0x074340],
    [0x91c98d,0x51a776,0x33774f,0x194b39],
    [0xf3dd73,0xe8b93e,0xd69127,0x9f5d1a],
    [0xffc952,0xff9827,0xe96b14,0xab3d10],
    [0xff9632,0xff611c,0xe34209,0xa3280b],
    [0xff7038,0xf94019,0xd6280b,0x951606]
]
for (i, colors) in palette.enumerated() {
    let z = CGFloat(i)/5
    let path = contour(i)
    let foot = contour(i,34)
    let mid = 603 - 207*z
    shadow(foot, CGSize(width: 3,height: -21), 24, i == 0 ? 0.4:0.53)
    let band = CGMutablePath()
    for k in 0...34 {band.addPath(contour(i,CGFloat(k)))}
    gradient(band,[colors[2],colors[3],colors[2],colors[3]],P(x:180+200*z,y:mid),P(x:750-130*z,y:mid+110))
    gradient(path,[colors[0],colors[1],colors[2]],P(x:330+125*z,y:mid-158+111*z),P(x:675-62*z,y:mid+197-125*z))
    rim(path,2.7,0xfff6d0,0.65)
}
let pole = CGMutablePath()
pole.move(to: P(x:544,y:385)); pole.addLine(to:P(x:544,y:237))
let cap = CGPath(ellipseIn: CGRect(x:495,y:190,width:98,height:98), transform:nil)
ctx.setLineCap(.round)
rim(pole,18,0x632714,0.35)
rim(pole,13,0xfffcf2,1)
shadow(cap,CGSize(width:1,height:-8),11,0.35)
gradient(cap,[0xffffff,0xfdf8ec,0xecd9bd],P(x:512,y:178),P(x:582,y:293))
let center = CGPath(ellipseIn:CGRect(x:518,y:213,width:52,height:52),transform:nil)
gradient(center,[0xa61b0b,0xff5416],P(x:530,y:212),P(x:555,y:267))
graphics.flushGraphics()
try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))
