import SwiftUI

struct MacVolumeControl: View {
    @EnvironmentObject private var player: PlayerModel

    var body: some View {
        HStack(spacing: 8) {
            Button("Mute / Unmute", systemImage: player.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", action: player.toggleMute)
                .labelStyle(.iconOnly).buttonStyle(.plain).help("Mute / unmute (⇧⌘M)")
            MercuryVolumeSlider(value: Binding(get: { player.volume }, set: player.setVolume))
                .frame(minWidth: 64, minHeight: 24).accessibilityLabel("Volume")
        }
    }
}
