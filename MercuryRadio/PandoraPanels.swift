import AppKit
import SwiftUI
import Combine

/// Owns the player and its companion windows. Playback and account state are shared.
@MainActor
final class PandoraPanels: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = PandoraPanels()
    enum Panel: String, Codable, Hashable { case player, stations, songInfo }
    private struct WindowState: Codable {
        var panel: Panel
        var frame: CGRect
        var expandedSize: CGSize
        var compact: Bool
        var open: Bool
    }
    private static let defaultPlayerSize = CGSize(width: 320, height: 420)
    private static let defaultStationsSize = CGSize(width: 300, height: 420)
    private static let defaultSongInfoSize = CGSize(
        width: defaultPlayerSize.width + defaultStationsSize.width,
        height: defaultPlayerSize.height)
    private static let layoutKey = "mercuryWindowLayoutV1"
    private var savedLayout: [WindowState]?
    private var restoringLayout = false
    private(set) var openPanels: Set<Panel> = [.player]
    let player: PlayerModel
    @Published private(set) var compact: Set<Panel> = []
    private var expandedSizes: [Panel: CGSize] = [:]
    private var stationsHiddenForMinimize = false
    private var songInfoHiddenForMinimize = false
    private var loginFocusObserver: AnyCancellable?
    @Published var search = ""
    @Published var loginEmail = ""
    @Published var loginPassword = ""
    @Published var rememberLogin = false
    var loginDraftLoaded = false
    var didAttemptStartupLogin = false
    private(set) var mainWindow: NSWindow?
    private(set) var stationsWindow: NSWindow?
    private(set) var songInfoWindow: NSWindow?
    private var drag: DockingDragSession?
    private var dragWindows: [NSWindow] = []
    @Published var alwaysOnTop: Bool {
        didSet {
            defaults.set(alwaysOnTop, forKey: "alwaysOnTop")
            for window in [mainWindow, stationsWindow, songInfoWindow] {
                window?.level = alwaysOnTop ? .floating : .normal
            }
        }
    }
    private let defaults: UserDefaults
    private let presentsWindows: Bool
    private var connectedObserver: AnyCancellable?
    private var stationSelectionObserver: AnyCancellable?
    private var hasSelectedStation = false
    private var stationSession = 0

    init(player: PlayerModel = PlayerModel(), defaults: UserDefaults = .standard, presentsWindows: Bool = true) {
        self.player = player
        self.defaults = defaults
        self.alwaysOnTop = defaults.bool(forKey: "alwaysOnTop")
        self.presentsWindows = presentsWindows
        if let data = defaults.data(forKey: Self.layoutKey) {
            self.savedLayout = try? JSONDecoder().decode([WindowState].self, from: data)
        }
        super.init()
        connectedObserver = player.$connected.dropFirst().sink { [weak self] connected in
            if connected { self?.loginPassword = ""; self?.loginDraftLoaded = false }
            else {
                // @Published emits before PlayerModel assigns connected=false.
                self?.save()
                self?.hasSelectedStation = false; self?.stationSession += 1
            }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.player.connected == connected else { return }
                if connected {
                    self.restoreLayout()
                } else {
                    // Authentication temporarily needs an expanded player. Keep
                    // the saved listening layout intact until the next login.
                    self.restoringLayout = true
                    if self.compact.contains(.player) { self.toggleCompact(.player) }
                    self.hide(self.stationsWindow)
                    self.hide(self.songInfoWindow)
                    self.showPlayer()
                    self.restoringLayout = false
                }
            }
        }
        stationSelectionObserver = player.$stationToken.removeDuplicates().sink { [weak self] token in
            guard let self, token != nil, player.connected, !hasSelectedStation else { return }
            hasSelectedStation = true
            guard defaults.bool(forKey: "showSongInfoOnFirstStation") else { return }
            let session = stationSession
            // PlayerModel publishes before assigning stationToken. Open on the
            // next turn, after the selection and login window updates finish.
            DispatchQueue.main.async { [weak self] in
                guard let self, stationSession == session, player.connected, player.stationToken != nil else { return }
                showSongInfo()
            }
        }
        loginFocusObserver = player.$loginFocusRequest.dropFirst().sink { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, !self.player.connected else { return }
                if self.compact.contains(.player) { self.toggleCompact(.player) }
                self.showPlayer()
            }
        }
    }
    func launch() {
        guard mainWindow == nil else { showPlayer(); return }
        restoringLayout = true
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        var frame = CGRect(x: screen.midX - Self.defaultPlayerSize.width / 2, y: screen.midY - Self.defaultPlayerSize.height / 2, width: Self.defaultPlayerSize.width, height: Self.defaultPlayerSize.height)
        if let saved = defaults.string(forKey: "pandoraPlayerFrame") {
            let restored = NSRectFromString(saved)
            // Restore position, not a size saved before the panels became fixed-size.
            let positioned = CGRect(origin: restored.origin, size: frame.size)
            if validFrame(positioned, minimum: frame.size) { frame = positioned }
        }
        // AppKit can expand a half-point origin to an integral frame, turning
        // the fixed 320-point player into 321 points on an odd-width desktop.
        frame.origin = CGPoint(x: frame.minX.rounded(), y: frame.minY.rounded())
        let window = PandoraPanelWindow(frame: frame, title: "Mercury Radio", identifier: "player", minimumSize: CGSize(width: 300, height: 380))
        window.delegate = self
        window.level = alwaysOnTop ? .floating : .normal
        let host = NSHostingView(rootView: ContentView().environmentObject(player).environmentObject(self))
        host.sizingOptions = []
        window.setPanelContent(host)
        mainWindow = window
        present(window)
        restoringLayout = false
        if player.connected { restoreLayout() }
    }
    private func restoreLayout() {
        guard mainWindow != nil else { return }
        stationsHiddenForMinimize = false
        songInfoHiddenForMinimize = false
        guard let layout = savedLayout, !layout.isEmpty else {
            showPlayer()
            showStations(docked: true)
            return
        }
        restoringLayout = true
        // Create the windows first; default docking must not move frames that
        // have already been restored. Closed companions also retain their frame.
        if layout.contains(where: { $0.panel == .stations }) { showStations() }
        if layout.contains(where: { $0.panel == .songInfo }) { showSongInfo() }
        compact = []
        expandedSizes = [:]
        openPanels = Set(layout.filter(\.open).map(\.panel))
        for state in layout {
            guard let window = panelWindows.first(where: { $0.0 == state.panel })?.1 else { continue }
            let minWidth: CGFloat = state.panel == .songInfo ? 560 : (state.panel == .player ? 300 : 280)
            let minHeight: CGFloat = state.compact ? 36 : (state.panel == .songInfo ? 400 : 380)
            var frame = state.frame
            if state.panel == .player { frame.size = CGSize(width: Self.defaultPlayerSize.width, height: state.compact ? 36 : Self.defaultPlayerSize.height) }
            if state.compact { frame.size.height = 36 }
            if state.compact { compact.insert(state.panel) }
            let expanded = state.expandedSize
            expandedSizes[state.panel] = CGSize(width: max(minWidth, frame.width),
                height: expanded.height.isFinite ? max(state.panel == .songInfo ? 400 : 380, expanded.height) : Self.defaultSongInfoSize.height)
            window.minSize = CGSize(width: minWidth, height: minHeight)
            if frame.width.isFinite, frame.height.isFinite, frame.minX.isFinite, frame.minY.isFinite,
               frame.width >= minWidth, frame.height >= minHeight {
                // A monitor may have disappeared since the last run.
                let screens = NSScreen.screens.map(\.visibleFrame)
                if !screens.contains(where: { $0.contains(frame) }), let screen = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
                    frame.size.width = min(frame.width, screen.width)
                    frame.size.height = min(frame.height, screen.height)
                    frame.origin.x = min(max(frame.minX, screen.minX), screen.maxX - frame.width)
                    frame.origin.y = min(max(frame.minY, screen.minY), screen.maxY - frame.height)
                }
                window.setFrame(frame, display: presentsWindows)
            }
            if state.open { present(window) } else { hide(window) }
        }
        restoringLayout = false
        save()
    }

    /// Reset only the window layout; account and playback preferences stay intact.
    func resetWindowLayout() {
        restoringLayout = true
        savedLayout = nil
        for key in [Self.layoutKey, "pandoraPlayerFrame", "stationsFrame", "songInfoFrame"] {
            defaults.removeObject(forKey: key)
        }
        let screen = mainWindow?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        compact = []
        expandedSizes = [:]
        stationsHiddenForMinimize = false
        songInfoHiddenForMinimize = false
        openPanels = player.connected ? [.player, .stations] : [.player]
        for (panel, window) in panelWindows {
            window.minSize = CGSize(width: panel == .songInfo ? 560 : (panel == .player ? 300 : 280),
                                    height: panel == .songInfo ? 400 : 380)
            if window.isMiniaturized { window.deminiaturize(nil) }
        }
        mainWindow?.setFrame(CGRect(x: (screen.midX - Self.defaultPlayerSize.width / 2).rounded(), y: (screen.midY - Self.defaultPlayerSize.height / 2).rounded(), width: Self.defaultPlayerSize.width, height: Self.defaultPlayerSize.height), display: presentsWindows)
        stationsWindow?.setFrame(CGRect(x: screen.midX + Self.defaultPlayerSize.width / 2, y: screen.midY - Self.defaultStationsSize.height / 2, width: Self.defaultStationsSize.width, height: Self.defaultStationsSize.height), display: presentsWindows)
        songInfoWindow?.setFrame(CGRect(x: screen.midX - Self.defaultSongInfoSize.width / 2, y: screen.midY - Self.defaultSongInfoSize.height / 2, width: Self.defaultSongInfoSize.width, height: Self.defaultSongInfoSize.height), display: presentsWindows)
        hide(songInfoWindow)
        showPlayer()
        if player.connected { showStations(docked: true) }
        else { hide(stationsWindow) }
        restoringLayout = false
        save()
    }

    private func validFrame(_ frame: CGRect, minimum: CGSize) -> Bool {
        frame.minX.isFinite && frame.minY.isFinite && frame.width.isFinite && frame.height.isFinite
            && frame.width >= minimum.width && frame.height >= minimum.height
            && NSScreen.screens.contains { $0.visibleFrame.intersection(frame).width > 100 && $0.visibleFrame.intersection(frame).height > 60 }
    }
    func showPlayer() {
        if mainWindow?.isMiniaturized == true { mainWindow?.deminiaturize(nil) }
        if let mainWindow { present(mainWindow) }
    }
    func showStations() { showStations(docked: false) }
    func isVisible(_ panel: Panel) -> Bool {
        guard let window = panelWindows.first(where: { $0.0 == panel })?.1 else { return false }
        return window.isVisible && !window.isMiniaturized
    }
    func toggleVisibility(_ panel: Panel) {
        if isVisible(panel) { close(panel) }
        else {
            switch panel {
            case .player: showPlayer()
            case .stations: showStations()
            case .songInfo: showSongInfo()
            }
        }
    }
    private func present(_ window: NSWindow) {
        if !restoringLayout, player.connected,
           let panel = panelWindows.first(where: { $0.1 === window })?.0 {
            openPanels.insert(panel)
        }
        if presentsWindows { window.makeKeyAndOrderFront(nil) }
        objectWillChange.send()
        save()
    }
    private func hide(_ window: NSWindow?) {
        window?.orderOut(nil)
        objectWillChange.send()
    }
    private func showStations(docked: Bool) {
        guard player.connected else { showPlayer(); return }
        guard let main = mainWindow else { return }
        if let window = stationsWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            if docked { dockStations(window, beside: main) }
            present(window)
            return
        }
        let frame = CGRect(x: main.frame.maxX, y: main.frame.minY, width: Self.defaultStationsSize.width, height: main.frame.height)
        let window = PandoraPanelWindow(frame: frame, title: "Mercury Radio — Stations", identifier: "stations", minimumSize: CGSize(width: 280, height: 380), resizable: true)
        window.delegate = self
        window.level = alwaysOnTop ? .floating : .normal
        let content = StationsPanelView().environmentObject(player).environmentObject(self)
            .tint(MercuryTheme.accent)
            .ignoresSafeArea(.container, edges: .top)
        let host = NSHostingView(rootView: content)
        host.sizingOptions = []
        window.setPanelContent(host)
        window.setFrame(frame, display: false)
        stationsWindow = window
        dockStations(window, beside: main)
        present(window)
        save()
    }
    func showSongInfo() {
        guard player.connected, let main = mainWindow else { return }
        if let window = songInfoWindow {
            if window.isMiniaturized { window.deminiaturize(nil) }
            present(window)
            return
        }
        var size = Self.defaultSongInfoSize
        if let saved = defaults.string(forKey: "songInfoFrame") {
            let restored = NSRectFromString(saved)
            if restored.width.isFinite, restored.height.isFinite, restored.width >= 560, restored.height >= 400 {
                size = restored.size
            }
        }
        let frame = CGRect(origin: main.frame.origin, size: size)
        let window = PandoraPanelWindow(frame: frame, title: "Mercury Radio — Song Info", identifier: "songInfo",
                                        minimumSize: CGSize(width: 560, height: 400), resizable: true)
        window.delegate = self
        window.level = alwaysOnTop ? .floating : .normal
        let host = NSHostingView(rootView: SongInfoView().environmentObject(player).environmentObject(self)
            .tint(MercuryTheme.accent).ignoresSafeArea(.container, edges: .top))
        host.sizingOptions = []
        window.setPanelContent(host)
        songInfoWindow = window
        dockSongInfo(window, beside: stationsWindow ?? main)
        present(window)
        save()
    }
    private func dockSongInfo(_ songInfo: NSWindow, beside anchor: NSWindow) {
        let companions = panelWindows.map(\.1).filter { $0 !== songInfo }
        guard let index = companions.firstIndex(where: { $0 === anchor }) else { return }
        let frames = companions.map(\.frame)
        let attached = DockingGeometry.connected(to: index, frames: frames)
        var frame = CGRect(x: anchor.frame.maxX, y: anchor.frame.maxY - songInfo.frame.height,
                           width: songInfo.frame.width, height: songInfo.frame.height)
        // Move the attached group together when the new companion needs room.
        // Detached windows retain their positions.
        if let screen = anchor.screen?.visibleFrame {
            let bounds = attached.reduce(frame) { $0.union(frames[$1]) }
            let x = min(max(bounds.minX, screen.minX), max(screen.minX, screen.maxX - bounds.width))
            let y = min(max(bounds.minY, screen.minY), max(screen.minY, screen.maxY - bounds.height))
            let dx = x - bounds.minX, dy = y - bounds.minY
            for i in attached {
                companions[i].setFrame(frames[i].offsetBy(dx: dx, dy: dy), display: presentsWindows, animate: false)
            }
            frame = frame.offsetBy(dx: dx, dy: dy)
        }
        songInfo.setFrame(frame, display: presentsWindows, animate: false)
    }
    private func dockStations(_ stations: NSWindow, beside main: NSWindow) {
        var frame = main.frame
        let width = stations.frame.width
        if let screen = main.screen?.visibleFrame, frame.width + width <= screen.width {
            frame.origin.x = min(max(frame.minX, screen.minX), screen.maxX - frame.width - width)
        }
        if main.frame != frame { main.setFrame(frame, display: presentsWindows, animate: false) }
        stations.setFrame(CGRect(x: frame.maxX, y: frame.minY, width: width, height: frame.height), display: presentsWindows, animate: false)
    }
    private var panelWindows: [(Panel, NSWindow)] {
        [(Panel.player, mainWindow), (.stations, stationsWindow), (.songInfo, songInfoWindow)]
            .compactMap { panel, window in window.map { (panel, $0) } }
    }
    func beginDrag(_ panel: Panel, point: CGPoint, independent: Bool) {
        let pairs = panelWindows.filter { $0.0 == panel || $0.1.isVisible }
        guard let anchor = pairs.firstIndex(where: { $0.0 == panel }) else { return }
        dragWindows = pairs.map(\.1)
        drag = DockingDragSession(anchor: anchor, frames: dragWindows.map(\.frame), pointer: point,
                                  moveConnectedGroup: panel == .player && !independent)
        if presentsWindows { for window in dragWindows { window.orderFront(nil) } }
    }
    func updateDrag(point: CGPoint, snapping: Bool) {
        guard var session = drag else { return }
        let frames = session.update(pointer: point, screens: NSScreen.screens.map(\.visibleFrame), snapping: snapping)
        drag = session
        for (index, frame) in frames {
            let window = dragWindows[index]
            // A captured edge often produces the same frame on successive events.
            // Do not ask AppKit to re-layout/redraw an unmoving panel.
            if window.frame != frame { window.setFrame(frame, display: true, animate: false) }
        }
    }
    func endDrag() { drag = nil; dragWindows = []; save() }
    func save() {
        guard !restoringLayout else { return }
        if player.connected {
            let layout = panelWindows.map { panel, window in
                WindowState(panel: panel, frame: window.frame,
                            expandedSize: expandedSizes[panel] ?? window.frame.size,
                            compact: compact.contains(panel), open: openPanels.contains(panel))
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            if let data = try? encoder.encode(layout) {
                savedLayout = layout
                defaults.set(data, forKey: Self.layoutKey)
            }
        }
        if let window = mainWindow {
            var frame = window.frame
            if compact.contains(.player), let size = expandedSizes[.player] {
                frame = DockingGeometry.resizedGroup(frames: [frame], sizes: [size], anchor: 0, screens: NSScreen.screens.map(\.visibleFrame))[0]
            }
            defaults.set(NSStringFromRect(frame), forKey: "pandoraPlayerFrame")
        }
        if let window = stationsWindow { defaults.set(NSStringFromRect(window.frame), forKey: "stationsFrame") }
        saveSongInfoFrame()
    }
    private func saveSongInfoFrame() {
        guard let window = songInfoWindow else { return }
        var frame = window.frame
        if compact.contains(.songInfo), let size = expandedSizes[.songInfo] {
            let expandedSize = CGSize(width: frame.width, height: size.height)
            frame = DockingGeometry.resizedGroup(frames: [frame], sizes: [expandedSize], anchor: 0, screens: NSScreen.screens.map(\.visibleFrame))[0]
        }
        defaults.set(NSStringFromRect(frame), forKey: "songInfoFrame")
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        if sender === mainWindow {
            hide(stationsWindow); hide(songInfoWindow)
            openPanels.subtract([.player, .stations, .songInfo])
        } else if let panel = panelWindows.first(where: { $0.1 === sender })?.0 {
            openPanels.remove(panel)
        }
        hide(sender)
        save()
        return false
    }
    func minimize(_ panel: Panel) {
        if panel == .player { minimizePlayer() }
        else if panel == .stations { stationsWindow?.miniaturize(nil) }
        else { songInfoWindow?.miniaturize(nil) }
    }
    func minimizePlayer() {
        stationsHiddenForMinimize = stationsWindow?.isVisible == true
        if stationsHiddenForMinimize { hide(stationsWindow) }
        songInfoHiddenForMinimize = songInfoWindow?.isVisible == true
        if songInfoHiddenForMinimize { hide(songInfoWindow) }
        mainWindow?.miniaturize(nil)
    }
    func windowDidDeminiaturize(_ notification: Notification) {
        objectWillChange.send()
        if notification.object as? NSWindow === mainWindow, songInfoHiddenForMinimize {
            songInfoHiddenForMinimize = false
            if player.connected, let songInfoWindow { present(songInfoWindow) }
        }
        if notification.object as? NSWindow === mainWindow, stationsHiddenForMinimize {
            stationsHiddenForMinimize = false
            if player.connected, let stationsWindow { present(stationsWindow) }
        }
    }
    func close(_ panel: Panel) {
        let window = panel == .player ? mainWindow : (panel == .stations ? stationsWindow : songInfoWindow)
        if let window { _ = windowShouldClose(window) }
    }
    func toggleCompact(_ panel: Panel) {
        let pairs = panelWindows
        guard let index = pairs.firstIndex(where: { $0.0 == panel }) else { return }
        let windows = pairs.map(\.1)
        let old = windows.map(\.frame)
        let window = windows[index]
        var sizes = old.map(\.size)
        if compact.contains(panel) {
            compact.remove(panel)
            // Compact/expand changes height only. A resizable companion keeps
            // its current width, including changes made while it was compact.
            sizes[index] = CGSize(width: old[index].width,
                                  height: expandedSizes[panel]?.height ?? (panel == .songInfo ? Self.defaultSongInfoSize.height : Self.defaultPlayerSize.height))
            window.minSize = CGSize(width: panel == .songInfo ? 560 : (panel == .player ? 300 : 280), height: panel == .songInfo ? 400 : 380)
        } else {
            expandedSizes[panel] = window.frame.size
            compact.insert(panel)
            sizes[index].height = 36
            window.minSize = CGSize(width: panel == .songInfo ? 560 : (panel == .player ? 300 : 280), height: 36)
        }
        let frames = DockingGeometry.resizedGroup(frames: old, sizes: sizes, anchor: 0, screens: NSScreen.screens.map(\.visibleFrame))
        for (i, frame) in frames.enumerated() { windows[i].setFrame(frame, display: presentsWindows, animate: false) }
        save()
    }
    func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
        if sender === songInfoWindow {
            return compact.contains(.songInfo) ? CGSize(width: frameSize.width, height: 36) : frameSize
        }
        guard sender === stationsWindow else { return sender.frame.size }
        // Stations can resize horizontally in compact mode, but remains a 36-point bar.
        return compact.contains(.stations) ? CGSize(width: frameSize.width, height: 36) : frameSize
    }
    func windowDidMove(_ notification: Notification) {
        if drag == nil { save() }
    }
    func windowDidEndLiveResize(_ notification: Notification) { save() }
    func windowDidMiniaturize(_ notification: Notification) {
        objectWillChange.send()
        save()
    }
}

struct PanelDragHandle: View {
    let panels: PandoraPanels
    let panel: PandoraPanels.Panel
    let caption: String
    var showsCaption = true
    var body: some View {
        ZStack(alignment: .leading) {
            PanelHeaderHitArea(panels: panels, panel: panel, caption: caption)
            if showsCaption {
                Text(caption).font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.primary).lineLimit(1)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
private struct PanelHeaderHitArea: NSViewRepresentable {
    let panels: PandoraPanels
    let panel: PandoraPanels.Panel
    let caption: String
    func makeNSView(context: Context) -> HeaderHitView {
        let view = HeaderHitView(); view.panels = panels; view.panel = panel
        view.setAccessibilityElement(true); view.setAccessibilityRole(.button)
        view.setAccessibilityLabel(caption)
        view.setAccessibilityHelp("Drag to move. Double-click to compact or expand. Option-drag moves independently.")
        return view
    }
    func updateNSView(_ view: HeaderHitView, context: Context) { view.setAccessibilityLabel(caption) }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HeaderHitView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 120, height: proposal.height ?? 24)
    }
}
final class HeaderHitView: NSView {
    weak var panels: PandoraPanels?
    var panel = PandoraPanels.Panel.player
    private var compactOnRelease = false
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func accessibilityPerformPress() -> Bool { panels?.toggleCompact(panel); return true }
    override func mouseDown(with event: NSEvent) {
        // Keep this view and its window geometry intact through the full click.
        // Compacting on mouse-down removes this hit target before mouse-up.
        compactOnRelease = event.clickCount == 2
        window?.makeKeyAndOrderFront(nil)
        if compactOnRelease { return }
        panels?.beginDrag(panel, point: NSEvent.mouseLocation, independent: event.modifierFlags.contains(.option))
    }
    override func mouseDragged(with event: NSEvent) {
        guard !compactOnRelease else { return }
        panels?.updateDrag(point: NSEvent.mouseLocation, snapping: !event.modifierFlags.contains(.option))
    }
    override func mouseUp(with event: NSEvent) {
        if compactOnRelease {
            compactOnRelease = false
            panels?.endDrag()
            panels?.toggleCompact(panel)
            return
        }
        panels?.updateDrag(point: NSEvent.mouseLocation, snapping: !event.modifierFlags.contains(.option))
        panels?.endDrag()
    }
}
