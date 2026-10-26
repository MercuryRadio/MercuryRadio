import SwiftUI
import UserNotifications

struct PlaybackFeatureSettings: View {
    @AppStorage("audioQuality") private var quality = PandoraAudioQuality.high.rawValue
    @AppStorage("pauseOnLock") private var lock = false
    @AppStorage("pauseOnScreensaver") private var screensaver = false
    @AppStorage("resumeAfterInterruption") private var resume = false
    @AppStorage("songNotifications") private var notifications = false
    @AppStorage("notifyResumedPlayback") private var resumed = false
    @State private var permissionStatus: String?
    @State private var requestingPermission = false
    var body: some View {
        Form {
            Section("Audio") {
                Picker("Stream quality", selection: $quality) {
                    ForEach(PandoraAudioQuality.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Text("Applies to newly fetched playlists. Availability and bitrate depend on your Pandora subscription.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Interruptions") {
                Toggle("Pause when the screen locks", isOn: $lock)
                Toggle("Pause when the screensaver starts", isOn: $screensaver)
                Toggle("Resume after waking or unlocking", isOn: $resume)
                Text("System sleep pauses playback. Automatic resume happens only when Mercury paused it and you haven't changed playback since.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Notifications") {
                Toggle("Show song notifications", isOn: Binding(get: { notifications }, set: { enabled in
                    if !enabled { notifications = false; return }
                    guard !requestingPermission else { return }
                    requestingPermission = true; permissionStatus = nil
                    Task {
                        defer { requestingPermission = false }
                        do {
                            notifications = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert])
                            permissionStatus = notifications ? nil : "Allow notifications for Mercury Radio in System Settings."
                        } catch {
                            notifications = false
                            permissionStatus = "macOS couldn’t request notification permission: \(error.localizedDescription)"
                        }
                    }
                })).disabled(requestingPermission)
                Toggle("Also notify when playback resumes", isOn: $resumed).disabled(!notifications)
                if let permissionStatus { Text(permissionStatus).font(.caption).foregroundStyle(.secondary) }
                Link("Notification Settings…", destination: URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension")!)
            }
        }.formStyle(.grouped)
    }
}
struct IntegrationFeatureSettings: View {
    @AppStorage("menuBarSongTitle") private var title = false
    @AppStorage("menuBarIcon") private var icon = "logo"
    @AppStorage("dockAlbumArt") private var dockArt = false
    @AppStorage("dockPlaybackBadge") private var badge = false
    @AppStorage("broadcastSongChanges") private var broadcast = false
    var body: some View {
        Form {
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
            LastFMSettingsView()
            Section("Automation") {
                Toggle("Broadcast song changes to other apps", isOn: $broadcast)
                Text("Broadcasts song, artist, album, and station names locally. AppleScript controls are available independently through Script Editor.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
}
