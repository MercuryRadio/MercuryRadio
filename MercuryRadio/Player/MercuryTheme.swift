import SwiftUI
import CoreGraphics

enum MercuryTheme {
    static let accent = Color.accentColor
}

func mercuryTime(_ value: Double) -> String {
    let seconds = value.isFinite ? Int(min(359999, max(0, value))) : 0
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

/// Original Winged Note silhouettes shared by the app and Icon Composer exports.
nonisolated enum MercuryArtwork {
    private static let placement = CGAffineTransform(translationX: 512, y: 512)
        .scaledBy(x: 1.18, y: 1.18).translatedBy(x: -554, y: -512)
    static var head: Path {
        Path(ellipseIn: CGRect(x: -116, y: -78, width: 232, height: 156))
            .applying(CGAffineTransform(translationX: 450, y: 678).rotated(by: -.pi / 12))
            .applying(placement)
    }
    static var note: Path {
        let stem = Path(roundedRect: CGRect(x: 492, y: 292, width: 72, height: 388), cornerRadius: 36).applying(placement)
        return Path(stem.cgPath.union(head.cgPath))
    }
    static var mark: Path { Path(note.cgPath.union(wing.cgPath)) }
    static var wing: Path {
        var path = Path()
        path.move(to: CGPoint(x: 530, y: 330))
        path.addCurve(to: CGPoint(x: 788, y: 230), control1: CGPoint(x: 636, y: 326), control2: CGPoint(x: 722, y: 274))
        path.addCurve(to: CGPoint(x: 692, y: 370), control1: CGPoint(x: 804, y: 288), control2: CGPoint(x: 758, y: 348))
        path.addCurve(to: CGPoint(x: 800, y: 322), control1: CGPoint(x: 732, y: 362), control2: CGPoint(x: 770, y: 342))
        path.addCurve(to: CGPoint(x: 676, y: 438), control1: CGPoint(x: 804, y: 378), control2: CGPoint(x: 748, y: 427))
        path.addCurve(to: CGPoint(x: 778, y: 410), control1: CGPoint(x: 718, y: 440), control2: CGPoint(x: 754, y: 425))
        path.addCurve(to: CGPoint(x: 550, y: 500), control1: CGPoint(x: 756, y: 480), control2: CGPoint(x: 650, y: 520))
        path.closeSubpath()
        return path.applying(placement)
    }
}

/// A missing URL is a separate view, and a new URL gets a fresh loader, so a
/// previous successful AsyncImage phase cannot leak into a different song.
struct MercuryArtworkImage: View {
    let url: URL?
    var contentMode: ContentMode = .fill

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().aspectRatio(contentMode: contentMode) }
                    else { MercuryArtworkPlaceholder() }
                }.id(url)
            } else { MercuryArtworkPlaceholder() }
        }
    }
}

/// Shared artwork fallback. The logo can sit over the caller's own backdrop.
struct MercuryArtworkPlaceholder: View {
    var showsBackground = true

    var body: some View {
        GeometryReader { geometry in
            let edge = min(geometry.size.width, geometry.size.height)
            ZStack {
                if showsBackground { Rectangle().fill(.quaternary) }
                MercuryLogoContour().fill(.secondary)
                    .frame(width: edge * 0.9, height: edge * 0.9)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }.accessibilityHidden(true)
    }
}

struct MercuryMark: View {
    var body: some View {
        GeometryReader { geometry in
            let radius = min(geometry.size.width, geometry.size.height) * 0.225
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.10, green: 0.35, blue: 0.43), Color(red: 0.10, green: 0.12, blue: 0.30)], startPoint: .top, endPoint: .bottom))
                MercuryIconForeground()
            }
        }.accessibilityHidden(true)
    }
}

/// The icon and controls use the same silver face, reflected underside and soft edges.
struct MercuryIconForeground: View {
    var body: some View {
        MercuryMetalSurface(contour: MercuryLogoContour(), face: MercuryLogoFace(),
                            reflection: MercuryLogoReflection(), highlight: UnitPoint(x: 0.48, y: 0.30), increasedContrast: false)
    }
}

private nonisolated struct MercuryLogoContour: Shape {
    func path(in rect: CGRect) -> Path {
        MercuryArtwork.mark.applying(CGAffineTransform(scaleX: rect.width / 1024, y: rect.height / 1024)
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY)))
    }
}

private nonisolated struct MercuryLogoFace: Shape {
    func path(in rect: CGRect) -> Path {
        let silhouette = MercuryLogoContour().path(in: rect).cgPath
        let edge = silhouette.copy(strokingWithWidth: min(rect.width, rect.height) * 0.024,
                                   lineCap: .round, lineJoin: .round, miterLimit: 2)
        let upperFace = Path(silhouette.subtracting(edge)).offsetBy(dx: 0, dy: -rect.height * 0.008)
        return Path(upperFace.cgPath.intersection(silhouette))
    }
}

private nonisolated struct MercuryLogoReflection: Shape {
    func path(in rect: CGRect) -> Path {
        let silhouette = MercuryLogoContour().path(in: rect)
        let raised = silhouette.offsetBy(dx: 0, dy: -rect.height * 0.017)
        return Path(silhouette.cgPath.subtracting(raised.cgPath))
    }
}

private struct MercuryMetalSurface<Contour: Shape, Face: Shape, Reflection: Shape>: View {
    let contour: Contour
    let face: Face
    let reflection: Reflection
    let highlight: UnitPoint
    let increasedContrast: Bool
    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width, geometry.size.height) / 48
            contour
                .fill(LinearGradient(colors: [Color(white: 0.28), Color(white: 0.075), Color(white: 0.025), Color(white: 0.16)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    face.fill(RadialGradient(stops: [
                        .init(color: Color(white: 0.99), location: 0),
                        .init(color: Color(white: 0.94), location: 0.35),
                        .init(color: Color(white: 0.82), location: 0.57),
                        .init(color: Color(white: 0.67), location: 0.80),
                        .init(color: Color(white: 0.38), location: 1)
                    ], center: highlight, startRadius: 0, endRadius: 35 * scale))
                        .blur(radius: 0.35 * scale)
                }
                .overlay {
                    reflection.fill(LinearGradient(stops: [
                        .init(color: Color(white: 0.17), location: 0),
                        .init(color: Color(white: 0.86), location: 0.5),
                        .init(color: Color(white: 0.99), location: 0.7),
                        .init(color: Color(white: 0.31), location: 1)
                    ], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .blur(radius: 0.2 * scale)
                }
                .overlay {
                    contour.stroke(.black.opacity(increasedContrast ? 0.95 : 0.44),
                                   lineWidth: (increasedContrast ? 1.5 : 0.55) * scale)
                }
                .clipShape(contour)
        }.accessibilityHidden(true)
    }
}

#if os(macOS)
/// A gently domed mercury-puddle playback control. Curved reflections react only
/// to interaction, without a continuously running animation.
struct MercuryPlaybackButtonStyle: ButtonStyle {
    var size: CGFloat = 48
    func makeBody(configuration: Configuration) -> some View {
        MercuryPlaybackButtonSurface(label: configuration.label, isPressed: configuration.isPressed, size: size)
    }
}

private struct MercuryPlaybackButtonSurface<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let size: CGFloat
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var pointer: CGPoint?
    private var highlight: UnitPoint {
        guard !reduceMotion, let pointer else { return UnitPoint(x: 0.40, y: 0.30) }
        return UnitPoint(x: 0.32 + pointer.x * 0.16, y: 0.22 + pointer.y * 0.16)
    }
    var body: some View {
        label
            .foregroundStyle(Color(white: 0.08))
            .shadow(color: .white.opacity(0.45), radius: 0.5, y: 0.5)
            .frame(width: size, height: size)
            .background {
                MercuryDropletMaterial(highlight: highlight, increasedContrast: contrast == .increased)
                    .frame(width: 48, height: 48).scaleEffect(size / 48)
                    .frame(width: size, height: size)
                    .brightness(isPressed ? -0.08 : 0)
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.42 : 0.22), radius: isPressed ? 0.75 : 1.75, y: isPressed ? 0.6 : 1.3)
            }
            .contentShape(Circle())
            .opacity(isEnabled ? 1 : 0.42)
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    if isEnabled { pointer = CGPoint(x: min(1, max(0, location.x / size)), y: min(1, max(0, location.y / size))) }
                case .ended: pointer = nil
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: isPressed)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: pointer == nil)
    }
}

/// Moderate depth and softly blended reflections sit between a bead and a flat puddle.
/// The footprint and click targets stay fixed.
private struct MercuryDropletMaterial: View {
    let highlight: UnitPoint
    let increasedContrast: Bool
    var body: some View {
        MercuryMetalSurface(contour: MercuryDropletContour(), face: MercuryDropletFace(),
                            reflection: MercuryDropletReflection(), highlight: highlight, increasedContrast: increasedContrast)
            .overlay(alignment: .leading) {
                Capsule().fill(.white.opacity(0.9)).frame(width: 1.25, height: 8)
                    .rotationEffect(.degrees(25)).offset(x: 3, y: -3).blur(radius: 0.5)
            }
            .clipShape(MercuryDropletContour())
            .accessibilityHidden(true)
    }
}

/// A silver liquid rail shared by playback progress and the native volume track.
private struct MercuryRailMaterial: View {
    var body: some View {
        Capsule()
            .fill(LinearGradient(stops: [
                .init(color: Color(white: 0.25), location: 0),
                .init(color: Color(white: 0.98), location: 0.18),
                .init(color: Color(white: 0.84), location: 0.45),
                .init(color: Color(white: 0.42), location: 0.65),
                .init(color: Color(white: 0.04), location: 0.78),
                .init(color: Color(white: 0.68), location: 1)
            ], startPoint: .top, endPoint: .bottom))
            .overlay {
                MercuryRailReflection().fill(LinearGradient(colors: [Color(white: 0.98), Color(white: 0.42)],
                                                             startPoint: .top, endPoint: .bottom))
            }
            .clipShape(Capsule())
            .overlay { Capsule().strokeBorder(.black.opacity(0.4), lineWidth: 0.5) }
    }
}

private nonisolated struct MercuryRailReflection: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.73))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.61),
                      control1: CGPoint(x: rect.minX + rect.width * 0.35, y: rect.minY + rect.height * 0.92),
                      control2: CGPoint(x: rect.minX + rect.width * 0.7, y: rect.minY + rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.85))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.9),
                          control: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A vertical version of the reflective playback rail for native scroll thumbs.
struct MercuryScrollThumb: View {
    var increasedContrast = false
    var body: some View {
        GeometryReader { geometry in
            MercuryRailMaterial()
                .frame(width: geometry.size.height, height: geometry.size.width)
                .rotationEffect(.degrees(90))
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
        .clipShape(Capsule())
        .overlay {
            Capsule().strokeBorder(.black.opacity(increasedContrast ? 0.95 : 0.4), lineWidth: increasedContrast ? 1.25 : 0.5)
        }
        .accessibilityHidden(true)
    }
}

struct MercuryProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        let fraction = configuration.fractionCompleted ?? 0
        let progress = fraction.isFinite ? min(1, max(0, fraction)) : 0
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.primary.opacity(0.13))
                if progress > 0 {
                    MercuryRailMaterial().frame(width: geometry.size.width * progress)
                }
            }
        }.frame(height: 8)
    }
}

/// NSSlider keeps its native glass knob, tracking, keyboard and accessibility;
/// only the accent-colored bar drawing is replaced.

struct MercuryVolumeSlider: NSViewRepresentable {
    @Binding var value: Double
    var compact = false
    @Environment(\.isEnabled) private var isEnabled
    func makeCoordinator() -> Coordinator { Coordinator(value: $value) }
    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider(value: value, minValue: 0, maxValue: 1,
                              target: context.coordinator, action: #selector(Coordinator.changed(_:)))
        slider.cell = MercuryVolumeSliderCell()
        // Target/action belong to the cell; install them after replacing it.
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.changed(_:))
        slider.minValue = 0
        slider.maxValue = 1
        slider.isContinuous = true
        slider.setAccessibilityLabel("Volume")
        return slider
    }
    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.value = $value
        slider.controlSize = compact ? .mini : .small
        slider.isEnabled = isEnabled
        if abs(slider.doubleValue - value) > 0.0001 { slider.doubleValue = value }
    }
    @MainActor final class Coordinator: NSObject {
        var value: Binding<Double>
        init(value: Binding<Double>) { self.value = value }
        @objc func changed(_ slider: NSSlider) { value.wrappedValue = slider.doubleValue }
    }
}

private final class MercuryVolumeSliderCell: NSSliderCell {
    private var railImage: NSImage?
    private var railSize: NSSize = .zero
    override func drawBar(inside rect: NSRect, flipped: Bool) {
        guard rect.width > 0, rect.height > 0 else { return }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let track = NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
        NSColor.labelColor.withAlphaComponent(isEnabled ? 0.13 : 0.06).setFill()
        track.fill()
        let fraction = (doubleValue - minValue) / max(0.0001, maxValue - minValue)
        let progress = fraction.isFinite ? min(1, max(0, fraction)) : 0
        guard progress > 0 else { return }
        let fillRect = NSRect(x: rect.minX, y: rect.minY, width: rect.width * progress, height: rect.height)
        // Cache the full-width material, then clip to the native slider's value.
        if railImage == nil || railSize != rect.size {
            let renderer = ImageRenderer(content: MercuryRailMaterial().frame(width: rect.width, height: rect.height))
            renderer.scale = 2
            if let image = renderer.cgImage {
                railImage = NSImage(cgImage: image, size: rect.size)
                railSize = rect.size
            }
        }
        NSBezierPath(roundedRect: fillRect, xRadius: rect.height / 2, yRadius: rect.height / 2).addClip()
        railImage?.draw(in: rect, from: .zero, operation: .sourceOver,
                        fraction: isEnabled ? 1 : 0.42, respectFlipped: true, hints: nil)
    }
}

private nonisolated struct MercuryDropletContour: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.47, 0.025))
        path.addCurve(to: p(0.97, 0.38), control1: p(0.74, 0.005), control2: p(0.93, 0.13))
        path.addCurve(to: p(0.64, 0.96), control1: p(1.01, 0.66), control2: p(0.88, 0.88))
        path.addCurve(to: p(0.04, 0.66), control1: p(0.40, 1.015), control2: p(0.11, 0.90))
        path.addCurve(to: p(0.32, 0.055), control1: p(-0.015, 0.44), control2: p(0.10, 0.14))
        path.addCurve(to: p(0.47, 0.025), control1: p(0.36, 0.038), control2: p(0.41, 0.028))
        path.closeSubpath()
        return path
    }
}

private nonisolated struct MercuryDropletFace: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.08, 0.48))
        path.addCurve(to: p(0.44, 0.07), control1: p(0.08, 0.25), control2: p(0.21, 0.11))
        path.addCurve(to: p(0.925, 0.43), control1: p(0.71, 0.03), control2: p(0.88, 0.18))
        path.addCurve(to: p(0.58, 0.855), control1: p(0.955, 0.655), control2: p(0.80, 0.82))
        path.addCurve(to: p(0.08, 0.58), control1: p(0.34, 0.905), control2: p(0.11, 0.805))
        path.addCurve(to: p(0.08, 0.48), control1: p(0.075, 0.54), control2: p(0.08, 0.50))
        path.closeSubpath()
        return path
    }
}

private nonisolated struct MercuryDropletReflection: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        path.move(to: p(0.10, 0.685))
        path.addCurve(to: p(0.79, 0.84), control1: p(0.25, 0.915), control2: p(0.53, 0.975))
        path.addCurve(to: p(0.945, 0.57), control1: p(0.88, 0.775), control2: p(0.93, 0.67))
        path.addCurve(to: p(0.59, 0.95), control1: p(0.94, 0.75), control2: p(0.79, 0.92))
        path.addCurve(to: p(0.10, 0.685), control1: p(0.37, 0.99), control2: p(0.18, 0.885))
        path.closeSubpath()
        return path
    }
}
#endif

/// Small, deterministic color samples; no full-resolution filters or per-frame
/// image decoding. Premultiplied transparent pixels do not darken the palette.
nonisolated enum MercuryArtworkPalette {
    // Bound the brightness of the ambient layer before the four light pools
    // overlap. A common scale keeps each sample's hue and leaves the cover intact.
    static func ambientSample(_ rgb: SIMD3<Double>, dark: Bool) -> SIMD3<Double> {
        let brightness = 0.2126 * rgb.x + 0.7152 * rgb.y + 0.0722 * rgb.z
        if dark && brightness > 0.26 { return rgb * (0.26 / brightness) }
        if !dark && brightness < 0.58 {
            return 1 - (1 - rgb) * (0.42 / (1 - brightness))
        }
        return rgb
    }

    static let fallback: [SIMD3<Double>] = [
        .init(0.10, 0.16, 0.22), .init(0.12, 0.10, 0.20),
        .init(0.08, 0.19, 0.18), .init(0.12, 0.13, 0.18)
    ]
    static func samples(from image: CGImage) -> [SIMD3<Double>] {
        let edge = 32
        var pixels = [UInt8](repeating: 0, count: edge * edge * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: edge, height: edge,
                                          bitsPerComponent: 8, bytesPerRow: edge * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: edge, height: edge))
            return true
        }
        guard drawn else { return fallback }
        var sums = [SIMD3<Double>](repeating: .zero, count: 4)
        var weights = [Double](repeating: 0, count: 4)
        for y in 0..<edge {
            for x in 0..<edge {
                let offset = (y * edge + x) * 4
                let alpha = Double(pixels[offset + 3])
                guard alpha > 32 else { continue }
                let rgb = SIMD3(Double(pixels[offset]) / alpha,
                                Double(pixels[offset + 1]) / alpha,
                                Double(pixels[offset + 2]) / alpha)
                let high = max(rgb.x, rgb.y, rgb.z), low = min(rgb.x, rgb.y, rgb.z)
                let weight = (alpha / 255) * (1 + 2 * (high - low))
                let quadrant = (x < edge / 2 ? 0 : 1) + (y < edge / 2 ? 0 : 2)
                sums[quadrant] += rgb * weight
                weights[quadrant] += weight
            }
        }
        return (0..<4).map { index in
            guard weights[index] > 0 else { return fallback[index] }
            let rgb = sums[index] / weights[index]
            return SIMD3(max(0.04, min(1, rgb.x)), max(0.04, min(1, rgb.y)), max(0.04, min(1, rgb.z)))
        }
    }
}
