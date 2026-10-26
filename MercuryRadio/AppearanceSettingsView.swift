import SwiftUI

/// System appearance controls and keyboard shortcut reference for the Mac app.
struct AppearanceSettingsView: View {
    @EnvironmentObject private var panels: PandoraPanels
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var presence: AppPresence
    @AppStorage("autoplayLastStation") private var autoplayLastStation = true
    @AppStorage("showSongInfoOnFirstStation") private var showSongInfoOnFirstStation = false
    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            PlaybackFeatureSettings().tabItem { Label("Playback", systemImage: "play.circle") }
            IntegrationFeatureSettings().tabItem { Label("Integrations", systemImage: "puzzlepiece.extension") }
            AdvancedFeatureSettings().tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
        }.frame(width: 540, height: 570)
    }
    private var general: some View {
        Form {
            Section("Playback") {
                Toggle("Autoplay last station on launch", isOn: $autoplayLastStation)
                    .help("Sign in with your remembered login and restore the last station. Resume only if it was left playing; a paused station stays paused.")
                if let error = player.playbackStorageError {
                    Text(error).font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Windows") {
                Button("Reset Window Layout", action: panels.resetWindowLayout)
                    .help("Center the player, open Stations beside it, close Song Info, and reset window sizes and compact states.")
                Toggle("Show Song Info with first station", isOn: $showSongInfoOnFirstStation)
                    .help("Automatically open Song Info when you choose the first station in a listening session.")
            }
            Section("Appearance") {
                Picker("Show Mercury Radio in", selection: $presence.mode) {
                    ForEach(AppPresence.Mode.allCases) { Text($0.title).tag($0) }
                }
                Link(destination: URL(string: "x-apple.systempreferences:com.apple.Appearance-Settings.extension")!) {
                    Label("Adjust Liquid Glass…", systemImage: "arrow.up.forward.square")
                }
                .help("Open System Settings → Appearance")
            }
            Section("Keyboard Shortcuts") {
                LabeledContent("Play / pause", value: "Space")
                LabeledContent("Skip song", value: "⌘→")
                LabeledContent("Like / dislike", value: "⇧⌘L / ⇧⌘D")
                LabeledContent("Tired of song", value: "⇧⌘T")
                LabeledContent("Volume up / down", value: "⌘↑ / ⌘↓")
                LabeledContent("Mute / unmute", value: "⇧⌘M")
                LabeledContent("Show Player / Stations", value: "⌘1 / ⌘2")
                LabeledContent("Compact Player / Stations", value: "⇧⌘1 / ⇧⌘2")
            }
        }.formStyle(.grouped)
    }
}
