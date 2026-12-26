import SwiftUI

@main
struct MercuryRadioApp: App {
    @NSApplicationDelegateAdaptor(PandoraApplicationDelegate.self) private var delegate
    @StateObject private var panels = PandoraPanels.shared
    @StateObject private var presence = AppPresence.shared
    private var player: PlayerModel { panels.player }
    init() {
        UserDefaults.standard.removeObject(forKey: "NSFullScreenMenuItemEverywhere")
    }
    var body: some Scene {
        Settings { AppearanceSettingsView().environmentObject(panels).environmentObject(player).environmentObject(presence) }
        .windowResizability(.contentSize)
        .commands { PandoraCommands(player: player, panels: panels) }
    }
}

private struct PandoraCommands: Commands {
    @ObservedObject var player: PlayerModel
    @ObservedObject var panels: PandoraPanels
    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { MercuryUpdater.shared.check() }.disabled(!MercuryUpdater.shared.configured)
        }
        CommandGroup(replacing: .toolbar) {
            Button(panels.sidebarVisible ? "Hide Sidebar" : "Show Sidebar", action: panels.toggleSidebar)
                .keyboardShortcut("s", modifiers: [.command, .control]).disabled(!player.connected)
            Toggle("Always on Top", isOn: $panels.alwaysOnTop)
        }
        CommandMenu("Playback") {
            Button("Play / Pause", action: player.toggle).disabled(!player.connected || player.stationToken == nil)
            Button("Skip Song", action: player.next).keyboardShortcut(.rightArrow, modifiers: .command)
                .disabled(!player.connected || player.stationToken == nil || player.isLoading)
            Divider()
            Button(player.liked ? "Remove Thumbs Up" : "Like Song") { player.rateCurrentTrack(positive: true) }.keyboardShortcut("l", modifiers: [.command, .shift]).disabled(!player.canRate)
            Button(player.disliked ? "Remove Thumbs Down" : "Dislike Song") { player.rateCurrentTrack(positive: false) }.keyboardShortcut("d", modifiers: [.command, .shift]).disabled(!player.canRate)
            Button("Tired of This Song", action: player.tiredOfSong)
                .keyboardShortcut("t", modifiers: [.command, .shift]).disabled(!player.canRate)
            Divider()
            Button("Volume Up") { player.changeVolume(by: 0.05) }.keyboardShortcut(.upArrow, modifiers: .command)
            Button("Volume Down") { player.changeVolume(by: -0.05) }.keyboardShortcut(.downArrow, modifiers: .command)
            Button("Mute / Unmute", action: player.toggleMute).keyboardShortcut("m", modifiers: [.command, .shift])
            if let track = player.currentTrack {
                Divider()
                Menu("Open on Pandora") {
                    PandoraLinkMenu(song: PandoraHistorySong(track))
                }
            }
        }
        CommandGroup(replacing: .windowSize) {
            Button("Minimize Player", action: panels.minimizePlayer).keyboardShortcut("m")
            Button(panels.compact.contains(.player) ? "Open Main Window" : "Switch to Mini Player") { panels.toggleCompact(.player) }
                .keyboardShortcut("1", modifiers: [.command, .shift]).disabled(!player.connected)
        }
        CommandGroup(after: .windowArrangement) {
            Button("Now Playing", action: panels.showNowPlaying).keyboardShortcut("1")
            Button(panels.showsReadingView ? "Show Artwork" : "Read Song Information", action: panels.toggleReadingView)
                .keyboardShortcut("i").disabled(!player.connected || player.currentPlaybackID == nil)
            Button("Show Stations", action: panels.showStations).keyboardShortcut("2").disabled(!player.connected)
            Button("Song History", action: panels.showSongInfo).keyboardShortcut("3").disabled(!player.connected)
        }
        CommandMenu("Account") {
            Button("Sign In") { panels.showPlayer(); player.focusLogin() }.disabled(player.connected)
            Button("Refresh Stations", action: player.refreshStations).disabled(!player.connected || player.isRefreshingStations)
            Divider()
            Button("Sign Out", action: player.signOut).disabled(!player.connected && !player.isLoggingIn)
        }
    }
}

final class PandoraApplicationDelegate: NSObject, NSApplicationDelegate {
    private let scrollbarStyling = MercuryScrollbarStyling()
    private var menuBar: MercuryMenuBarController?
    private var integrations: MacPlaybackIntegration?
    func applicationDidFinishLaunching(_ notification: Notification) {
        scrollbarStyling.start()
        AppPresence.shared.start()
        let panels = PandoraPanels.shared
        let menuBar = MercuryMenuBarController(player: panels.player, panels: panels)
        self.menuBar = menuBar
        menuBar.start(presence: AppPresence.shared)
        let integrations = MacPlaybackIntegration(player: panels.player)
        self.integrations = integrations
        integrations.start()
        MercuryUpdater.shared.start()
        PandoraPanels.shared.launch()
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        PandoraPanels.shared.showPlayer()
        return true
    }
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? { menuBar?.dockMenu() }
    func applicationWillTerminate(_ notification: Notification) {
        integrations?.stop()
        integrations = nil
        PandoraPanels.shared.player.prepareForTermination()
        PandoraPanels.shared.save()
    }
}
