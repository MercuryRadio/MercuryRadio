import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let size = NSSize(width: 900, height: 760)
let canvas = NSImage(size: size)
canvas.lockFocus()
NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
NSRect(origin: .zero, size: size).fill()
let appearances = [("default", "Default"), ("dark", "Dark"), ("clearlight", "Clear Light"), ("cleardark", "Clear Dark"), ("tintedlight", "Tinted Light"), ("tinteddark", "Tinted Dark")]
for (index, item) in appearances.enumerated() {
    let x = CGFloat(index % 3) * 300
    let y = CGFloat(1 - index / 3) * 300 + 150
    let light = item.0.hasSuffix("light") || item.0 == "default"
    (light ? NSColor(calibratedWhite: 0.90, alpha: 1) : NSColor(calibratedWhite: 0.15, alpha: 1)).setFill()
    NSBezierPath(roundedRect: NSRect(x: x + 8, y: y + 8, width: 284, height: 284), xRadius: 14, yRadius: 14).fill()
    let image = NSImage(contentsOf: folder.appendingPathComponent("mercury-\(item.0).png"))!
    image.draw(in: NSRect(x: x + 40, y: y + 57, width: 220, height: 220))
    let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: light ? NSColor.black : NSColor.white]
    let label = NSAttributedString(string: item.1, attributes: style)
    label.draw(at: NSPoint(x: x + (300 - label.size().width) / 2, y: y + 25))
}
for (index, pixels) in [16, 32, 64].enumerated() {
    let x = CGFloat(index) * 300 + 150
    let image = NSImage(contentsOf: folder.appendingPathComponent("mercury-\(pixels).png"))!
    image.draw(in: NSRect(x: x - CGFloat(pixels) / 2, y: 60, width: CGFloat(pixels), height: CGFloat(pixels)))
    let label = NSAttributedString(string: "\(pixels) px · actual size", attributes: [.font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor.white])
    label.draw(at: NSPoint(x: x - label.size().width / 2, y: 27))
}
canvas.unlockFocus()
let bitmap = NSBitmapImageRep(data: canvas.tiffRepresentation!)!
try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("mercury-icon-review.png"))
