// Draws the app icon: a dial perched under a notch. Usage: swift icon.swift <output.iconset>
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 190, yRadius: 190)
    NSGradient(starting: NSColor(srgbRed: 0.36, green: 0.68, blue: 1, alpha: 1), ending: NSColor(srgbRed: 0.10, green: 0.33, blue: 0.86, alpha: 1))!.draw(in: tile, angle: -90)
    c.saveGState(); tile.addClip()
    NSColor.black.withAlphaComponent(0.85).setFill()
    NSBezierPath(roundedRect: NSRect(x: 372, y: 812, width: 280, height: 220), xRadius: 48, yRadius: 48).fill()
    c.restoreGState()
    let center = NSPoint(x: 512, y: 430)
    func arc(_ from: CGFloat, _ to: CGFloat, _ alpha: CGFloat) {
        let p = NSBezierPath(); p.appendArc(withCenter: center, radius: 215, startAngle: from, endAngle: to, clockwise: true)
        p.lineWidth = 58; p.lineCapStyle = .round; NSColor.white.withAlphaComponent(alpha).setStroke(); p.stroke()
    }
    arc(210, -30, 0.32); arc(210, 65, 1)
    NSColor.white.setStroke()
    let needle = NSBezierPath(); needle.move(to: center); needle.line(to: NSPoint(x: 512 + 135 * cos(65 * CGFloat.pi / 180), y: 430 + 135 * sin(65 * CGFloat.pi / 180)))
    needle.lineWidth = 44; needle.lineCapStyle = .round; needle.stroke()
    NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: 466, y: 384, width: 92, height: 92)).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] {
    try! draw(s).write(to: out.appendingPathComponent("icon_\(s)x\(s).png"))
    try! draw(s * 2).write(to: out.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
