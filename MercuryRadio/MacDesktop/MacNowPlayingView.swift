import SwiftUI

/// The player canvas presents artwork; song metadata lives in the footer card.
struct MacNowPlayingView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var showsArtwork = false

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 12) {
                Button(action: previewArtwork) {
                    MercuryArtworkImage(url: player.artworkURL, contentMode: .fit)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(width: artworkEdge(in: geometry.size), height: artworkEdge(in: geometry.size))
                        .clipShape(.rect(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(player.artworkURL == nil)
                .accessibilityLabel("Show full-size album artwork") // [VERIFY] Opens the artwork preview.
                .help("Show full-size album artwork")
                if player.stationToken == nil {
                    Button("Choose a Station", systemImage: "radio", action: panels.showStations)
                        .buttonStyle(.bordered)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sheet(isPresented: $showsArtwork) {
            MacArtworkPreview(url: player.artworkURL, title: player.album.isEmpty ? player.title : player.album)
        }
    }

    private func artworkEdge(in size: CGSize) -> CGFloat {
        let verticalClearance: CGFloat = player.stationToken == nil ? 80 : 32
        return max(80, min(400, size.width - 48, size.height - verticalClearance))
    }

    private func previewArtwork() { showsArtwork = true }
}
