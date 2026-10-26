import SwiftUI

/// Account entry and playback share one window. Stations remains a snapping companion.
struct ContentView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var artworkPreview: AlbumArtworkPreviewItem?
    var body: some View {
        Group {
            if panels.compact.contains(.player) { CompactPlayerView() }
            else {
                VStack(spacing: 10) {
                    header
                    Group {
                        if player.connected { nowPlaying }
                        else { AuthenticationView().frame(maxWidth: .infinity, maxHeight: .infinity) }
                    }.padding(.horizontal, 16).padding(.bottom, 16)
                }
            }
        }
        .frame(minWidth: 300, minHeight: panels.compact.contains(.player) ? 36 : 380)
        .tint(MercuryTheme.accent)
        .background(PanelBackgroundDrag(panels: panels, panel: .player))
        .ignoresSafeArea(.container, edges: .top)
        .onChange(of: player.connected) { _, connected in
            if !connected { artworkPreview = nil }
        }
        .onChange(of: panels.compact) { _, compact in
            if compact.contains(.player) { artworkPreview = nil }
        }
        .alert("Playback interrupted", isPresented: Binding(get: { player.error != nil && player.connected }, set: { if !$0 { player.error = nil } })) {
            Button("OK") { player.error = nil }
        } message: { Text(player.error ?? "") }
    }
    private var header: some View {
        HStack(spacing: 8) {
            PanelWindowButtons(panel: .player).fixedSize()
            PanelDragHandle(panels: panels, panel: .player, caption: "Player window header", showsCaption: false)
                .frame(maxWidth: .infinity).frame(height: 28)
            PanelOptionsMenu(panel: .player)
        }.padding(.horizontal, 10).frame(height: 36)
            .overlay { ExpandedPanelTitle(title: "Mercury Radio", showsLogo: true) }
    }
    private var nowPlaying: some View {
        VStack(spacing: 10) {
            GeometryReader { geometry in
                let edge = min(200, geometry.size.width, geometry.size.height)
                Button {
                    if let url = player.artworkURL {
                        artworkPreview = AlbumArtworkPreviewItem(url: url, title: player.album.isEmpty ? player.title : player.album)
                    }
                } label: {
                    AsyncImage(url: player.artworkURL) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                        else { MercuryMark() }
                    }
                    .frame(width: edge, height: edge)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(AlbumArtworkButtonStyle()).disabled(player.artworkURL == nil)
                    .help("Show full-size album artwork").accessibilityLabel("Show full-size album artwork")
                    .popover(item: $artworkPreview) { item in
                        AlbumArtworkPreview(item: item)
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }.frame(minHeight: 54).layoutPriority(-1)
                .accessibilityLabel("Current album artwork")
            VStack(alignment: .leading, spacing: 3) {
                Text(player.title).font(.system(size: 18, weight: .semibold)).lineLimit(2)
                Text(player.artist).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                // Keep the artwork's available height the same before and after
                // song metadata supplies the album name.
                Text(player.album.isEmpty ? " " : player.album).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    .accessibilityHidden(player.album.isEmpty)
            }.frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: 3) {
                ProgressView(value: min(player.elapsed, max(1, player.duration)), total: max(1, player.duration))
                    .progressViewStyle(MercuryProgressStyle())
                    .accessibilityLabel("Playback progress")
                HStack {
                    Text(mercuryTime(player.elapsed))
                    Spacer()
                    Text(mercuryTime(player.duration))
                }.font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
            }
            HStack(spacing: 0) {
                HStack(spacing: 6) {
                    Button { panels.toggleVisibility(.stations) } label: {
                        Image(systemName: "list.bullet").frame(width: 32, height: 32)
                    }.buttonStyle(MercuryPlaybackButtonStyle(size: 32))
                        .help(panels.isVisible(.stations) ? "Hide Stations" : "Show Stations")
                        .accessibilityLabel(panels.isVisible(.stations) ? "Hide Stations" : "Show Stations")
                        .accessibilityValue(panels.isVisible(.stations) ? "Open" : "Closed")
                    Button { panels.toggleVisibility(.songInfo) } label: {
                        Image(systemName: "clock.arrow.circlepath").frame(width: 32, height: 32)
                    }.buttonStyle(MercuryPlaybackButtonStyle(size: 32))
                        .help(panels.isVisible(.songInfo) ? "Hide Song Info" : "Show Song Info")
                        .accessibilityLabel(panels.isVisible(.songInfo) ? "Hide Song Info" : "Show Song Info")
                        .accessibilityValue(panels.isVisible(.songInfo) ? "Open" : "Closed")
                }
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    Button(action: player.toggle) {
                        Image(systemName: player.isPlaying || player.isLoading ? "pause.fill" : "play.fill")
                            .font(.system(size: 20, weight: .semibold)).frame(width: 38, height: 38)
                    }.buttonStyle(MercuryPlaybackButtonStyle())
                        .disabled(player.stationToken == nil).help("Play / pause").accessibilityLabel("Play / pause")
                    Button(action: player.next) {
                        Image(systemName: "forward.end.fill").frame(width: 32, height: 32)
                    }.buttonStyle(MercuryPlaybackButtonStyle(size: 32)).disabled(!player.connected || player.stationToken == nil || player.isLoading)
                        .help("Skip song").accessibilityLabel("Skip song")
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Button { player.rateCurrentTrack(positive: false) } label: {
                        Image(systemName: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown").frame(width: 32, height: 32)
                    }.buttonStyle(MercuryPlaybackButtonStyle(size: 32)).disabled(!player.canRate).help(player.disliked ? "Remove thumbs down" : "Dislike song").accessibilityLabel(player.disliked ? "Remove thumbs down" : "Dislike song")
                    Button { player.rateCurrentTrack(positive: true) } label: {
                        Image(systemName: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup")
                            .foregroundStyle(Color(white: 0.08)).frame(width: 32, height: 32)
                    }.buttonStyle(MercuryPlaybackButtonStyle(size: 32)).disabled(!player.canRate).help(player.liked ? "Remove thumbs up" : "Like song").accessibilityLabel(player.liked ? "Remove thumbs up" : "Like song")
                }
            }.buttonStyle(.plain).font(.system(size: 16))
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill")
                MercuryVolumeSlider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }))
                    .frame(height: 16).accessibilityLabel("Volume")
                Image(systemName: "speaker.wave.3.fill")
            }.font(.caption).foregroundStyle(.secondary).frame(height: 16)
        }
    }
}

/// Keep the placeholder's original colors while its preview action is disabled.
private struct AlbumArtworkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

private struct AlbumArtworkPreviewItem: Identifiable {
    let id = UUID()
    let url: URL
    let title: String
}

private struct AlbumArtworkPreview: View {
    let item: AlbumArtworkPreviewItem
    @Environment(\.dismiss) private var dismiss
    private var edge: CGFloat {
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width: 800, height: 800)
        return max(240, min(600, screen.width - 80, screen.height - 140))
    }
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Text(item.title).font(.headline).lineLimit(1)
                Spacer(minLength: 0)
                Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .buttonStyle(.plain).accessibilityLabel("Close album artwork").keyboardShortcut(.cancelAction)
            }
            AsyncImage(url: item.url) { phase in
                if let image = phase.image { image.resizable().scaledToFit() }
                else if phase.error != nil {
                    ContentUnavailableView("Artwork couldn’t be loaded", systemImage: "photo")
                } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }.frame(width: edge, height: edge)
                .accessibilityLabel("Full-size album artwork")
        }.padding(16)
    }
}
