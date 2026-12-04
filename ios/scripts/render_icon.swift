// Passby logosunu PNG olarak üretir (AppIcon + açılış ekranı logosu).
// Kullanım: swift ios/scripts/render_icon.swift ios/Passby/Resources/Assets.xcassets [mac-vitrin/icon.png]
//
// Geometri, uygulamadaki PassbyMark.swift ile birebir aynıdır (100x100 birim):
// "P" gövdesi + göbek yayı + sağa yayılan iki sinyal dalgası.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let night: UInt32 = 0x0E0E12
let nightLight: UInt32 = 0x23232C
let red: UInt32 = 0xFF3D2E
let white: UInt32 = 0xFFFFFF

/// Yayı, y ekseni aşağı bakan koordinatlarda örnekleyerek çizer (açı 0 = sağ, -90 = yukarı).
func addArc(_ ctx: CGContext, cx: CGFloat, cy: CGFloat, r: CGFloat, from a0: CGFloat, to a1: CGFloat, continuing: Bool = false) {
    let steps = 120
    for i in 0...steps {
        let a = (a0 + (a1 - a0) * CGFloat(i) / CGFloat(steps)) * .pi / 180
        let p = CGPoint(x: cx + r * cos(a), y: cy + r * sin(a))
        if i == 0 && !continuing { ctx.move(to: p) } else { ctx.addLine(to: p) }
    }
}

/// İşareti `rect` içine (100 birimlik kare) çizer: harf `color`, dalgalar `waves` renginde.
func drawMark(_ ctx: CGContext, in rect: CGRect, color: UInt32, waves: UInt32) {
    let s = rect.width / 100
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.minY)
    ctx.scaleBy(x: s, y: s)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // Gövde + göbek (P)
    ctx.setStrokeColor(rgb(color))
    ctx.setLineWidth(12)
    ctx.move(to: CGPoint(x: 24, y: 74))
    ctx.addLine(to: CGPoint(x: 24, y: 26))
    ctx.addLine(to: CGPoint(x: 34, y: 26))
    addArc(ctx, cx: 34, cy: 45, r: 19, from: -90, to: 90, continuing: true)
    ctx.addLine(to: CGPoint(x: 24, y: 64))
    ctx.strokePath()

    // Sinyal dalgaları
    ctx.setStrokeColor(rgb(waves))
    ctx.setLineWidth(8)
    addArc(ctx, cx: 34, cy: 45, r: 33, from: -38, to: 38)
    ctx.strokePath()
    ctx.setStrokeColor(rgb(waves, 0.55))
    addArc(ctx, cx: 34, cy: 45, r: 45, from: -32, to: 32)
    ctx.strokePath()
    ctx.restoreGState()
}

func makeContext(_ size: Int) -> CGContext {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    // Üst-sol orijinli (y aşağı) koordinat sistemi
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: 1, y: -1)
    return ctx
}

func write(_ ctx: CGContext, to url: URL) {
    let image = ctx.makeImage()!
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
    print("✓ \(url.path)")
}

func fillBackground(_ ctx: CGContext, size: CGFloat) {
    let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
        colors: [rgb(nightLight), rgb(night)] as CFArray,
        locations: [0, 1]
    )!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: size * 0.4, y: size), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

let assets = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

// 1) AppIcon — tam dolu kare (iOS köşeleri kendisi yuvarlar)
do {
    let size = 1024
    let ctx = makeContext(size)
    fillBackground(ctx, size: CGFloat(size))
    let inset = CGFloat(size) * 0.12
    drawMark(ctx, in: CGRect(x: inset, y: inset, width: CGFloat(size) - inset * 2, height: CGFloat(size) - inset * 2), color: white, waves: red)
    write(ctx, to: assets.appendingPathComponent("AppIcon.appiconset/AppIcon.png"))
}

// 2) macOS ikonu (Passby Vitrin) — Apple ızgarası: 1024 tuvalde 824'lük yuvarlatılmış kare
if CommandLine.arguments.count > 2 {
    let size = 1024
    let ctx = makeContext(size)
    let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
    ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 185, cornerHeight: 185, transform: nil))
    ctx.clip()
    fillBackground(ctx, size: CGFloat(size))
    drawMark(ctx, in: rect.insetBy(dx: 99, dy: 99), color: white, waves: red)
    write(ctx, to: URL(fileURLWithPath: CommandLine.arguments[2]))
}

// 3) Açılış ekranı logosu — yuvarlatılmış kare, şeffaf köşeler (@3x, 96pt)
do {
    let size = 288
    let ctx = makeContext(size)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let path = CGPath(roundedRect: rect, cornerWidth: CGFloat(size) * 0.26, cornerHeight: CGFloat(size) * 0.26, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    fillBackground(ctx, size: CGFloat(size))
    let inset = CGFloat(size) * 0.12
    drawMark(ctx, in: rect.insetBy(dx: inset, dy: inset), color: white, waves: red)
    write(ctx, to: assets.appendingPathComponent("LaunchMark.imageset/LaunchMark.png"))
}
