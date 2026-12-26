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
        // New desktop layout migrates independently from the old docked panels.
        let fixtureAPI = RadioTestAPI()
        fixtureAPI.trackArtworkURL = nil
        let fixtureSession = RadioSession(pandora: fixtureAPI)
        let fixtureModel = PlayerModel(session: fixtureSession, audio: SilentStartupAudio(), defaults: defaults)
        let panels = PandoraPanels(player: fixtureModel, defaults: defaults, presentsWindows: false, usesSavedCredentials: false)
        panels.loginDraftLoaded = true
        panels.launch()
        guard let main = panels.mainWindow else { throw NSError(domain: "Desktop", code: 1) }
        try check(main.styleMask.contains(.titled) && !main.styleMask.contains(.resizable), "Main window has a native titlebar without user resizing")
        try check(main.standardWindowButton(.zoomButton)?.isEnabled == false && main.minSize == main.maxSize, "Zoom is disabled and native size limits match")
        try check(main.frame.size == PandoraPanels.defaultSize, "Old player geometry does not constrain the new desktop")
        try check(panels.sidebarVisible && panels.sidebarTab == .stations, "Stations sidebar is the default")
        panels.enterMiniPlayer()
        try check(panels.miniPlayerWindow == nil && panels.compact.isEmpty, "Signed-out app cannot enter mini-player")
        fixtureSession.signIn(email: "desktop-fixture", password: "offline")
        let desktopAssertions = RadioAssertions()
        try await desktopAssertions.wait("desktop fixture login", until: { fixtureModel.connected })
        await flush()
        panels.showSongInfo()
        try check(panels.sidebarTab == .history && panels.showsSongDetails, "History command opens inline song details: connected=\(fixtureModel.connected), tab=\(panels.sidebarTab), details=\(panels.showsSongDetails)")
        let browsingID = UUID()
        panels.selectHistory(browsingID)
        panels.sidebarVisible = false
        panels.enterMiniPlayer()
        let mini = panels.miniPlayerWindow
        try check(mini != nil && panels.compact == [.player], "Mini-player is a dedicated window")
        try check(panels.mainWindow === main && panels.selectedHistoryID == browsingID && !panels.sidebarVisible,
                  "Entering mini-player retains main window identity and browsing state")
        let resumedSession = RadioSession(pandora: RadioTestAPI())
        let resumedModel = PlayerModel(session: resumedSession, audio: SilentStartupAudio(), defaults: defaults)
        let resumedPanels = PandoraPanels(player: resumedModel, defaults: defaults, presentsWindows: false, usesSavedCredentials: false)
        resumedPanels.loginDraftLoaded = true
        resumedPanels.launch()
        try check(resumedPanels.compact.isEmpty, "Saved mini-player waits for authentication")
        resumedSession.signIn(email: "resumed-desktop-fixture", password: "offline")
        try await desktopAssertions.wait("restore mini-player after login", until: { resumedPanels.compact.contains(.player) })
        try check(resumedPanels.miniPlayerWindow != nil, "Mini-player preference restores after saved-login flow completes")
        panels.toggleCompact(.player)
        try check(panels.mainWindow === main && panels.compact.isEmpty && panels.selectedHistoryID == browsingID,
                  "Returning from mini-player preserves the selected historical song")
        panels.showStations()
        try check(panels.sidebarVisible && panels.sidebarTab == .stations && !panels.showsSongDetails,
                  "Stations command restores the browser and Now Playing")
        panels.alwaysOnTop = true
        try check(main.level == .floating && mini?.level == .floating, "Always on Top applies to both listening modes")
        panels.alwaysOnTop = false
        panels.sidebarVisible = false
        panels.sidebarTab = .history
        main.setFrame(CGRect(x: 80, y: 100, width: 800, height: 600), display: false)
        panels.save()
        let restored = PandoraPanels(player: fixtureModel, defaults: defaults, presentsWindows: false, usesSavedCredentials: false)
        restored.loginDraftLoaded = true
        restored.launch()
        try check(restored.mainWindow?.frame.size == PandoraPanels.defaultSize && !restored.sidebarVisible && restored.sidebarTab == .history,
                  "Old variable window dimensions migrate to the fixed size while sidebar choices restore")
        restored.mainWindow?.setFrameOrigin(CGPoint(x: 50000, y: 50000))
        restored.save()
        let recovered = PandoraPanels(player: fixtureModel, defaults: defaults, presentsWindows: false, usesSavedCredentials: false)
        recovered.loginDraftLoaded = true
        recovered.launch()
        // Headless runners have no NSScreen. Verify the app's documented
        // fallback desktop there, and actual visible frames on a Mac.
        let displays = NSScreen.screens.map(\.visibleFrame)
        let visibleFrames = displays.isEmpty ? [CGRect(x: 0, y: 0, width: 1440, height: 900)] : displays
        try check(visibleFrames.contains { $0.contains(recovered.mainWindow!.frame) },
                  "Window saved on a disconnected display returns on screen")
        recovered.resetWindowLayout()
        try check(recovered.sidebarVisible && recovered.sidebarTab == .stations && recovered.compact.isEmpty,
                  "Reset returns to the main window and Stations")
        try check(recovered.mainWindow?.frame.size == PandoraPanels.defaultSize, "Reset restores the fixed window dimensions")
        fixtureSession.signOut()
        await flush()
        await flush()
        try check(panels.selectedHistoryID == nil && !panels.showsSongDetails && panels.compact.isEmpty,
                  "Sign-out clears history navigation and returns from mini-player")

        let api = RadioTestAPI()
        api.trackArtworkURL = nil
        let session = RadioSession(pandora: api)
        let model = PlayerModel(session: session, audio: SilentStartupAudio(), defaults: defaults)
        let automaticPanels = PandoraPanels(player: model, defaults: defaults, presentsWindows: false, usesSavedCredentials: false)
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
        guard let root = automaticPanels.mainWindow?.contentView else {
            throw NSError(domain: "MercuryVolumeSlider", code: 1)
        }
        try check(findVolumeSlider(root) == nil, "The collapsed player toolbar hides its volume slider")
        let volumeWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 32),
                                    styleMask: [.borderless], backing: .buffered, defer: false)
        volumeWindow.isReleasedWhenClosed = false
        volumeWindow.contentViewController = NSHostingController(rootView:
            MacPlayerToolbar(showsVolume: .constant(true))
                .environmentObject(model).environmentObject(automaticPanels))
        await flush()
        volumeWindow.contentView?.layoutSubtreeIfNeeded()
        guard let volumeRoot = volumeWindow.contentView,
              let volumeSlider = findVolumeSlider(volumeRoot), let volumeAction = volumeSlider.action else {
            throw NSError(domain: "MercuryVolumeSlider", code: 1)
        }
        try check(volumeSlider.minValue == 0 && volumeSlider.maxValue == 1 && volumeSlider.isContinuous,
                  "Mercury volume slider retains native range and continuous tracking")
        volumeSlider.doubleValue = 0.27
        try check(volumeSlider.sendAction(volumeAction, to: volumeSlider.target),
                  "Mercury volume cell retains a connected native action")
        try check(abs(model.volume - 0.27) < 0.0001,
                  "Mercury volume knob action updates playback volume through its binding")
        try check(!automaticPanels.showsSongDetails, "Song details do not open automatically by default")
        let trackBeforeBrowsing = model.currentPlaybackID
        let stationBeforeBrowsing = model.stationToken
        automaticPanels.selectHistory(model.songInfoEntries.first?.id)
        try check(model.currentPlaybackID == trackBeforeBrowsing && model.stationToken == stationBeforeBrowsing,
                  "Selecting history never changes playback")
        automaticPanels.showNowPlaying()
        defaults.set(true, forKey: "showSongInfoOnFirstStation")
        session.selectStation(token: "two")
        try await assertions.wait("later station", until: { model.stationToken == "two" && !model.isLoading })
        await flush()
        try check(!automaticPanels.showsSongDetails, "The retired first-station preference does not open details when switching stations")
        session.signOut()
        await flush()
        automaticPanels.loginDraftLoaded = true
        session.signIn(email: "fixture", password: "fixture")
        try await assertions.wait("legacy-preference relogin", until: { model.connected })
        await flush()
        session.selectStation(token: "one")
        try await assertions.wait("first station with retired preference", until: { model.stationToken == "one" && !model.isLoading })
        await flush()
        try check(!automaticPanels.showsSongDetails && !automaticPanels.showsReadingView
                  && automaticPanels.sidebarTab == .stations && automaticPanels.mainWindow != nil,
                  "A saved first-station preference no longer replaces artwork after signing in")
        automaticPanels.showNowPlaying()
        session.selectStation(token: "two")
        try await assertions.wait("no repeated auto-open", until: { model.stationToken == "two" && !model.isLoading })
        await flush()
        try check(!automaticPanels.showsSongDetails, "Changing stations respects the user's return to Now Playing")
        session.signOut()
        automaticPanels.loginDraftLoaded = true
        print("Passed \(count) hidden startup-flow checks (no account or network requests)")
    }
}
