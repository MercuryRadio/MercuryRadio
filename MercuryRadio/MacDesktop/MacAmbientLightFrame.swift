import SwiftUI

/// Four broad light pools use the iPad's 45–60 second drift cycles.
struct MacAmbientLightFrame: View {
    @Environment(\.colorScheme) private var colorScheme
    let samples: [SIMD3<Double>]
    let time: TimeInterval

    var body: some View {
        let colors = samples.map { sample in
            let rgb = MercuryArtworkPalette.ambientSample(sample, dark: colorScheme == .dark)
            return Color(red: rgb.x, green: rgb.y, blue: rgb.z)
        }
        return Canvas(opaque: true, rendersAsynchronously: true) { context, size in
            let bounds = Path(CGRect(origin: .zero, size: size))
            context.fill(bounds, with: .color(Color(nsColor: .windowBackgroundColor)))
            context.fill(bounds, with: .linearGradient(
                Gradient(colors: colors.map { $0.opacity(colorScheme == .dark ? 0.32 : 0.20) }),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            // Screen lifts colors over dark chrome; multiply keeps the same
            // artwork colors visible as soft washes in the light appearance.
            context.blendMode = colorScheme == .dark ? .screen : .multiply
            for index in colors.indices {
                let phase = Double(index) * 1.7
                let center = CGPoint(x: size.width * (0.5 + 0.46 * sin(time * 0.14 + phase)),
                                     y: size.height * (0.5 + 0.46 * cos(time * 0.11 + phase * 1.3)))
                let radius = max(size.width, size.height) * (0.52 + 0.10 * sin(time * 0.065 + phase))
                context.fill(bounds, with: .radialGradient(
                    Gradient(colors: [colors[index].opacity(colorScheme == .dark ? 0.48 : 0.28), colors[index].opacity(0)]),
                    center: center, startRadius: 0, endRadius: radius))
            }
        }
    }
}
