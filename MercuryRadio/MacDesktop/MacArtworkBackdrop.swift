import SwiftUI

/// Artwork-derived ambient light, isolated from the cover, text, and controls.
struct MacArtworkBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let url: URL?
    @State private var samples = MercuryArtworkPalette.fallback
    @State private var isVisible = false

    var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if !reduceTransparency && contrast != .increased {
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion || !isVisible)) { timeline in
                    MacAmbientLightFrame(samples: samples,
                                         time: reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate)
                }
                .id(samples)
                .transition(.opacity)
            }
        }
        .background { MacAmbientVisibility(isVisible: $isVisible).frame(width: 0, height: 0) }
        .clipped()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: url, loadPalette)
    }

    private func loadPalette() async {
        var palette: [SIMD3<Double>]
        do {
            if let url { palette = try await MacAmbientPaletteLoader.samples(from: url) }
            else { palette = MercuryArtworkPalette.fallback }
            try Task.checkCancellation()
        } catch {
            guard !Task.isCancelled else { return }
            palette = MercuryArtworkPalette.fallback
        }
        // Match the iPad's palette crossfade. Reduced Motion stops the drifting
        // pools, while a gentle color dissolve remains safe and informative.
        withAnimation(.easeInOut(duration: 2)) { samples = palette }
    }
}
