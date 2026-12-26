import SwiftUI

struct MacMiniPlayerView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var showsVolume = false

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                MercuryArtworkImage(url: player.artworkURL)
                    .frame(width: 104, height: 104)
                    .clipShape(.rect(cornerRadius: 8)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(player.title.isEmpty ? "Nothing playing" : player.title).font(.headline).lineLimit(1)
                        Text(player.artist.isEmpty ? "Choose a station to begin" : player.artist)
                            .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    MacPlaybackControls(isCompact: true)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(maxHeight: .infinity)
            MacPlaybackProgress()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { MacArtworkBackdrop(url: player.artworkURL).ignoresSafeArea() }
        .navigationTitle(player.station.isEmpty ? "Mercury Radio" : player.station)
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                MacPlayerToolbar(showsVolume: $showsVolume, isMini: true)
            }
        }
        .alert("Playback interrupted", isPresented: Binding(
            get: { player.error != nil && player.connected && panels.compact.contains(.player) }, set: { if !$0 { player.error = nil } })) {
                Button("OK") { player.error = nil }
            } message: { Text(player.error ?? "") }
    }
}
