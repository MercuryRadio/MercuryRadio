import AppKit
import SwiftUI

/// Separate offline app. In-memory service, silent audio, no credentials or
/// authenticated network requests. All stations and songs are fictional.
@main struct UIPreviewApp: App {
    @NSApplicationDelegateAdaptor(PreviewDelegate.self) var delegate
    var body: some Scene {
        Settings {
            if let panels = delegate.panels {
                AppearanceSettingsView().environmentObject(panels).environmentObject(panels.player)
                    .environmentObject(delegate.presence)
            }
        }
        .commands {
            CommandMenu("Preview") {
                Button("Now Playing") { delegate.panels?.showNowPlaying() }.keyboardShortcut("1")
                Button("Stations") { delegate.panels?.showStations() }.keyboardShortcut("2")
                Button("Read Song Information") { delegate.panels?.toggleReadingView() }.keyboardShortcut("i")
                Button("History") { delegate.panels?.showSongInfo() }.keyboardShortcut("3")
                Button("Toggle Sidebar") { delegate.panels?.toggleSidebar() }.keyboardShortcut("s", modifiers: [.command, .control])
                Button("Mini Player") { delegate.panels?.toggleCompact(.player) }.keyboardShortcut("1", modifiers: [.command, .shift])
            }
        }
    }
}

final class PreviewDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published var panels: PandoraPanels?
    private let scrollbarStyling = MercuryScrollbarStyling()
    private let defaults = UserDefaults(suiteName: "Mercury.OfflinePreview")!
    let presence = AppPresence(defaults: UserDefaults(suiteName: "Mercury.OfflinePreview")!, applyMode: { _ in })
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        scrollbarStyling.start()
        defaults.set(false, forKey: "autoplayLastStation")
        defaults.set(false, forKey: "syncSongHistoryWithICloud")
        defaults.set(true, forKey: "macSidebarVisible")
        let api = RadioTestAPI()
        api.trackArtworkURL = nil
        api.trackTitle = "The Quiet Between"
        api.trackArtist = "Mercury Sessions"
        api.trackAlbum = "Small Hours"
        api.stationList = ["Ambient Focus", "Evening Acoustic", "Indie Discoveries", "Late Night Jazz", "Piano & Peace", "Sunday Morning", "Synthwave", "Warm Electronic"].enumerated().map {
            PandoraStation(stationToken: "fixture-\($0.offset)", stationName: $0.element, addedAt: Date(timeIntervalSince1970: Double($0.offset) * 86_400))
        }
        api.songMetadata = PandoraSongInfo(lyrics: "The room is still, the morning slow\nA little light begins to show\nBetween the notes, a place to stay\nAnd let the quiet lead the way.", biography: "Mercury Sessions is a fictional studio collective created for this interface preview.")
        let session = RadioSession(pandora: api, historyStore: MemoryPlaybackHistoryStore(), playbackStore: MemoryPlaybackStateStore())
        let player = PlayerModel(session: session, audio: PreviewSilentAudio(), defaults: defaults)
        let panels = PandoraPanels(player: player, defaults: defaults, usesSavedCredentials: false)
        self.panels = panels
        panels.loginDraftLoaded = true
        panels.launch()
        panels.resetWindowLayout()
        Task {
            session.signIn(email: "preview@example.invalid", password: "offline")
            let assertions = RadioAssertions()
            try? await assertions.wait("preview login", until: { player.connected })
            session.selectStation(token: "fixture-3")
            try? await assertions.wait("preview song", until: { player.currentTrack != nil })
            player.title = "The Quiet Between"
            player.artist = "Mercury Sessions"
            player.elapsed = 78
            player.duration = 224
        }
    }
}

@MainActor private final class PreviewSilentAudio: AudioPlayback {
    var volume = 0.5
    var canResume = true
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    func start(_ url: URL) { onProgress?(0, 224, true) }
    func start(_ url: URL, at position: Double) { onProgress?(position, 224, true) }
    func play() { onProgress?(78, 224, true) }
    func pause() { onProgress?(78, 224, false) }
    func clear() {}
}
