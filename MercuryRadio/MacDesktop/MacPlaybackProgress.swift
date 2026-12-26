import SwiftUI

struct MacPlaybackProgress: View {
    @EnvironmentObject private var player: PlayerModel

    var body: some View {
        VStack(spacing: 4) {
            ProgressView(value: min(player.elapsed, max(1, player.duration)), total: max(1, player.duration))
                .progressViewStyle(MercuryProgressStyle())
                .accessibilityLabel("Playback progress")
                .accessibilityValue("\(mercuryTime(player.elapsed)) of \(mercuryTime(player.duration))")
            HStack {
                Text(mercuryTime(player.elapsed))
                Spacer()
                if player.isLoading { Text("Loading music…") }
                Spacer()
                Text(mercuryTime(player.duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}
