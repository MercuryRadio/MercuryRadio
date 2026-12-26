import SwiftUI

/// A fixed-width group: volume expands over the two neighboring actions.
struct MacPlayerToolbar: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var showsVolume: Bool
    var isMini = false
    @FocusState private var focus: Control?

    private enum Control: Hashable { case slider, volume }

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    Button(isMini ? "Open Main Window" : "Mini Player",
                           systemImage: isMini ? "pip.exit" : "pip.enter", action: switchPlayer)
                        .frame(width: 40, height: 32)
                        .help(isMini ? "Open main window (⇧⌘1)" : "Switch to Mini Player (⇧⌘1)")
                        .disabled(!player.connected)
                    Button(panels.showsReadingView && !isMini ? "Show Artwork" : "Read Song Information",
                           systemImage: panels.showsReadingView ? "info.circle.fill" : "info.circle",
                           action: showInformation)
                        .frame(width: 40, height: 32)
                        .help("Read artist information and lyrics (⌘I)")
                        .disabled(player.currentPlaybackID == nil)
                }
                .opacity(showsVolume ? 0 : 1)
                .allowsHitTesting(!showsVolume)
                .disabled(showsVolume)
                .accessibilityHidden(showsVolume)

                if showsVolume {
                    MercuryVolumeSlider(value: Binding(get: { player.volume }, set: player.setVolume))
                        .frame(width: 72, height: 32)
                        .padding(.leading, 8)
                        .accessibilityLabel("Volume")
                        .focused($focus, equals: .slider)
                        .onAppear { focus = .slider }
                        .onExitCommand { showsVolume = false }
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(width: 80, height: 32)
            .clipped()
            Button("Volume", systemImage: player.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill") {
                showsVolume.toggle()
            }
            .frame(width: 40, height: 32)
            .focused($focus, equals: .volume)
            .accessibilityValue("\(Int((player.volume * 100).rounded())) percent, \(showsVolume ? "expanded" : "collapsed")")
            .help(showsVolume ? "Hide volume slider (Escape)" : "Show volume slider")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .frame(width: 120, height: 32)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: showsVolume)
        .onChange(of: showsVolume) { _, expanded in
            if !expanded { focus = .volume }
        }
    }

    private func switchPlayer() {
        if isMini { panels.showPlayer() }
        else { panels.enterMiniPlayer() }
    }

    private func showInformation() {
        if isMini {
            panels.showPlayer()
            if !panels.showsReadingView { panels.toggleReadingView() }
        } else { panels.toggleReadingView() }
    }
}
