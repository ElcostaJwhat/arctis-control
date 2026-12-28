// Builds the README images from panel snapshots taken with
// `ArctisControl --demo --window [--settings] --snapshot <file>`.
// Usage: swift scripts/make-screenshots.swift <overview.png> <settings.png> <out dir>
import AppKit

let args = CommandLine.arguments
let overview = NSImage(contentsOfFile: args[1])!, settings = NSImage(contentsOfFile: args[2])!
let out = URL(fileURLWithPath: args[3])

func save(_ size: NSSize, _ name: String, draw: () -> Void) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    try! rep.representation(using: .png, properties: [:])!.write(to: out.appendingPathComponent(name))
}

/// The panel as macOS shows it: dark rounded card, hairline border, soft shadow
func drawPanel(_ img: NSImage, in rect: NSRect, radius: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    shadow.shadowBlurRadius = radius * 1.6
    shadow.shadowOffset = NSSize(width: 0, height: -radius * 0.5)
    shadow.set()
    let card = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    NSColor(calibratedRed: 0.13, green: 0.13, blue: 0.145, alpha: 1).setFill()
    card.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    card.addClip()
    img.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.withAlphaComponent(0.12).setStroke()
    card.lineWidth = max(1, radius / 12)
    card.stroke()
}

// Single panels with transparent margins (for the README and the website)
for (img, name) in [(overview, "overview.png"), (settings, "settings.png")] {
    let s = img.representations[0]
    let w = CGFloat(s.pixelsWide), h = CGFloat(s.pixelsHigh), m: CGFloat = 60
    save(NSSize(width: w + 2 * m, height: h + 2 * m), name) {
        drawPanel(img, in: NSRect(x: m, y: m, width: w, height: h), radius: 20)
    }
}

print("images written to \(out.path)")
