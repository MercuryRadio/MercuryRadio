import AppKit
import SwiftUI

/// Build with MercuryRadio/Player/MercuryTheme.swift so the app and exported icon match.
@main struct GenerateAppIcon {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let nativeAssets = folder.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("AppIcon.icon/Assets", isDirectory: true)
        try FileManager.default.createDirectory(at: nativeAssets, withIntermediateDirectories: true)
        // Render the shared vector material so Icon Composer receives the exact
        // same soft reflections as the in-app logo and playback controls.
        let foreground = ImageRenderer(content: MercuryIconForeground().frame(width: 1024, height: 1024))
        foreground.scale = 1
        guard let foregroundImage = foreground.cgImage,
              let foregroundData = NSBitmapImageRep(cgImage: foregroundImage).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try foregroundData.write(to: nativeAssets.appendingPathComponent("01-note.png"))
        var images: [[String: String]] = []
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let pixels = points * scale
                let name = "mercury-\(points)@\(scale)x.png"
                let renderer = ImageRenderer(content: MercuryMark().padding(CGFloat(points) * 0.08).frame(width: CGFloat(points), height: CGFloat(points)))
                renderer.scale = CGFloat(scale)
                guard let image = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
                let bitmap = NSBitmapImageRep(cgImage: image)
                guard bitmap.pixelsWide == pixels, bitmap.pixelsHigh == pixels,
                      let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
                try data.write(to: folder.appendingPathComponent(name))
                images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
            }
        }
        let manifest: [String: Any] = ["images": images, "info": ["author": "Mercury", "version": 1]]
        try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .sortedKeys]).write(to: folder.appendingPathComponent("Contents.json"))
        print("Generated 10 Mercury app icon renditions from the shared vector artwork")
    }
}
