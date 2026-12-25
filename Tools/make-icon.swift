import AppKit
import CoreGraphics

// App icon: a calm blue (purple until 0.2.1; his pick 25 Dec 2026) with a gentle light-to-deep fall, and ONE white hand-drawn symbol — a wristband seen
// from the side (an open ellipse on top, its lower rim below, two small ties). 24-point grid, round ends,
// no fill, opaque (TestFlight refuses transparency). Hand-drawn, because Apple's licence does not allow SF Symbols
// in app icons.   Run from the repo:  swift Tools/make-icon.swift
let top = CGColor(red: 0x3D / 255.0, green: 0x7B / 255.0, blue: 0xF2 / 255.0, alpha: 1)
let bottom = CGColor(red: 0x1E / 255.0, green: 0x54 / 255.0, blue: 0xD6 / 255.0, alpha: 1)
func symbol(_ ctx: CGContext) {
    // The upper rim: a slightly uneven ellipse, as if drawn by hand.
    let a = CGMutablePath()
    a.move(to: CGPoint(x: 3.2, y: 11.3))
    a.addCurve(to: CGPoint(x: 12.1, y: 6.9), control1: CGPoint(x: 3.4, y: 8.6), control2: CGPoint(x: 7.4, y: 6.8))
    a.addCurve(to: CGPoint(x: 20.9, y: 11.4), control1: CGPoint(x: 16.9, y: 7.0), control2: CGPoint(x: 20.8, y: 8.9))
    a.addCurve(to: CGPoint(x: 12.0, y: 15.6), control1: CGPoint(x: 21.0, y: 14.0), control2: CGPoint(x: 16.8, y: 15.7))
    a.addCurve(to: CGPoint(x: 3.2, y: 11.3), control1: CGPoint(x: 7.0, y: 15.5), control2: CGPoint(x: 3.0, y: 13.9))
    ctx.addPath(a)
    // The lower rim: the band's width.
    let b = CGMutablePath()
    b.move(to: CGPoint(x: 3.25, y: 11.9))
    b.addCurve(to: CGPoint(x: 3.5, y: 14.6), control1: CGPoint(x: 3.1, y: 12.8), control2: CGPoint(x: 3.2, y: 13.8))
    b.addCurve(to: CGPoint(x: 12.1, y: 18.6), control1: CGPoint(x: 4.3, y: 16.9), control2: CGPoint(x: 7.9, y: 18.6))
    b.addCurve(to: CGPoint(x: 20.6, y: 14.5), control1: CGPoint(x: 16.4, y: 18.6), control2: CGPoint(x: 19.9, y: 16.8))
    b.addCurve(to: CGPoint(x: 20.85, y: 12.0), control1: CGPoint(x: 20.9, y: 13.7), control2: CGPoint(x: 20.95, y: 12.8))
    ctx.addPath(b)
    ctx.setLineWidth(1.9); ctx.strokePath()
}
func draw(size: Int) -> CGImage {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let g = CGGradient(colorsSpace: cs, colors: [top, bottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: CGFloat(size)), end: CGPoint(x: 0, y: 0), options: [])
    let s = CGFloat(size) * 0.80 / 24, off = (CGFloat(size) - 24 * s) / 2
    ctx.translateBy(x: off, y: CGFloat(size) - off); ctx.scaleBy(x: s, y: -s)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    ctx.setLineCap(.round); ctx.setLineJoin(.round)
    symbol(ctx)
    return ctx.makeImage()!
}
let dir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("App/Resources/Assets.xcassets/AppIcon.appiconset")
try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
try! NSBitmapImageRep(cgImage: draw(size: 1024)).representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent("icon-1024.png"))
print("wrote icon to", dir.path)
