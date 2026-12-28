// Draws the Arctis Control icon (1024×1024 PNG).
// Usage: swift scripts/make-icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.dropFirst().first ?? "icon.png"

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

// macOS-style squircle: 824 px, centered, with a shadow
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 28, color: NSColor.black.withAlphaComponent(0.35).cgColor)
rgb(0x1A1033).setFill()
shape.fill()
ctx.restoreGState()

// Background: graphite
ctx.saveGState()
shape.addClip()
NSGradient(colors: [rgb(0x17181B), rgb(0x3A3C42)], atLocations: [0, 1], colorSpace: .sRGB)!.draw(in: tile, angle: 90)

// Volume dial: a 270° track, filled to three quarters with an orange gradient
let center = CGPoint(x: 512, y: 512), radius: CGFloat = 285, width: CGFloat = 50
func arc(from start: CGFloat, to end: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.addArc(center: center, radius: radius, startAngle: start * .pi / 180, endAngle: end * .pi / 180, clockwise: true)
    return p
}
ctx.setLineCap(.round)
ctx.setLineWidth(width)
ctx.setStrokeColor(rgb(0xFFFFFF, 0.12).cgColor)
ctx.addPath(arc(from: 225, to: -45))
ctx.strokePath()
ctx.saveGState()
ctx.addPath(arc(from: 225, to: 20))
ctx.replacePathWithStrokedPath()
ctx.clip()
NSGradient(colors: [rgb(0xFF4B1F), rgb(0xFF8A1F), rgb(0xFFC13B)])!.draw(in: tile, angle: 35)
ctx.restoreGState()

// White headphones (SF Symbol) in the middle
let config = NSImage.SymbolConfiguration(pointSize: 400, weight: .medium).applying(.init(paletteColors: [.white]))
if let symbol = NSImage(systemSymbolName: "headphones", accessibilityDescription: nil)?.withSymbolConfiguration(config) {
    let s = symbol.size
    let scale = 330 / max(s.width, s.height)
    let w = s.width * scale, h = s.height * scale
    ctx.setShadow(offset: CGSize(width: 0, height: -6), blur: 18, color: NSColor.black.withAlphaComponent(0.4).cgColor)
    symbol.draw(in: CGRect(x: (size - w) / 2, y: (size - h) / 2, width: w, height: h))
}

// Glossy highlight at the top
ctx.setShadow(offset: .zero, blur: 0, color: nil)
NSGradient(colors: [NSColor.white.withAlphaComponent(0.08), NSColor.white.withAlphaComponent(0)])!
    .draw(in: CGRect(x: tile.minX, y: tile.midY, width: tile.width, height: tile.height / 2), angle: -90)
ctx.restoreGState()

// Thin border
rgb(0xFFFFFF, 0.12).setStroke()
shape.lineWidth = 3
shape.stroke()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Icona salvata in \(out)")
