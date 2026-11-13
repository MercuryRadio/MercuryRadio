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
            Section("Stations") {
                Toggle("Show QuickMix (Shuffle Stations)", isOn: Binding(
                    get: { player.showQuickMix }, set: player.setShowQuickMix))
                Text("Show Pandora’s mix of your stations in the station list. Hiding it won’t stop current playback.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Song History") {
                Toggle("Sync song history with iCloud", isOn: Binding(
                    get: { player.historySyncEnabled }, set: player.setHistorySyncEnabled))
                Text("Off by default. Enable on each device to combine up to 500 songs played in MercuryRadio, using the same iCloud and Pandora accounts. Turning this off keeps your local history and leaves existing iCloud history in place.")
                    .font(.caption).foregroundStyle(.secondary)
                if player.historySyncEnabled {
                    Text(player.historySyncStatus).font(.caption).foregroundStyle(.secondary)
                    Button("Sync Now", action: player.syncHistoryNow)
                        .disabled(!player.connected || player.isSyncingHistory)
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
                MercurySystemSettingsButton()
                Text("In System Settings, choose Appearance to adjust Liquid Glass.")
                    .font(.caption).foregroundStyle(.secondary)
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

/// Open the settings app through Launch Services, without private pane URLs.
struct MercurySystemSettingsButton: View {
    @State private var launchFailed = false
    @State private var launching = false
    var body: some View {
        Button("Open System Settings…", systemImage: "arrow.up.forward.square") {
            guard !launching else { return }
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") else {
                launchFailed = true
                return
            }
            launching = true
            Task { @MainActor in
                defer { launching = false }
                do {
                    _ = try await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                } catch { launchFailed = true }
            }
        }
        .disabled(launching)
        .alert("Couldn’t open System Settings", isPresented: $launchFailed) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Open System Settings from the Apple menu instead.")
        }
    }
}
