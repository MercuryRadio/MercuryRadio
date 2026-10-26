import AppKit

// Run from the repository root:
// swift -module-cache-path /tmp/mercury-badge-modules scripts/generate-readme-badges.swift
// Static, original neutral crystal-glass artwork; no web component or external image service required.
let output = URL(fileURLWithPath: "docs/badges", isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
let specs = [
    ("macos", "macOS 26+"),
    ("swift", "Swift 6"),
    ("interface", "SwiftUI + AppKit"),
    ("vibe-coded", "Vibe Coded")
]

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: r, green: g, blue: b, alpha: a)
}

func bitmap(size: NSSize, scale: CGFloat = 3, draw: () -> Void) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
        pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

func badge(_ label: String, size: NSSize) {
    let r = NSRect(x: 7, y: 7, width: size.width - 14, height: 28)
    let p = NSBezierPath(roundedRect: r, xRadius: 14, yRadius: 14)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0, 0, 0, 0.20)
    shadow.shadowBlurRadius = 3
    shadow.shadowOffset = NSSize(width: 0, height: -1)
    shadow.set()
    color(1, 1, 1, 0.42).setFill()
    p.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.saveGraphicsState()
    p.addClip()
    NSGradient(colorsAndLocations:
        (color(1, 1, 1, 0.38), 0),
        (color(1, 1, 1, 0.08), 0.25),
        (color(1, 1, 1, 0.12), 0.55),
        (color(1, 1, 1, 0.55), 1))!.draw(in: r, angle: 90)
    // Neutral reflections, no colored background baked into the badge.
    let rim = NSBezierPath(roundedRect: r.insetBy(dx: 1, dy: 1), xRadius: 13, yRadius: 13)
    rim.lineWidth = 1.3
    color(1, 1, 1, 0.95).setStroke()
    rim.stroke()
    let lower = NSBezierPath()
    lower.move(to: NSPoint(x: r.minX + 12, y: 10))
    lower.curve(to: NSPoint(x: r.maxX - 12, y: 10), controlPoint1: NSPoint(x: r.minX + r.width * 0.30, y: 7.5), controlPoint2: NSPoint(x: r.minX + r.width * 0.70, y: 7.5))
    lower.lineWidth = 0.65
    color(1, 1, 1, 0.70).setStroke()
    lower.stroke()
    NSGraphicsContext.restoreGraphicsState()
    p.lineWidth = 0.5
    color(0.4, 0.4, 0.4, 0.20).setStroke()
    p.stroke()
    let text = label as NSString
    let a: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: color(0.13, 0.15, 0.18)]
    let s = text.size(withAttributes: a)
    text.draw(at: NSPoint(x: size.width / 2 - s.width / 2, y: 21 - s.height / 2 + 0.5), withAttributes: a)
}

var images: [(NSBitmapImageRep, NSSize)] = []
for (name, text) in specs {
    let textWidth = (text as NSString).size(withAttributes: [.font: font]).width
    let size = NSSize(width: ceil(textWidth) + 60, height: 42)
    let rep = bitmap(size: size) { badge(text, size: size) }
    try rep.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("\(name).png"))
    images.append((rep, size))
    print("\(name).png: \(Int(size.width)) × 42 points, 3× PNG")
}

// Optional review sheet, kept outside the repository.
if CommandLine.arguments.contains("--preview") {
    let size = NSSize(width: 650, height: 160)
    let rep = bitmap(size: size, scale: 2) {
        color(0.05, 0.07, 0.10).setFill()
        NSRect(x: 0, y: 0, width: 650, height: 80).fill()
        color(1, 1, 1).setFill()
        NSRect(x: 0, y: 80, width: 650, height: 80).fill()
        for row in [CGFloat(18), CGFloat(98)] {
            var x: CGFloat = 24
            for (index, entry) in images.enumerated() {
                let badgeSize = entry.1
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current!.cgContext.translateBy(x: x, y: row)
                badge(specs[index].1, size: badgeSize)
                NSGraphicsContext.restoreGraphicsState()
                x += badgeSize.width + 6
            }
        }
    }
    try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "/tmp/mercury-badges-preview.png"))
}
