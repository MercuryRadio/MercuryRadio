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
                let renderer = ImageRenderer(content: UnmaskedMercuryIcon().frame(width: CGFloat(points), height: CGFloat(points)))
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
        let sourceRoot = folder.deletingLastPathComponent().deletingLastPathComponent()
        let mobileFolder = sourceRoot.appendingPathComponent("iOSIcons.xcassets/AppIcon.appiconset", isDirectory: true)
        try FileManager.default.createDirectory(at: mobileFolder, withIntermediateDirectories: true)
        for (name, pixels) in [("Mercury-iOS", 1024), ("CarPlay@2x", 120), ("CarPlay@3x", 180)] {
            try export(UnmaskedMercuryIcon(), pixels: pixels, to: mobileFolder.appendingPathComponent(name + ".png"))
        }
        // The in-app logo has a rounded background, but no pre-rendered rim.
        try export(UnmaskedMercuryIcon().clipShape(RoundedRectangle(cornerRadius: 115, style: .continuous)),
                   pixels: 512, to: sourceRoot.appendingPathComponent("Branding.xcassets/MercuryLogo.imageset/MercuryLogo.png"))
        print("Generated unmasked Mac/iOS/CarPlay icons and the border-free in-app logo")
    }
    @MainActor private static func export<V: View>(_ view: V, pixels: Int, to url: URL) throws {
        let renderer = ImageRenderer(content: view.frame(width: CGFloat(pixels), height: CGFloat(pixels)))
        renderer.scale = 1
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try data.write(to: url)
    }
}

/// App-icon source artwork: full-bleed background and note only. The system
/// supplies its rounded mask and perimeter effects after installing the app.
private struct UnmaskedMercuryIcon: View {
    var body: some View {
        ZStack {
            Rectangle().fill(LinearGradient(colors: [Color(red: 0.10, green: 0.35, blue: 0.43),
                                                    Color(red: 0.06, green: 0.28, blue: 0.42)],
                                            startPoint: .top, endPoint: .bottom))
            MercuryIconForeground()
        }
    }
}
