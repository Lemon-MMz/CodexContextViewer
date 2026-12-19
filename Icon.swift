import AppKit

let im = NSImage(size: NSSize(width: 1024, height: 1024))
im.lockFocus()
let box = NSBezierPath(roundedRect: NSRect(x: 80, y: 80, width: 864, height: 864), xRadius: 204, yRadius: 204)
NSGradient(
    starting: NSColor(srgbRed: 0.12, green: 0.22, blue: 0.33, alpha: 1),
    ending: NSColor(srgbRed: 0.035, green: 0.045, blue: 0.1, alpha: 1))!.draw(in: box, angle: -70)
for (r, c) in [(301, NSColor.systemTeal), (193, NSColor.systemBlue)] {
    let p = NSBezierPath()
    p.lineWidth = 78
    p.lineCapStyle = .round
    p.appendArc(
        withCenter: CGPoint(x: 512, y: 512), radius: CGFloat(r), startAngle: 90,
        endAngle: r == 301 ? 375 : 323)
    c.setStroke()
    p.stroke()
}
let line = NSBezierPath()
line.lineWidth = 52
line.lineCapStyle = .round
line.lineJoinStyle = .round
line.move(to: CGPoint(x: 435, y: 510))
for (x, y) in [(480, 510), (518, 589), (564, 426), (607, 510), (818, 510)] {
    line.line(to: CGPoint(x: x, y: y))
}
NSColor.white.setStroke()
line.stroke()
im.unlockFocus()
let src = im.cgImage(forProposedRect: nil, context: nil, hints: nil)!
try FileManager.default.createDirectory(atPath: "Viewer.iconset", withIntermediateDirectories: true)
for n in [16, 32, 128, 256, 512] {
    for s in [1, 2] {
        let a = n * s
        let ctx = CGContext(
            data: nil, width: a, height: a, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(src, in: CGRect(x: 0, y: 0, width: a, height: a))
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try rep.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: "Viewer.iconset/icon_\(n)x\(n)\(s==1 ? "":"@2x").png"))
    }
}
