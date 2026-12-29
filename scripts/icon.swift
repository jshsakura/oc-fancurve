// swift scripts/icon.swift out.iconset : draws the app icon at every size iconutil needs.
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    func rgb(_ h: Int, _ a: CGFloat = 1) -> NSColor {
        NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
    }
    // Plate on Apple's 824pt grid.
    let plate = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(colors: [rgb(0x0E1626), rgb(0x2B3F63)])!.draw(in: plate, angle: 90)
    NSGraphicsContext.saveGraphicsState()
    plate.addClip()
    NSGradient(colors: [rgb(0xFFFFFF, 0.16), rgb(0xFFFFFF, 0)])!
        .draw(in: NSBezierPath(ovalIn: NSRect(x: -60, y: 560, width: 1144, height: 700)), angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    // Dial: 270° from lower left, clockwise, cool to hot. Thicker when tiny.
    let c = NSPoint(x: 512, y: 490), r = 270.0, w = px <= 32 ? 100.0 : 74.0
    func arc(_ from: Double, _ to: Double, _ color: NSColor, cap: NSBezierPath.LineCapStyle) {
        let p = NSBezierPath()
        p.appendArc(withCenter: c, radius: r, startAngle: 225 - 270 * from, endAngle: 225 - 270 * to, clockwise: true)
        p.lineWidth = w; p.lineCapStyle = cap; color.setStroke(); p.stroke()
    }
    arc(0, 1, rgb(0xFFFFFF, 0.14), cap: .round)
    let ramp = NSGradient(colors: [rgb(0x4DE8C2), rgb(0x35C3FF), rgb(0xFFC24A), rgb(0xFF6A3D)])!
    let value = 0.72, steps = 240
    arc(0, 0.002, ramp.interpolatedColor(atLocation: 0), cap: .round)
    arc(value - 0.002, value, ramp.interpolatedColor(atLocation: 1), cap: .round)
    for i in 0..<steps {
        let a = value * Double(i) / Double(steps), b = min(value, value * (Double(i) + 1.6) / Double(steps))
        arc(a, b, ramp.interpolatedColor(atLocation: CGFloat(i) / CGFloat(steps - 1)), cap: .butt)
    }
    // Needle, tapered, pointing at the value.
    let ang = (225 - 270 * value) * .pi / 180, len = 176.0, half = px <= 32 ? 40.0 : 27.0
    let n = NSBezierPath()
    n.move(to: NSPoint(x: c.x + len * cos(ang), y: c.y + len * sin(ang)))
    n.line(to: NSPoint(x: c.x + half * cos(ang + .pi / 2), y: c.y + half * sin(ang + .pi / 2)))
    n.line(to: NSPoint(x: c.x + half * cos(ang - .pi / 2), y: c.y + half * sin(ang - .pi / 2)))
    n.close()
    n.lineWidth = 14; n.lineJoinStyle = .round
    NSColor.white.set(); n.fill(); n.stroke()
    let hub = px <= 32 ? 62.0 : 48.0
    NSBezierPath(ovalIn: NSRect(x: c.x - hub, y: c.y - hub, width: hub * 2, height: hub * 2)).fill()
    return rep.representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: dir.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: dir.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
