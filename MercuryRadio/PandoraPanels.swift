import AppKit
import SwiftUI
import Combine

/// Owns desktop presentation only. Both windows share the same playback model;
/// hiding the main window for the mini-player preserves its navigation and lists.
@MainActor
final class PandoraPanels: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = PandoraPanels()
    enum Panel: String, Codable, Hashable { case player, stations, songInfo }
    enum SidebarTab: String, CaseIterable, Identifiable {
        case stations, history
        var id: String { rawValue }
        var title: String { self == .stations ? "Stations" : "History" }
    }
    private static let frameKey = "mercuryDesktopFrameV2"
    private static let miniFrameKey = "mercuryMiniPlayerFrameV2"
    static let defaultSize = CGSize(width: 640, height: 680)
    static let minimumSize = defaultSize
    let usesSavedCredentials: Bool
    let player: PlayerModel
    private let defaults: UserDefaults
    private let presentsWindows: Bool
    private var observers: Set<AnyCancellable> = []
    private var restoring = false
    private var restoresMiniAfterLogin: Bool
    private(set) var mainWindow: NSWindow?
    private(set) var miniPlayerWindow: NSWindow?
    @Published private(set) var compact: Set<Panel> = []
    @Published var sidebarVisible: Bool {
        didSet { defaults.set(sidebarVisible, forKey: "macSidebarVisible") }
    }
    @Published var sidebarTab: SidebarTab {
        didSet { defaults.set(sidebarTab.rawValue, forKey: "macSidebarTab") }
    }
    @Published var showsSongDetails = false
    @Published private(set) var showsReadingView = false
    @Published var selectedHistoryID: UUID?
    @Published var search = ""
    @Published var historySearch = ""
    @Published var loginEmail = ""
    @Published var loginPassword = ""
    @Published var rememberLogin = false
    var loginDraftLoaded = false
    var didAttemptStartupLogin = false
    @Published var alwaysOnTop: Bool {
        didSet {
            defaults.set(alwaysOnTop, forKey: "alwaysOnTop")
            for window in [mainWindow, miniPlayerWindow] {
                window?.level = alwaysOnTop ? .floating : .normal
            }
        }
    }

    init(player: PlayerModel = PlayerModel(), defaults: UserDefaults = .standard, presentsWindows: Bool = true, usesSavedCredentials: Bool = true) {
        self.usesSavedCredentials = usesSavedCredentials
        self.player = player
        self.defaults = defaults
        self.presentsWindows = presentsWindows
        restoresMiniAfterLogin = defaults.bool(forKey: "macMiniPlayerActive")
        sidebarVisible = defaults.object(forKey: "macSidebarVisible") as? Bool ?? true
        sidebarTab = SidebarTab(rawValue: defaults.string(forKey: "macSidebarTab") ?? "") ?? .stations
        alwaysOnTop = defaults.bool(forKey: "alwaysOnTop")
        super.init()
        player.$connected.dropFirst().receive(on: RunLoop.main).sink { [weak self] connected in
            guard let self else { return }
            if connected {
                loginPassword = ""
                loginDraftLoaded = false
                if restoresMiniAfterLogin && mainWindow != nil {
                    restoresMiniAfterLogin = false
                    enterMiniPlayer()
                }
            } else {
                selectedHistoryID = nil
                showsSongDetails = false
                showsReadingView = false
                search = ""
                historySearch = ""
                showPlayer()
            }
        }.store(in: &observers)
        player.$loginFocusRequest.dropFirst().receive(on: RunLoop.main).sink { [weak self] _ in
            self?.showPlayer()
        }.store(in: &observers)
    }

    func launch() {
        guard mainWindow == nil else { showPlayer(); return }
        restoring = true
        let frame = restoredFrame(key: Self.frameKey, size: Self.defaultSize)
        let window = MercuryDesktopWindow(frame: frame, player: player)
        window.delegate = self
        window.level = alwaysOnTop ? .floating : .normal
        let host = NSHostingController(rootView: ContentView().environmentObject(player).environmentObject(self))
        host.sizingOptions = []
        window.contentViewController = host
        window.setFrame(frame, display: false)
        mainWindow = window
        restoring = false
        present(mainWindow)
        // A new layout version deliberately leaves the old panel frames intact.
        // Only the explicitly saved new mini-player preference is restored.
        if player.connected && defaults.bool(forKey: "macMiniPlayerActive") { enterMiniPlayer() }
    }

    func showPlayer() {
        restoresMiniAfterLogin = false
        compact = []
        miniPlayerWindow?.orderOut(nil)
        defaults.set(false, forKey: "macMiniPlayerActive")
        present(mainWindow)
    }

    func showNowPlaying() {
        showsReadingView = false
        selectedHistoryID = nil
        showsSongDetails = false
        showPlayer()
    }

    func showStations() {
        guard player.connected else { showPlayer(); return }
        sidebarTab = .stations
        sidebarVisible = true
        showNowPlaying()
    }

    func showSongInfo() {
        guard player.connected else { showPlayer(); return }
        showsReadingView = false
        sidebarTab = .history
        sidebarVisible = true
        selectedHistoryID = player.currentPlaybackID ?? player.songInfoEntries.last?.id
        showsSongDetails = true
        showPlayer()
    }

    func selectHistory(_ id: UUID?) {
        if id != nil { showsReadingView = false }
        selectedHistoryID = id
        showsSongDetails = id != nil
    }

    /// Toggle the current-song reader without changing sidebar navigation.
    func toggleReadingView() {
        if showsReadingView { hideReadingView(); return }
        guard player.connected, player.currentTrack != nil else { return }
        showsSongDetails = false
        showsReadingView = true
    }

    /// Return from reading to the artwork, retaining the sidebar's current state.
    func hideReadingView() { showsReadingView = false }

    func toggleSidebar() { sidebarVisible.toggle() }

    func toggleCompact(_ panel: Panel) {
        guard panel == .player else { toggleSidebar(); return }
        if compact.contains(.player) { showPlayer() }
        else { enterMiniPlayer() }
    }

    func enterMiniPlayer() {
        guard player.connected else { showPlayer(); return }
        if miniPlayerWindow == nil {
            let frame = restoredFrame(key: Self.miniFrameKey, size: CGSize(width: 400, height: 200))
            let window = MercuryDesktopWindow(frame: frame, player: player, mini: true)
            window.delegate = self
            window.level = alwaysOnTop ? .floating : .normal
            let host = NSHostingController(rootView: MacMiniPlayerView().environmentObject(player).environmentObject(self))
            host.sizingOptions = []
            window.contentViewController = host
            window.setFrame(frame, display: false)
            miniPlayerWindow = window
        }
        compact = [.player]
        mainWindow?.orderOut(nil)
        defaults.set(true, forKey: "macMiniPlayerActive")
        present(miniPlayerWindow)
    }

    func isVisible(_ panel: Panel) -> Bool {
        switch panel {
        case .player: return (compact.contains(.player) ? miniPlayerWindow : mainWindow)?.isVisible == true
        case .stations: return sidebarVisible && sidebarTab == .stations && !compact.contains(.player)
        case .songInfo: return sidebarVisible && sidebarTab == .history && !compact.contains(.player)
        }
    }

    func toggleVisibility(_ panel: Panel) {
        if panel == .player { showPlayer() }
        else if isVisible(panel) { sidebarVisible = false }
        else if panel == .stations { showStations() }
        else { showSongInfo() }
    }

    func resetWindowLayout() {
        showsReadingView = false
        sidebarVisible = true
        sidebarTab = .stations
        showsSongDetails = false
        selectedHistoryID = nil
        defaults.removeObject(forKey: Self.frameKey)
        defaults.removeObject(forKey: Self.miniFrameKey)
        let frame = restoredFrame(key: Self.frameKey, size: Self.defaultSize)
        mainWindow?.setFrame(frame, display: presentsWindows)
        miniPlayerWindow?.setFrame(restoredFrame(key: Self.miniFrameKey, size: CGSize(width: 400, height: 200)), display: false)
        showPlayer()
        save()
    }

    func save() {
        guard !restoring else { return }
        if let mainWindow { defaults.set(NSStringFromRect(mainWindow.frame), forKey: Self.frameKey) }
        if let miniPlayerWindow { defaults.set(NSStringFromRect(miniPlayerWindow.frame), forKey: Self.miniFrameKey) }
    }

    func close(_ panel: Panel) {
        if panel == .player {
            mainWindow?.orderOut(nil)
            miniPlayerWindow?.orderOut(nil)
        } else { sidebarVisible = false }
        save()
    }

    func minimizePlayer() { (compact.contains(.player) ? miniPlayerWindow : mainWindow)?.miniaturize(nil) }
    func minimize(_ panel: Panel) { minimizePlayer() }
    func windowShouldClose(_ sender: NSWindow) -> Bool { close(.player); return false }
    func windowDidMove(_ notification: Notification) { save() }
    func windowDidEndLiveResize(_ notification: Notification) { save() }

    private func present(_ window: NSWindow?) {
        guard let window else { return }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if presentsWindows { window.makeKeyAndOrderFront(nil) }
    }

    private func restoredFrame(key: String, size: CGSize) -> CGRect {
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        var frame = CGRect(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2, width: size.width, height: size.height)
        if let saved = defaults.string(forKey: key) {
            let candidate = NSRectFromString(saved)
            if candidate.minX.isFinite, candidate.minY.isFinite, candidate.width.isFinite, candidate.height.isFinite,
               candidate.width > 0, candidate.height > 0 { frame = CGRect(origin: candidate.origin, size: size) }
        }
        let target = NSScreen.screens.first { $0.visibleFrame.contains(frame) }?.visibleFrame ?? screen
        frame.origin.x = min(max(frame.minX, target.minX), target.maxX - frame.width).rounded()
        frame.origin.y = min(max(frame.minY, target.minY), target.maxY - frame.height).rounded()
        return frame
    }
}
