import AppKit
import Combine
import SwiftUI

/// One preference always leaves a way to reach the app: Dock, menu bar, or both.
@MainActor
final class AppPresence: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case dock, menuBar, both
        var id: String { rawValue }
        var title: String {
            switch self {
            case .dock: "Dock"
            case .menuBar: "Menu Bar"
            case .both: "Dock and Menu Bar"
            }
        }
        var showsDock: Bool { self != .menuBar }
        var showsMenuBar: Bool { self != .dock }
    }
    static let shared = AppPresence()
    static let settingsKey = "mercuryAppPresence"
    private let defaults: UserDefaults
    private let applyMode: (Mode) -> Void
    private var started = false
    @Published var mode: Mode {
        didSet {
            guard mode != oldValue else { return }
            defaults.set(mode.rawValue, forKey: Self.settingsKey)
            if started { applyMode(mode) }
        }
    }
    init(defaults: UserDefaults = .standard, applyMode: @escaping (Mode) -> Void = {
        NSApp.setActivationPolicy($0.showsDock ? .regular : .accessory)
    }) {
        self.defaults = defaults
        self.applyMode = applyMode
        mode = Mode(rawValue: defaults.string(forKey: Self.settingsKey) ?? "") ?? .dock
    }
    func start() {
        guard !started else { return }
        started = true
        applyMode(mode)
    }
    var menuBarInserted: Binding<Bool> {
        Binding(get: { self.mode.showsMenuBar }, set: { inserted in
            // If macOS removes the extra, restore the Dock entry rather than stranding the app.
            if !inserted && self.mode.showsMenuBar { self.mode = .dock }
        })
    }
    static let menuBarImage: NSImage = {
        let path = MercuryArtwork.mark.applying(CGAffineTransform(scaleX: 22.0 / 1024, y: 22.0 / 1024)).cgPath
        let image = NSImage(size: NSSize(width: 22, height: 22), flipped: true) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.setFillColor(NSColor.black.cgColor)
            context.addPath(path)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        return image
    }()
}

/// AppKit owns menu tracking and submenu lifetime. Playback never mutates an
/// open menu; its contents are refreshed only when the root menu is opened.
@MainActor
final class MercuryMenuBarController: NSObject, NSMenuDelegate {
    let menu = NSMenu(title: "Mercury Radio")
    private let player: PlayerModel
    private let panels: PandoraPanels
    private let defaults: UserDefaults
    private var statusItem: NSStatusItem?
    private var presenceObserver: AnyCancellable?
    private var playerObserver: AnyCancellable?
    private var defaultsObserver: NSObjectProtocol?
    private var tracking = false
    private var coverURL: URL?
    private var cover: NSImage?
    private var coverTask: Task<Void, Never>?

    init(player: PlayerModel, panels: PandoraPanels, defaults: UserDefaults = .standard) {
        self.player = player
        self.panels = panels
        self.defaults = defaults
        super.init()
        menu.autoenablesItems = false
        menu.delegate = self
    }
    func start(presence: AppPresence) {
        guard presenceObserver == nil else { return }
        playerObserver = player.objectWillChange.debounce(for: .milliseconds(80), scheduler: RunLoop.main)
            .sink { [weak self] _ in Task { @MainActor in self?.updateStatus() } }
        defaultsObserver = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updateStatus() }
        }
        presenceObserver = presence.$mode.sink { [weak self] mode in
            self?.apply(mode)
        }
    }
    private func apply(_ mode: AppPresence.Mode) {
        if mode.showsMenuBar {
            guard statusItem == nil else { return }
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = AppPresence.menuBarImage
            item.button?.toolTip = "Mercury Radio"
            item.button?.setAccessibilityLabel("Mercury Radio")
            item.menu = menu
            statusItem = item
            updateStatus()
        } else if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }
    func menuWillOpen(_ menu: NSMenu) { if menu === self.menu { tracking = true } }
    func menuDidClose(_ menu: NSMenu) { if menu === self.menu { tracking = false; updateStatus() } }
    private func updateStatus() {
        guard !tracking, let item = statusItem, let button = item.button else { return }
        if coverURL != player.artworkURL {
            coverURL = player.artworkURL; cover = nil; coverTask?.cancel()
            if let url = coverURL {
                coverTask = Task { [weak self] in
                    do {
                        let (data, response) = try await URLSession.shared.data(from: url)
                        guard let self, !Task.isCancelled, self.coverURL == url,
                              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 5_000_000,
                              let image = NSImage(data: data) else { return }
                        image.size = NSSize(width: 18, height: 18)
                        self.cover = image; self.updateStatus()
                    } catch { }
                }
            }
        }
        let showTitle = defaults.bool(forKey: "menuBarSongTitle") && player.currentTrack != nil
        button.title = showTitle ? " " + String(player.title.prefix(40)) : ""
        item.length = showTitle ? NSStatusItem.variableLength : NSStatusItem.squareLength
        switch defaults.string(forKey: "menuBarIcon") ?? "logo" {
        case "artwork": button.image = cover ?? AppPresence.menuBarImage
        case "status": button.image = NSImage(systemSymbolName: player.isPlaying ? "play.fill" : "pause.fill", accessibilityDescription: nil)
        case "none" where showTitle: button.image = nil
        default: button.image = AppPresence.menuBarImage
        }
        button.toolTip = player.currentTrack == nil ? "Mercury Radio" : "\(player.title)\n\(player.artist) · \(player.album)\n\(player.station)\n\(player.isPlaying ? "Playing" : "Paused")"
    }
    func dockMenu() -> NSMenu {
        let dock = NSMenu(title: "Mercury Radio")
        dock.autoenablesItems = false
        for (title, action, enabled) in [
            (player.isPlaying ? "Pause" : "Play", "play", player.connected && player.stationToken != nil),
            ("Skip Song", "skip", player.connected && player.stationToken != nil && !player.isLoading),
            ("Thumbs Up", "up", player.canRate), ("Thumbs Down", "down", player.canRate),
            ("Tired of This Song", "tired", player.canRate), ("Show Main Window", "player", true), ("Mini Player", "mini", player.connected),
            ("Show Stations", "stations", player.connected), ("Song History", "info", player.connected)
        ] {
            let item = NSMenuItem(title: title, action: #selector(performAction(_:)), keyEquivalent: "")
            item.target = self; item.representedObject = action; item.isEnabled = enabled
            dock.addItem(item)
        }
        return dock
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === self.menu, !tracking else { return }
        rebuildMenu()
    }
    func rebuildMenu() {
        menu.removeAllItems()
        if player.connected, player.currentTrack != nil {
            for text in [player.title, player.artist, player.station] where !text.isEmpty {
                let item = NSMenuItem(title: text, action: nil, keyEquivalent: "")
                item.isEnabled = false
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }
        let playing = player.isPlaying || player.isLoading
        add(playing ? "Pause" : "Play", operation: "play", symbol: playing ? "pause.fill" : "play.fill",
            enabled: player.connected && player.stationToken != nil)
        add("Skip Song", operation: "skip", symbol: "forward.end.fill",
            enabled: player.connected && player.stationToken != nil && !player.isLoading)
        add(player.liked ? "Remove Thumbs Up" : "Thumbs Up", operation: "up", symbol: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup", enabled: player.canRate)
        add(player.disliked ? "Remove Thumbs Down" : "Thumbs Down", operation: "down", symbol: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown", enabled: player.canRate)

        add("Tired of This Song", operation: "tired", symbol: "zzz", enabled: player.canRate)
        let change = NSMenuItem(title: "Change Station", action: nil, keyEquivalent: "")
        let stations = NSMenu(title: "Change Station")
        stations.autoenablesItems = false
        let order = StationOrder(rawValue: defaults.string(forKey: "stationOrder") ?? "") ?? .recentlyPlayed
        for station in order.sorted(player.stations) {
            let item = NSMenuItem(title: station.stationName, action: #selector(changeStation(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = station.stationToken
            item.state = player.stationToken == station.stationToken ? .on : .off
            item.isEnabled = player.connected
            stations.addItem(item)
        }
        change.submenu = stations
        change.isEnabled = player.connected && !stations.items.isEmpty
        menu.addItem(change)
        menu.addItem(.separator())
        add("Show Main Window", operation: "player", symbol: "play.rectangle")
        add("Mini Player", operation: "mini", symbol: "pip.enter", enabled: player.connected)
        add("Show Stations", operation: "stations", symbol: "list.bullet", enabled: player.connected)
        add("Song History", operation: "info", symbol: "clock.arrow.circlepath", enabled: player.connected)
        if !player.connected { add("Sign In…", operation: "login") }
        menu.addItem(.separator())
        add("Settings…", operation: "settings", key: ",")
        add("Quit Mercury Radio", operation: "quit", key: "q")
    }
    private func add(_ title: String, operation: String, symbol: String? = nil, enabled: Bool = true, key: String = "") {
        let item = NSMenuItem(title: title, action: #selector(performAction(_:)), keyEquivalent: key)
        item.target = self
        item.representedObject = operation
        item.isEnabled = enabled
        if let symbol { item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        menu.addItem(item)
    }
    @objc func changeStation(_ item: NSMenuItem) {
        guard player.connected, let token = item.representedObject as? String,
              player.stations.contains(where: { $0.stationToken == token }) else { return }
        if token == player.stationToken { player.play() }
        else { player.selectStation(token: token) }
    }
    @objc private func performAction(_ item: NSMenuItem) {
        switch item.representedObject as? String {
        case "play": player.toggle()
        case "skip": player.next()
        case "up": player.rateCurrentTrack(positive: true)
        case "down": player.rateCurrentTrack(positive: false)
        case "tired": player.tiredOfSong()
        case "player": show { panels.showPlayer() }
        case "mini": show { panels.enterMiniPlayer() }
        case "stations": show { panels.showStations() }
        case "info": show { panels.showSongInfo() }
        case "login": show { panels.showPlayer(); player.focusLogin() }
        case "settings": show { Self.openSettings(in: NSApp.mainMenu) }
        case "quit": NSApp.terminate(nil)
        default: break
        }
    }
    private func show(_ action: () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        action()
    }
    /// Invoke the Settings command supplied by the existing SwiftUI Settings
    /// scene, including in accessory mode, without private selectors.
    @discardableResult
    static func openSettings(in menu: NSMenu?) -> Bool {
        guard let menu else { return false }
        for (index, item) in menu.items.enumerated() {
            if item.keyEquivalent == ",", item.keyEquivalentModifierMask.contains(.command), item.action != nil {
                menu.performActionForItem(at: index)
                return true
            }
            if openSettings(in: item.submenu) { return true }
        }
        return false
    }
}
