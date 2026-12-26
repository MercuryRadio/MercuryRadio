import SwiftUI

/// The desktop keeps one browsing surface and a persistent playback bar.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels

    var body: some View {
        VStack(spacing: 0) {
            if player.connected {
                MacDesktopNavigation()
            } else {
                AuthenticationView()
                    .navigationTitle("Mercury Radio")
                    .frame(maxWidth: 360)
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 520, minHeight: 420)
        .background { MacArtworkBackdrop(url: player.artworkURL).ignoresSafeArea() }
        .tint(MercuryTheme.accent)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { player.syncHistoryNow() }
        }
        .alert("Playback interrupted", isPresented: Binding(
            get: { player.error != nil && player.connected && !panels.compact.contains(.player) },
            set: { if !$0 { player.error = nil } })) {
                Button("OK") { player.error = nil }
            } message: { Text(player.error ?? "") }
    }
}
