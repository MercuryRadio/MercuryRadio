import SwiftUI

struct MacDesktopNavigation: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var showsVolume = false

    var body: some View {
        HStack(spacing: 0) {
            // Keep browsing views mounted when collapsed so their scroll and
            // editing state survive toggling the sidebar.
            MacBrowserSidebar()
                .frame(width: 240)
                .frame(width: panels.sidebarVisible ? 240 : 0, alignment: .leading)
                .clipped()
                .opacity(panels.sidebarVisible ? 1 : 0)
                .allowsHitTesting(panels.sidebarVisible)
                .disabled(!panels.sidebarVisible)
                .accessibilityHidden(!panels.sidebarVisible)
            if panels.sidebarVisible {
                Divider()
            }
            VStack(spacing: 0) {
                ZStack {
                    if panels.showsSongDetails { SongInfoView() }
                    else if panels.showsReadingView { MacSongReadingView() }
                    else { MacNowPlayingView() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                MacPlaybackBar()
            }
            .frame(minWidth: 280, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle(panels.showsSongDetails ? "Song Details" : (player.station.isEmpty ? "Now Playing" : "Now Playing \(player.station)"))
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button("Toggle Sidebar", systemImage: "sidebar.left", action: panels.toggleSidebar)
                    .help("Show or hide Stations and History")
            }
            ToolbarItem(placement: .navigation) {
                if panels.showsReadingView {
                    Button("Artwork", systemImage: "arrow.left", action: panels.hideReadingView)
                        .keyboardShortcut(.cancelAction)
                        .help("Return to album artwork (Escape)")
                } else if panels.showsSongDetails {
                    Button("Now Playing", systemImage: "arrow.left", action: panels.showNowPlaying)
                        .help("Return to Now Playing (⌘1)")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                MacPlayerToolbar(showsVolume: $showsVolume)
            }
        }
    }
}
