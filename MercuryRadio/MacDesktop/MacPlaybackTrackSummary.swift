import SwiftUI

/// Song metadata shown once in the main player's information card.
struct MacPlaybackTrackSummary: View {
    @EnvironmentObject private var player: PlayerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(player.title.isEmpty ? "Nothing playing" : player.title)
                .font(.headline).lineLimit(2)
            Text(player.artist.isEmpty ? "Choose a station to begin" : player.artist)
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
            if !player.album.isEmpty {
                Text(player.album).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .textSelection(.enabled)
        .help([player.title, player.artist, player.album].filter { !$0.isEmpty }.joined(separator: "\n"))
    }
}
