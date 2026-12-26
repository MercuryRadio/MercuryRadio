import SwiftUI

struct MacAppearanceSettings: View {
    @EnvironmentObject private var presence: AppPresence
    @AppStorage("menuBarSongTitle") private var title = false
    @AppStorage("menuBarIcon") private var icon = "logo"
    @AppStorage("dockAlbumArt") private var dockArt = false
    @AppStorage("dockPlaybackBadge") private var badge = false

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Show Mercury Radio in", selection: $presence.mode) {
                    ForEach(AppPresence.Mode.allCases) { Text($0.title).tag($0) }
                }
                MercurySystemSettingsButton()
                Text("In System Settings, choose Appearance to adjust Liquid Glass.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Menu Bar and Dock") {
                Toggle("Show song title in the menu bar", isOn: $title)
                Picker("Menu bar icon", selection: $icon) {
                    Text("Mercury Logo").tag("logo")
                    Text("Album Artwork").tag("artwork")
                    Text("Playback Status").tag("status")
                    Text("Title Only").tag("none")
                }
                Toggle("Use album artwork as the Dock icon", isOn: $dockArt)
                Toggle("Show playback status on the Dock icon", isOn: $badge)
            }
        }.formStyle(.grouped)
    }
}
