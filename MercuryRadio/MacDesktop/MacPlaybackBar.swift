import SwiftUI

/// Centered transport controls above a song information and progress card.
struct MacPlaybackBar: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 12) {
            MacPlaybackControls().frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                MacPlaybackTrackSummary()
                MacPlaybackProgress()
            }
            .padding(12)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16)
                if reduceTransparency || contrast == .increased {
                    shape.fill(.background)
                } else {
                    // Keep label colors tied to the window, even when glass
                    // adapts to bright artwork underneath the controls.
                    shape.fill((scheme == .dark ? Color.black : Color.white).opacity(0.55)).glassEffect(.regular, in: shape)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
    }
}
