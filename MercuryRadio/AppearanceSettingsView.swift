import SwiftUI

/// Mac settings organized by task, with a separate shortcut reference.
struct AppearanceSettingsView: View {
    @EnvironmentObject private var panels: PandoraPanels
    @EnvironmentObject private var player: PlayerModel
    @AppStorage("autoplayLastStation") private var autoplayLastStation = true
    var body: some View {
        TabView {
            general.tabItem { Label("General", systemImage: "gearshape") }
            PlaybackFeatureSettings().tabItem { Label("Playback", systemImage: "play.circle") }
            MacAppearanceSettings().tabItem { Label("Appearance", systemImage: "paintpalette") }
            AdvancedFeatureSettings().tabItem { Label("Advanced", systemImage: "slider.horizontal.3") }
            MacKeyboardShortcutsSettings().tabItem { Label("Shortcuts", systemImage: "keyboard") }
        }.frame(width: 680, height: 570)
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
            if player.historySyncAvailable {
                Section("Listening Activity") {
                    Toggle("Sync listening activity with iCloud", isOn: Binding(
                        get: { player.historySyncEnabled }, set: player.setHistorySyncEnabled))
                    Text("Off by default. Enable on each device to share the last station, playing/paused intent, and up to 500 history entries, using the same iCloud and Pandora accounts. Turning this off keeps your local history and leaves existing iCloud activity in place.")
                        .font(.caption).foregroundStyle(.secondary)
                    if player.historySyncEnabled {
                        Text(player.historySyncStatus).font(.caption).foregroundStyle(.secondary)
                        Button("Sync Now", action: player.syncHistoryNow)
                            .disabled(!player.connected || player.isSyncingHistory)
                    }
                }
            }
            Section("Windows") {
                Button("Reset Window Position and Sidebar", action: panels.resetWindowLayout)
                    .help("Center the main window and Mini Player, return to artwork, and show the Stations sidebar.")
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
