import AppKit
import SwiftUI

@MainActor private final class SilentStartupAudio: AudioPlayback {
    var volume = 0.5
    var canResume = false
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    func start(_ url: URL, at position: Double) { start(url) }
    func start(_ url: URL) {}
    func play() {}
    func pause() {}
    func clear() {}
}

/// Hidden windows and simulated connection state only. Never signs in, accesses
/// Keychain, or sends a Pandora request.
@main
struct StartupFlowChecks {
    @MainActor static func main() async throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        var count = 0
        func check(_ condition: Bool, _ label: String) throws {
            guard condition else { throw NSError(domain: "StartupFlow", code: 1, userInfo: [NSLocalizedDescriptionKey: label]) }
            count += 1
        }
        func flush() async {
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        func trafficLightInsets(_ window: NSWindow) async throws -> CGPoint {
            await flush()
            guard let root = window.contentView else { throw NSError(domain: "HeaderLayout", code: 1) }
            root.layoutSubtreeIfNeeded()
            func findLights(_ view: NSView) -> PanelTrafficLightsView? {
                if let lights = view as? PanelTrafficLightsView { return lights }
                return view.subviews.lazy.compactMap { findLights($0) }.first
            }
            guard let lights = findLights(root) else { throw NSError(domain: "HeaderLayout", code: 2) }
            let frame = lights.convert(lights.bounds, to: root)
            return CGPoint(x: frame.minX, y: root.bounds.maxY - frame.maxY)
        }
        let suite = "Mercury.StartupChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var appliedModes: [AppPresence.Mode] = []
        let presence = AppPresence(defaults: defaults) { appliedModes.append($0) }
        try check(presence.mode == .dock && presence.mode.showsDock && !presence.mode.showsMenuBar,
                  "New installs retain the Dock-only presentation")
        presence.start()
        presence.mode = .menuBar
        try check(appliedModes == [.dock, .menuBar] && !presence.mode.showsDock && presence.menuBarInserted.wrappedValue,
                  "Menu-bar-only mode removes the Dock entry while retaining the menu extra")
        try check(AppPresence(defaults: defaults, applyMode: { _ in }).mode == .menuBar,
                  "App presentation restores from saved settings")
        presence.mode = .both
        try check(presence.mode.showsDock && presence.mode.showsMenuBar && appliedModes.last == .both,
                  "Both mode immediately enables Dock and menu bar")
        presence.menuBarInserted.wrappedValue = false
        try check(presence.mode == .dock && appliedModes.last == .dock,
                  "Removing the menu extra restores a reachable Dock entry")
        defaults.set("unknown", forKey: AppPresence.settingsKey)
        try check(AppPresence(defaults: defaults, applyMode: { _ in }).mode == .dock,
                  "Invalid presentation settings fall back to Dock")
        let scrollFixture = NSScrollView(frame: NSRect(x: 0, y: 0, width: 120, height: 100))
        scrollFixture.documentView = NSView(frame: NSRect(x: 0, y: 0, width: 120, height: 900))
        scrollFixture.hasVerticalScroller = true
        scrollFixture.hasHorizontalScroller = true
        scrollFixture.autohidesScrollers = true
        scrollFixture.scrollerStyle = .legacy
        scrollFixture.contentView.scroll(to: NSPoint(x: 0, y: 200))
        scrollFixture.reflectScrolledClipView(scrollFixture.contentView)
        let nativeVertical = scrollFixture.verticalScroller!
        let nativeHorizontal = scrollFixture.horizontalScroller
        let nativeTarget = nativeVertical.target
        let nativeAction = nativeVertical.action
        let nativeValue = nativeVertical.doubleValue
        let nativeProportion = nativeVertical.knobProportion
        MercuryScrollbarStyling.install(in: scrollFixture)
        let mercuryVertical = scrollFixture.verticalScroller!
        try check(mercuryVertical is MercuryVerticalScroller && scrollFixture.horizontalScroller === nativeHorizontal,
                  "Only the vertical scrollbar receives mercury artwork")
        try check(mercuryVertical.target === nativeTarget && mercuryVertical.action == nativeAction,
                  "Mercury scrollbar retains native target/action routing")
        try check(mercuryVertical.doubleValue == nativeValue && mercuryVertical.knobProportion == nativeProportion
                  && scrollFixture.contentView.bounds.minY == 200,
                  "Styling preserves scroll position and native thumb proportions")
        MercuryScrollbarStyling.install(in: scrollFixture)
        try check(scrollFixture.verticalScroller === mercuryVertical,
                  "Repeated window updates do not recreate mercury scrollbars")
        scrollFixture.scrollerStyle = .overlay
        try check(scrollFixture.scrollerStyle == .overlay && mercuryVertical.scrollerStyle == .overlay
                  && scrollFixture.autohidesScrollers && MercuryVerticalScroller.isCompatibleWithOverlayScrollers,
                  "Native overlay style and scrollbar auto-hide policy remain supported")
        let hiddenScrollerFixture = NSScrollView(frame: NSRect(x: 0, y: 0, width: 100, height: 100))
        hiddenScrollerFixture.hasVerticalScroller = false
        let hiddenVertical = hiddenScrollerFixture.verticalScroller
        MercuryScrollbarStyling.install(in: hiddenScrollerFixture)
        try check(!hiddenScrollerFixture.hasVerticalScroller && hiddenScrollerFixture.verticalScroller === hiddenVertical,
                  "Styling does not enable scrollbars a view has explicitly hidden")
        let panels = PandoraPanels(defaults: defaults, presentsWindows: false)
        panels.loginDraftLoaded = true
        let screen = NSScreen.main?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        defaults.set(NSStringFromRect(CGRect(x: screen.minX + 40, y: screen.minY + 40, width: 640, height: 800)), forKey: "pandoraPlayerFrame")
        panels.launch()
        try check(panels.mainWindow?.frame.size == CGSize(width: 320, height: 420), "An old enlarged frame restores at the fixed player size")
        try check(panels.mainWindow != nil, "Main window created at launch")
        try check(!panels.alwaysOnTop && panels.mainWindow?.level == .normal, "Always on Top defaults to off")
        panels.alwaysOnTop = true
        try check(panels.mainWindow?.level == .floating && defaults.bool(forKey: "alwaysOnTop"), "Always on Top immediately updates the player and saves the preference")
        try check(panels.stationsWindow == nil, "Stations is not created before login")
        panels.showStations()
        try check(panels.stationsWindow == nil, "Show Stations cannot reveal it while signed out")
        try check(!panels.player.connected, "Fixture has no authenticated account")
        panels.player.connected = true
        await flush()
        guard let main = panels.mainWindow, let stations = panels.stationsWindow else { throw NSError(domain: "StartupFlow", code: 2) }
        try check(stations.level == .floating, "Stations created after enabling Always on Top inherits the floating level")
        panels.alwaysOnTop = false
        try check(main.level == .normal && stations.level == .normal && !defaults.bool(forKey: "alwaysOnTop"), "Turning Always on Top off restores both windows to normal")
        panels.alwaysOnTop = true
        try check(stations.frame.size == CGSize(width: 300, height: 420), "Stations opens at its fixed size")
        try check(panels.windowWillResize(main, to: CGSize(width: 640, height: 800)) == main.frame.size, "Manual resize cannot enlarge the player")
        let requestedStationsSize = CGSize(width: 400, height: 600)
        try check(stations.styleMask.contains(.resizable) && !main.styleMask.contains(.resizable), "Only Stations exposes manual resizing")
        try check(panels.windowWillResize(stations, to: requestedStationsSize) == requestedStationsSize, "Expanded Stations accepts width and height changes")
        try check(stations.frame.minX == main.frame.maxX, "Successful connection opens Stations on the right")
        try check(stations.frame.minY == main.frame.minY && stations.frame.height == main.frame.height, "Newly opened pair is exactly flush")
        try check(DockingGeometry.touches(main.frame, stations.frame), "New pair is already a connected drag group")
        try check(!main.isVisible && !stations.isVisible, "Regression windows remain hidden")
        try check((main.contentView as? PanelGlassSurface)?.glass.style == .regular
            && (stations.contentView as? PanelGlassSurface)?.glass.style == .regular,
            "Player and Stations always use Regular glass")
        defaults.set("clear", forKey: "panelGlassStyle")
        let restoredPanels = PandoraPanels(defaults: defaults, presentsWindows: false)
        restoredPanels.loginDraftLoaded = true
        restoredPanels.launch()
        try check(restoredPanels.alwaysOnTop && restoredPanels.mainWindow?.level == .floating, "Always on Top is restored on the next launch")
        try check((restoredPanels.mainWindow?.contentView as? PanelGlassSurface)?.glass.style == .regular,
            "An old saved Clear preference cannot override Regular glass")
        restoredPanels.player.connected = true
        await flush()
        try check(restoredPanels.stationsWindow?.level == .floating, "Restored preference also applies to Stations when it opens")
        try check((restoredPanels.stationsWindow?.contentView as? PanelGlassSurface)?.glass.style == .regular,
            "Stations created later also ignores the old Clear preference")
        stations.setFrame(stations.frame.offsetBy(dx: 75, dy: 20), display: false)
        try check(!DockingGeometry.touches(main.frame, stations.frame), "Fixture can separate the panels")
        let detachedStationsFrame = stations.frame
        panels.save()
        panels.loginDraftLoaded = true
        panels.player.connected = false
        await flush()
        try check(!stations.isVisible, "Disconnect keeps Stations hidden")
        panels.player.connected = true
        await flush()
        try check(panels.stationsWindow === stations, "Reconnection reuses the Stations window")
        try check(stations.frame == detachedStationsFrame, "Reconnection preserves the detached Stations position")
        panels.resetWindowLayout()
        let expanded = main.frame
        panels.toggleCompact(.player)
        try check(main.frame.height == 36 && panels.compact.contains(.player), "Player collapses into a 36-point control bar")
        try check(main.frame.maxY == expanded.maxY && stations.frame.maxY == main.frame.maxY, "Compacting player keeps the group's top edge aligned")
        panels.toggleCompact(.stations)
        try check(panels.windowWillResize(stations, to: requestedStationsSize) == CGSize(width: 400, height: 36), "Compact Stations permits width changes but retains its bar height")
        try check(stations.frame.height == 36 && DockingGeometry.touches(main.frame, stations.frame), "Both compact bars remain snapped")
        await flush()
        guard let compactRoot = stations.contentView else { throw NSError(domain: "TickerHitTesting", code: 1) }
        compactRoot.layoutSubtreeIfNeeded()
        func findHeader(_ view: NSView) -> HeaderHitView? {
            if let header = view as? HeaderHitView { return header }
            return view.subviews.lazy.compactMap { findHeader($0) }.first
        }
        guard let tickerHeader = findHeader(compactRoot) else { throw NSError(domain: "TickerHitTesting", code: 2) }
        for x in [tickerHeader.bounds.minX + 1, tickerHeader.bounds.midX, tickerHeader.bounds.maxX - 1] {
            let point = tickerHeader.convert(CGPoint(x: x, y: tickerHeader.bounds.midY), to: compactRoot.superview)
            try check(compactRoot.hitTest(point) === tickerHeader,
                "The compact station drag area retains native expand and drag hit testing")
        }
        panels.toggleCompact(.player)
        panels.toggleCompact(.stations)
        try check(main.frame == expanded && stations.frame.minX == main.frame.maxX, "Expanding restores the original dimensions and docking")
        panels.toggleCompact(.player)
        panels.save()
        let savedExpanded = NSRectFromString(defaults.string(forKey: "pandoraPlayerFrame")!)
        try check(savedExpanded.height == expanded.height, "Quit while compact saves the full login/player size")
        panels.toggleCompact(.player)
        for (panel, window) in [(PandoraPanels.Panel.player, main), (.stations, stations)] {
            let expandedInsets = try await trafficLightInsets(window)
            let lights = PanelTrafficLightsView(panels: panels, panel: panel)
            let buttons = lights.subviews.compactMap { $0 as? NSButton }
            try check(buttons.count == 3, "Both panels provide three real AppKit window buttons")
            try check(buttons[2] is PanelCompactButton && buttons[2].cell != nil,
                      "Green compact control uses native cell drawing without the system zoom widget")
            try check(buttons[2].frame.size == NSWindow.standardWindowButton(.zoomButton, for: .titled)!.frame.size,
                      "Green compact button retains the native traffic-light size")
            let fullFrame = window.frame
            buttons[2].performClick(nil)
            try check(panels.compact.contains(panel) && window.frame.height == 36, "Green traffic light compacts its own panel")
            let compactInsets = try await trafficLightInsets(window)
            try check(abs(expandedInsets.x - compactInsets.x) < 0.5 && abs(expandedInsets.y - compactInsets.y) < 0.5,
                "Traffic lights stay in the same position relative to the top-left corner when compacted")
            buttons[2].performClick(nil)
            try check(!panels.compact.contains(panel) && window.frame.height == fullFrame.height, "Green traffic light restores its own panel")
        }
        for (panel, window) in [(PandoraPanels.Panel.player, main), (.stations, stations)] {
            let header = HeaderHitView(frame: CGRect(x: 0, y: 0, width: 120, height: 28))
            header.panels = panels; header.panel = panel
            func mouse(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: CGPoint(x: 100, y: window.frame.height - 18),
                    modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, eventNumber: 1,
                    clickCount: 2, pressure: type == .leftMouseDown ? 1 : 0)!
            }
            let expandedFrame = window.frame
            header.mouseDown(with: mouse(.leftMouseDown))
            try check(!panels.compact.contains(panel) && window.frame == expandedFrame,
                "Double-click mouse-down keeps the original header and window in place until release")
            header.mouseUp(with: mouse(.leftMouseUp))
            try check(panels.compact.contains(panel) && window.frame.height == 36,
                "Double-click compacts only after the complete click has been consumed")
            header.mouseUp(with: mouse(.leftMouseUp))
            try check(panels.compact.contains(panel), "A repeated mouse-up cannot toggle the window again")
            panels.toggleCompact(panel)
        }
        panels.showSongInfo()
        guard let songInfo = panels.songInfoWindow else { throw NSError(domain: "SongInfoWindow", code: 1) }
        try check(songInfo.frame.size == CGSize(width: 320 + 300, height: 420), "Song Info defaults to the combined Player and Stations width and their common height")
        try check(songInfo.frame.minX == stations.frame.maxX && songInfo.frame.maxY == stations.frame.maxY,
            "Song Info first opens attached to the right of Stations, with aligned top edges")
        try check(songInfo.minSize == CGSize(width: 560, height: 400) && songInfo.styleMask.contains(.resizable), "Song Info has a practical minimum and allows manual resizing")
        try check(panels.windowWillResize(songInfo, to: CGSize(width: 760, height: 650)) == CGSize(width: 760, height: 650), "Song Info accepts expanded resize requests")
        try check(songInfo.level == .floating && (songInfo.contentView as? PanelGlassSurface)?.glass.style == .regular, "Song Info inherits Always on Top and Regular glass")
        panels.alwaysOnTop = false
        try check(songInfo.level == .normal, "Always on Top updates Song Info immediately")
        // Keep this lifecycle fixture away from screen edges; screen-anchored
        // expansion is tested separately by the docking geometry checks.
        let safeTop = min(screen.maxY, screen.minY + 600)
        let safeOffset = max(0, safeTop - main.frame.maxY)
        main.setFrame(main.frame.offsetBy(dx: 0, dy: safeOffset), display: false)
        stations.setFrame(stations.frame.offsetBy(dx: 0, dy: safeOffset), display: false)
        let pairBeforeInfo = [main.frame, stations.frame]
        panels.close(.songInfo)
        panels.showSongInfo()
        try check(panels.songInfoWindow === songInfo && [main.frame, stations.frame] == pairBeforeInfo, "Reopening Song Info reuses its window without changing the player or Stations")
        songInfo.setFrame(CGRect(x: stations.frame.maxX, y: stations.frame.maxY - 520, width: 600, height: 520), display: false)
        let groupFrames = [main.frame, stations.frame, songInfo.frame]
        try check(DockingGeometry.connected(to: 0, frames: groupFrames) == Set([0, 1, 2]), "Song Info joins the connected docking group")
        var groupDrag = DockingDragSession(anchor: 0, frames: groupFrames, pointer: .zero, moveConnectedGroup: true)
        let groupMoved = groupDrag.update(pointer: CGPoint(x: 40, y: 30), screens: [], snapping: false)
        try check(groupMoved.count == 3 && groupMoved[2] == groupFrames[2].offsetBy(dx: 40, dy: 30), "Dragging the player carries attached Song Info")
        let fullSongInfoFrame = songInfo.frame
        panels.toggleCompact(.songInfo)
        try check(songInfo.frame.height == 36 && panels.compact.contains(.songInfo), "Song Info compacts to a 36-point ticker bar")
        await flush()
        guard let compactInfoRoot = songInfo.contentView, let infoTickerHeader = findHeader(compactInfoRoot) else { throw NSError(domain: "SongInfoTicker", code: 1) }
        compactInfoRoot.layoutSubtreeIfNeeded()
        for x in [infoTickerHeader.bounds.minX + 1, infoTickerHeader.bounds.midX, infoTickerHeader.bounds.maxX - 1] {
            let point = infoTickerHeader.convert(CGPoint(x: x, y: infoTickerHeader.bounds.midY), to: compactInfoRoot.superview)
            try check(compactInfoRoot.hitTest(point) === infoTickerHeader, "The compact Song Info thumbnail and ticker allow header dragging and double-click expansion")
        }
        try check(DockingGeometry.touches(stations.frame, songInfo.frame), "Compacting Song Info retains its snapped edge")
        try check(panels.windowWillResize(songInfo, to: CGSize(width: 700, height: 600)) == CGSize(width: 700, height: 36), "Compact Song Info keeps its bar height when resized")
        panels.toggleCompact(.player)
        try check(DockingGeometry.touches(main.frame, stations.frame) && DockingGeometry.touches(stations.frame, songInfo.frame), "Compacting the player preserves a three-window docking group")
        panels.toggleCompact(.player)
        panels.toggleCompact(.songInfo)
        try check(songInfo.frame.size == fullSongInfoFrame.size, "Song Info restores its expanded size")
        panels.beginDrag(.songInfo, point: .zero, independent: true)
        panels.updateDrag(point: CGPoint(x: 100, y: -90), snapping: false)
        panels.endDrag()
        try check(songInfo.frame.origin == CGPoint(x: fullSongInfoFrame.minX + 100, y: fullSongInfoFrame.minY - 90), "Song Info can detach and move independently")
        try check([main.frame, stations.frame] == pairBeforeInfo, "Detaching Song Info leaves the existing pair in place")
        panels.close(.songInfo)
        try check(!songInfo.isVisible && panels.songInfoWindow === songInfo, "Closing Song Info retains a reusable hidden window")
        // Queue an expired/successful session transition back to signed out.
        // The stale connection callback must not show Stations afterwards.
        panels.loginDraftLoaded = true
        panels.player.connected = false
        panels.player.connected = true
        panels.player.connected = false
        panels.loginDraftLoaded = true
        await flush()
        try check(!panels.player.connected && !stations.isVisible && !songInfo.isVisible, "Stale connection callback cannot reopen companion windows")
        let previousSongInfoFrame = CGRect(x: screen.minX + 20, y: screen.minY + 20, width: 640, height: 540)
        defaults.set(NSStringFromRect(previousSongInfoFrame), forKey: "songInfoFrame")
        defaults.removeObject(forKey: "mercuryWindowLayoutV1")
        let newSession = PandoraPanels(defaults: defaults, presentsWindows: false)
        newSession.loginDraftLoaded = true
        newSession.launch()
        newSession.player.connected = true
        await flush()
        guard let newMain = newSession.mainWindow, let newStations = newSession.stationsWindow else {
            throw NSError(domain: "SongInfoNewSession", code: 1)
        }
        for window in [newMain, newStations] {
            window.setFrame(window.frame.offsetBy(dx: 40, dy: 30), display: false)
        }
        newSession.showSongInfo()
        guard let newInfo = newSession.songInfoWindow else { throw NSError(domain: "SongInfoNewSession", code: 2) }
        try check(newInfo.frame.size == previousSongInfoFrame.size, "A new session restores Song Info's expanded size")
        try check(newInfo.frame.origin != previousSongInfoFrame.origin
            && newInfo.frame.minX == newStations.frame.maxX && newInfo.frame.maxY == newStations.frame.maxY,
            "A new session ignores the saved position and docks Song Info beside the relocated Stations window")
        try check(DockingGeometry.connected(to: 0, frames: [newMain.frame, newStations.frame, newInfo.frame]) == Set([0, 1, 2]),
            "Opening Song Info keeps the player and Stations attached as one group")
        let detachedFrame = newInfo.frame.offsetBy(dx: -80, dy: -40)
        newInfo.setFrame(detachedFrame, display: false)
        newSession.close(.songInfo)
        newSession.showSongInfo()
        try check(newInfo.frame == detachedFrame, "Within the same session, hiding and showing Song Info preserves its detached position")
        let resizedInfoSize = CGSize(width: 800, height: 600)
        newInfo.setFrame(CGRect(origin: newInfo.frame.origin, size: resizedInfoSize), display: false)
        newSession.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification, object: newInfo))
        await flush()
        try check(newInfo.frame.size == resizedInfoSize, "Song Info accepts a larger user-selected size")
        newSession.toggleCompact(.songInfo)
        await flush()
        try check(newInfo.frame.width == resizedInfoSize.width && newInfo.frame.height == 36,
            "Compacting a resized Song Info preserves its width")
        newSession.toggleCompact(.songInfo)
        await flush()
        try check(newInfo.frame.size == resizedInfoSize, "Expanding Song Info preserves its resized width and height")
        newSession.toggleCompact(.songInfo)
        newInfo.setFrame(CGRect(origin: newInfo.frame.origin, size: CGSize(width: 900, height: 36)), display: false)
        newSession.windowDidEndLiveResize(Notification(name: NSWindow.didEndLiveResizeNotification, object: newInfo))
        try check(NSRectFromString(defaults.string(forKey: "songInfoFrame")!).size == CGSize(width: 900, height: 600),
            "Saving a wider compact Song Info remembers its width and expanded height")
        newSession.toggleCompact(.songInfo)
        await flush()
        try check(newInfo.frame.size == CGSize(width: 900, height: 600),
            "Expanding after resizing the compact bar keeps the new width")
        newSession.toggleCompact(.songInfo)
        newSession.toggleCompact(.songInfo)
        await flush()
        try check(newInfo.frame.size == CGSize(width: 900, height: 600), "Repeated compact/expand cycles retain the resized width")
        // Use a separate preferences domain to verify a real new owner/session.
        let layoutSuite = "Mercury.LayoutChecks.\(UUID().uuidString)"
        let layoutDefaults = UserDefaults(suiteName: layoutSuite)!
        defer { layoutDefaults.removePersistentDomain(forName: layoutSuite) }
        let layoutPanels = PandoraPanels(defaults: layoutDefaults, presentsWindows: false)
        layoutPanels.loginDraftLoaded = true
        layoutPanels.launch()
        layoutPanels.player.connected = true
        await flush()
        layoutPanels.showSongInfo()
        guard let layoutMain = layoutPanels.mainWindow, let layoutStations = layoutPanels.stationsWindow,
              let layoutInfo = layoutPanels.songInfoWindow else { throw NSError(domain: "LayoutChecks", code: 1) }
        layoutMain.setFrameOrigin(CGPoint(x: screen.minX + 30, y: screen.minY + 30))
        layoutStations.setFrame(CGRect(x: screen.minX + 50, y: screen.minY + 70, width: 350, height: 440), display: false)
        layoutInfo.setFrame(CGRect(x: screen.minX + 120, y: screen.minY + 90, width: 650, height: 550), display: false)
        layoutPanels.toggleCompact(.songInfo)
        layoutPanels.close(.stations)
        layoutPanels.save()
        let storedFrames = [layoutMain.frame, layoutStations.frame, layoutInfo.frame]
        let nextLayout = PandoraPanels(defaults: layoutDefaults, presentsWindows: false)
        nextLayout.loginDraftLoaded = true
        nextLayout.launch()
        try check(nextLayout.songInfoWindow == nil, "Saved companion windows wait for authentication")
        nextLayout.player.connected = true
        await flush()
        try check(nextLayout.openPanels == [.player, .songInfo], "A new session restores open Song Info and closed Stations")
        try check([nextLayout.mainWindow!.frame, nextLayout.stationsWindow!.frame, nextLayout.songInfoWindow!.frame] == storedFrames,
                  "All three windows retain their detached positions, sizes, and compact geometry; saved: \(storedFrames), restored: \([nextLayout.mainWindow!.frame, nextLayout.stationsWindow!.frame, nextLayout.songInfoWindow!.frame]), screen: \(screen)")
        try check(nextLayout.compact == [.songInfo], "A new session restores compact state")
        let layoutBeforeSignOut = layoutDefaults.data(forKey: "mercuryWindowLayoutV1")
        nextLayout.loginDraftLoaded = true
        nextLayout.player.connected = false
        await flush()
        nextLayout.save()
        try check(layoutDefaults.data(forKey: "mercuryWindowLayoutV1") == layoutBeforeSignOut,
                  "Sign-out and quitting at login do not overwrite the saved listening layout")
        nextLayout.player.connected = true
        await flush()
        try check(nextLayout.openPanels == [.player, .songInfo] && nextLayout.compact == [.songInfo],
                  "Reauthentication restores the same compact and closed windows")
        nextLayout.toggleCompact(.songInfo)
        try check(nextLayout.songInfoWindow!.frame.size == CGSize(width: 650, height: 550), "Restored compact Song Info retains its expanded size")
        nextLayout.showStations()
        try check(nextLayout.stationsWindow!.frame == storedFrames[1], "Reopening a saved closed window retains its frame")
        nextLayout.close(.player)
        nextLayout.save()
        let allClosed = PandoraPanels(defaults: layoutDefaults, presentsWindows: false)
        allClosed.loginDraftLoaded = true
        allClosed.launch()
        allClosed.player.connected = true
        await flush()
        try check(allClosed.openPanels.isEmpty, "Closing the player restores all windows closed after login")
        layoutDefaults.set(true, forKey: "showSongInfoOnFirstStation")
        allClosed.resetWindowLayout()
        try check(abs(allClosed.mainWindow!.frame.midX - screen.midX) <= 0.5
                  && abs(allClosed.mainWindow!.frame.midY - screen.midY) <= 0.5
                  && allClosed.mainWindow!.frame.size == CGSize(width: 320, height: 420),
                  "Reset centers the expanded player within half a point without changing its fixed size")
        try check(allClosed.openPanels == [.player, .stations] && allClosed.compact.isEmpty,
                  "Reset opens Player and Stations, closes Song Info, and expands every window")
        try check(allClosed.stationsWindow!.frame.minX == allClosed.mainWindow!.frame.maxX
                  && allClosed.stationsWindow!.frame.size == CGSize(width: 300, height: 420), "Reset restores default attached Stations geometry")
        try check(allClosed.songInfoWindow!.frame.size == CGSize(width: 620, height: 420),
                  "Reset restores the matching Song Info default dimensions")
        try check(layoutDefaults.bool(forKey: "showSongInfoOnFirstStation"), "Reset preserves unrelated preferences")
        let afterReset = PandoraPanels(defaults: layoutDefaults, presentsWindows: false)
        afterReset.loginDraftLoaded = true
        afterReset.launch()
        afterReset.player.connected = true
        await flush()
        try check(afterReset.openPanels == [.player, .stations] && afterReset.mainWindow!.frame == allClosed.mainWindow!.frame,
                  "Reset layout persists on the next launch")

        afterReset.showSongInfo()
        afterReset.songInfoWindow!.setFrameOrigin(CGPoint(x: screen.maxX + 10_000, y: screen.maxY + 10_000))
        afterReset.save()
        let missingMonitor = PandoraPanels(defaults: layoutDefaults, presentsWindows: false)
        missingMonitor.loginDraftLoaded = true
        missingMonitor.launch()
        missingMonitor.player.connected = true
        await flush()
        try check(NSScreen.screens.contains { $0.visibleFrame.contains(missingMonitor.songInfoWindow!.frame) },
                  "A window saved on a disconnected monitor returns fully onto an available screen")

        defaults.removeObject(forKey: "mercuryWindowLayoutV1")
        let api = RadioTestAPI()
        api.trackArtworkURL = nil
        let session = RadioSession(pandora: api)
        let model = PlayerModel(session: session, audio: SilentStartupAudio(), defaults: defaults)
        let automaticPanels = PandoraPanels(player: model, defaults: defaults, presentsWindows: false)
        automaticPanels.loginDraftLoaded = true
        automaticPanels.launch()
        let assertions = RadioAssertions()
        session.signIn(email: "fixture", password: "fixture")
        try await assertions.wait("auto-open login", until: { model.connected })
        session.selectStation(token: "one")
        try await assertions.wait("first station", until: { model.currentTrack != nil })
        await flush()
        let menuBar = MercuryMenuBarController(player: model, panels: automaticPanels, defaults: defaults)
        menuBar.rebuildMenu()
        guard let changeStation = menuBar.menu.items.first(where: { $0.title == "Change Station" }),
              let stationMenu = changeStation.submenu else {
            throw NSError(domain: "StationMenu", code: 1)
        }
        try check(changeStation.isEnabled && stationMenu.numberOfItems == model.stations.count,
                  "Change Station owns a real AppKit submenu containing every station")
        try check(stationMenu.items.allSatisfy { $0.target === menuBar && $0.action != nil && $0.isEnabled },
                  "Every station menu item has an enabled native target/action")
        try check(stationMenu.items.filter { $0.state == .on }.map { $0.representedObject as? String } == [model.stationToken],
                  "Only the current station has the native menu checkmark")
        let stationItems = stationMenu.items
        for tick in 1...100 { model.elapsed = Double(tick); model.duration = 240 }
        await flush()
        try check(changeStation.submenu === stationMenu && zip(stationItems, stationMenu.items).allSatisfy { $0 === $1 },
                  "Playback updates preserve the open submenu and its native item identities")
        model.elapsed = 0
        model.duration = 0
        menuBar.menuNeedsUpdate(stationMenu)
        try check(changeStation.submenu === stationMenu && menuBar.menu.items.contains(changeStation),
                  "Opening the station submenu cannot rebuild the parent menu")
        guard let secondStation = stationMenu.items.firstIndex(where: { $0.representedObject as? String == "two" }),
              let firstStation = stationMenu.items.firstIndex(where: { $0.representedObject as? String == "one" }) else {
            throw NSError(domain: "StationMenu", code: 2)
        }
        stationMenu.performActionForItem(at: secondStation)
        try await assertions.wait("native station menu selection", until: { model.stationToken == "two" && !model.isLoading })
        try check(model.stationToken == "two", "Native station submenu action switches the playing station")
        menuBar.menuNeedsUpdate(menuBar.menu)
        let refreshedStations = menuBar.menu.items.first(where: { $0.title == "Change Station" })!.submenu!
        try check(refreshedStations.items.filter { $0.state == .on }.map { $0.representedObject as? String } == ["two"],
                  "Reopening the root menu refreshes the current station checkmark")
        stationMenu.performActionForItem(at: firstStation)
        try await assertions.wait("native station menu restore", until: { model.stationToken == "one" && !model.isLoading })
        let optionsButton = NativeStationMenuButton(player: model, panels: automaticPanels, kind: .options, defaults: defaults)
        let expandedOptions = optionsButton.makeMenu()
        automaticPanels.toggleCompact(.stations)
        let compactOptions = optionsButton.makeMenu()
        automaticPanels.toggleCompact(.stations)
        try check(expandedOptions.items.map(\.title) == compactOptions.items.map(\.title),
                  "Expanded and compact Stations expose the same options menu")
        let stationSortMenu = compactOptions.items.first(where: { $0.title == "Sort stations" })!.submenu!
        try check(stationSortMenu.items.map(\.title) == StationOrder.allCases.map(\.title),
                  "Station options own a native submenu containing every sort choice")
        let sortButton = NativeStationMenuButton(player: model, panels: automaticPanels, kind: .sort, defaults: defaults)
        let directSortMenu = sortButton.makeMenu()
        try check(directSortMenu.items.map(\.title) == stationSortMenu.items.map(\.title) && directSortMenu.items.allSatisfy { $0.submenu == nil },
                  "Bottom sort button shows choices directly without an extra submenu")
        let oldOrder = defaults.string(forKey: "stationOrder")
        stationSortMenu.performActionForItem(at: 0)
        try check(defaults.string(forKey: "stationOrder") == StationOrder.allCases[0].rawValue,
                  "Native sort menu action saves the shared station order")
        try check(sortButton.makeMenu().items[0].state == .on,
                  "Reopening either sort control marks the saved choice")
        if let oldOrder { defaults.set(oldOrder, forKey: "stationOrder") }
        else { defaults.removeObject(forKey: "stationOrder") }
        // Replacing NSSliderCell must preserve its target/action connection to playback.
        func findVolumeSlider(_ view: NSView) -> NSSlider? {
            if let slider = view as? NSSlider { return slider }
            return view.subviews.lazy.compactMap { findVolumeSlider($0) }.first
        }
        automaticPanels.mainWindow?.contentView?.layoutSubtreeIfNeeded()
        guard let root = automaticPanels.mainWindow?.contentView,
              let volumeSlider = findVolumeSlider(root), let volumeAction = volumeSlider.action else {
            throw NSError(domain: "MercuryVolumeSlider", code: 1)
        }
        try check(volumeSlider.minValue == 0 && volumeSlider.maxValue == 1 && volumeSlider.isContinuous,
                  "Mercury volume slider retains native range and continuous tracking")
        volumeSlider.doubleValue = 0.27
        try check(volumeSlider.sendAction(volumeAction, to: volumeSlider.target),
                  "Mercury volume cell retains a connected native action")
        try check(abs(model.volume - 0.27) < 0.0001,
                  "Mercury volume knob action updates playback volume through its binding")
        try check(automaticPanels.songInfoWindow == nil, "Song Info does not open automatically by default")
        defaults.set(true, forKey: "showSongInfoOnFirstStation")
        session.selectStation(token: "two")
        try await assertions.wait("later station", until: { model.stationToken == "two" && !model.isLoading })
        await flush()
        try check(automaticPanels.songInfoWindow == nil, "Enabling the setting after the first station waits until the next listening session")
        session.signOut()
        automaticPanels.loginDraftLoaded = true
        session.signIn(email: "fixture", password: "fixture")
        try await assertions.wait("auto-open relogin", until: { model.connected })
        await flush()
        try check(automaticPanels.songInfoWindow == nil, "Enabling auto-open does not open Song Info just on login")
        session.selectStation(token: "one")
        try await assertions.wait("automatic Song Info", until: { automaticPanels.songInfoWindow != nil })
        guard let automaticInfo = automaticPanels.songInfoWindow, let automaticStations = automaticPanels.stationsWindow else {
            throw NSError(domain: "SongInfoAutoOpen", code: 1)
        }
        try check(automaticInfo.frame.minX == automaticStations.frame.maxX, "The saved setting opens Song Info attached to Stations on first selection")
        automaticPanels.close(.songInfo)
        var windowChanges = 0
        let visibilityObserver = automaticPanels.objectWillChange.sink { windowChanges += 1 }
        session.selectStation(token: "two")
        try await assertions.wait("no repeated auto-open", until: { model.stationToken == "two" && !model.isLoading })
        await flush()
        try check(windowChanges == 0, "Changing stations does not reopen Song Info after the user hides it")
        visibilityObserver.cancel()
        session.signOut()
        automaticPanels.loginDraftLoaded = true
        print("Passed \(count) hidden startup-flow checks (no account or network requests)")
    }
}
