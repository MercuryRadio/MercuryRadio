import AppKit
import SwiftUI

/// Renders only hidden, in-memory fixture windows. No desktop automation,
/// credentials, device audio, or authenticated network requests.
@main struct DesktopLayoutChecks {
    @MainActor static func main() async throws {
        func trace(_ text: String) { FileHandle.standardError.write(Data((text + "\n").utf8)) }
        trace("Initializing offline layout fixture")
        NSApplication.shared.setActivationPolicy(.prohibited)
        let suite = "Mercury.DesktopLayout.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "autoplayLastStation")
        let api = RadioTestAPI()
        api.trackArtworkURL = nil
        api.trackTitle = "The Quiet Between"
        api.trackArtist = "Mercury Sessions"
        api.trackAlbum = "Small Hours"
        api.stationList = ["Ambient Focus", "Evening Acoustic", "Indie Discoveries", "Late Night Jazz", "Piano & Peace", "Sunday Morning", "Synthwave", "Warm Electronic"].enumerated().map {
            PandoraStation(stationToken: "fixture-\($0.offset)", stationName: $0.element)
        }
        api.songMetadata = PandoraSongInfo(lyrics: "The room is still, the morning slow\nA little light begins to show\nBetween the notes, a place to stay\nAnd let the quiet lead the way.", biography: "Mercury Sessions is a fictional studio collective created for this interface preview.")
        let fixtureLyrics = Array(repeating: api.songMetadata.lyrics ?? "", count: 5).joined(separator: "\n\n")
        api.songMetadata.lyrics = fixtureLyrics
        api.songMetadata.lyricsCredit = "Fictional lyrics for the offline interface preview."
        let session = RadioSession(pandora: api)
        let audio = LayoutSilentAudio()
        let player = PlayerModel(session: session, audio: audio, defaults: defaults)
        let panels = PandoraPanels(player: player, defaults: defaults, presentsWindows: false, usesSavedCredentials: false)
        panels.loginDraftLoaded = true
        trace("Creating hidden desktop window")
        panels.launch()
        trace("Signing into in-memory service")
        let checks = RadioAssertions()
        session.signIn(email: "layout-fixture", password: "offline")
        try await checks.wait("fixture login", until: { player.connected })
        trace("Selecting fixture station")
        session.selectStation(token: "fixture-3")
        try await checks.wait("fixture playback", until: { player.currentTrack != nil })
        player.elapsed = 78
        player.duration = 224
        trace("Creating render directory")
        let directory = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "/tmp/mercury-desktop-renders", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try await checkAmbientLight(checks, directory: directory)
        guard let window = panels.mainWindow else { throw CocoaError(.coderInvalidValue) }

        func settle() async throws {
            // Give SwiftUI lifecycle, native layout, and fixture metadata tasks
            // a turn; the test never waits for a remote service.
            for _ in 0..<8 { try await Task.sleep(for: .milliseconds(40)) }
            window.contentView?.layoutSubtreeIfNeeded()
        }
        func render(_ window: NSWindow, name: String) throws {
            trace("Rendering \(name)")
            guard let view = window.contentView?.superview ?? window.contentView else { throw CocoaError(.coderInvalidValue) }
            view.layoutSubtreeIfNeeded()
            guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { throw CocoaError(.coderInvalidValue) }
            if let appearance = window.appearance {
                appearance.performAsCurrentDrawingAppearance { view.cacheDisplay(in: view.bounds, to: bitmap) }
            } else { view.cacheDisplay(in: view.bounds, to: bitmap) }
            guard let data = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.coderInvalidValue) }
            try data.write(to: directory.appendingPathComponent(name + ".png"))
            try checks.check(bitmap.pixelsWide > 0 && bitmap.pixelsHigh > 0, "Rendered \(name)")
        }
        for (name, appearance) in [("desktop-dark", NSAppearance.Name.darkAqua), ("desktop-light", .aqua)] {
            NSApp.appearance = NSAppearance(named: appearance)
            window.appearance = NSAppearance(named: appearance)
            let host = NSHostingController(rootView: ContentView()
                .environmentObject(player).environmentObject(panels)
                .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light))
            host.sizingOptions = []
            window.contentViewController = host
            window.setFrame(CGRect(origin: CGPoint(x: 100, y: 100), size: PandoraPanels.defaultSize), display: false)
            panels.showStations()
            try await settle()
            try render(window, name: name)
        }
        panels.sidebarVisible = false
        try await settle()
        try render(window, name: "desktop-sidebar-hidden")
        panels.sidebarVisible = true
        let readerSidebarTab = panels.sidebarTab
        let readerPlaybackID = player.currentPlaybackID
        let readerAudioStarts = audio.starts
        panels.toggleReadingView()
        try await settle()
        try checks.check(panels.showsReadingView && !panels.showsSongDetails
                         && panels.sidebarVisible && panels.sidebarTab == readerSidebarTab,
                         "Info opens the reader without changing sidebar navigation")
        try checks.check(player.currentPlaybackID == readerPlaybackID && audio.starts == readerAudioStarts,
                         "Opening the reader never restarts playback")
        try render(window, name: "desktop-reading")
        for (name, appearance, scheme) in [
            ("desktop-reading-dark", NSAppearance.Name.darkAqua, ColorScheme.dark),
            ("desktop-reading", NSAppearance.Name.aqua, ColorScheme.light)
        ] {
            NSApp.appearance = NSAppearance(named: appearance)
            window.appearance = NSAppearance(named: appearance)
            let readingHost = NSHostingController(rootView: ContentView()
                .environmentObject(player).environmentObject(panels)
                .environment(\.colorScheme, scheme))
            readingHost.sizingOptions = []
            window.contentViewController = readingHost
            window.setFrame(CGRect(origin: CGPoint(x: 100, y: 100), size: PandoraPanels.defaultSize), display: false)
            try await settle()
            try render(window, name: name)
        }
        let readingRequests = api.songMetadataCalls.count
        player.toggle()
        try await settle()
        try checks.check(panels.showsReadingView && !player.isPlaying && api.songMetadataCalls.count == readingRequests,
                         "Pausing retains the reader and its loaded information")
        player.toggle()
        try await settle()
        try checks.check(panels.showsReadingView && player.isPlaying && api.songMetadataCalls.count == readingRequests,
                         "Resuming retains the reader without reloading its text")
        panels.enterMiniPlayer()
        panels.showPlayer()
        try await settle()
        try checks.check(panels.showsReadingView && panels.sidebarTab == readerSidebarTab,
                         "Reader survives a mini-player round trip")
        api.songMetadata.lyrics = nil
        api.songMetadata.biography = nil
        api.songMetadata.biographyCredit = nil
        api.songMetadata.lyricsCredit = nil
        player.next()
        try await checks.wait("reader follows next song", until: { player.currentPlaybackID != readerPlaybackID && !player.isLoading })
        try await settle()
        try checks.check(panels.showsReadingView && api.songMetadataCalls.last == player.currentTrack?.token,
                         "Reader stays open and requests information for the next song")
        try render(window, name: "desktop-reading-unavailable")
        let failedSongID = player.currentPlaybackID
        api.songMetadataFailure = PandoraError.transport
        player.next()
        try await checks.wait("reader error fixture", until: { player.currentPlaybackID != failedSongID && !player.isLoading })
        try await settle()
        try render(window, name: "desktop-reading-error")
        panels.toggleReadingView()
        try await settle()
        try checks.check(!panels.showsReadingView && panels.sidebarVisible && panels.sidebarTab == readerSidebarTab,
                         "Closing the reader restores artwork without changing the sidebar")
        api.songMetadataFailure = nil
        api.songMetadata.lyrics = fixtureLyrics
        panels.showSongInfo()
        try await settle()
        try render(window, name: "desktop-history")
        let currentID = player.currentPlaybackID
        let starts = audio.starts
        panels.enterMiniPlayer()
        try await settle()
        if let mini = panels.miniPlayerWindow {
            NSApp.appearance = NSAppearance(named: .darkAqua)
            mini.appearance = NSAppearance(named: .darkAqua)
            try render(mini, name: "desktop-mini")
        }
        try checks.check(currentID == player.currentPlaybackID && audio.starts == starts, "Navigation and mini-player do not restart playback")
        panels.showPlayer()
        try checks.check(panels.showsSongDetails && panels.selectedHistoryID == currentID, "Main window retains history selection after mini-player")
        NSApp.appearance = NSAppearance(named: .aqua)
        window.appearance = NSAppearance(named: .aqua)
        session.signOut()
        panels.loginDraftLoaded = true
        try await settle()
        try checks.check(window.title == "Mercury Radio", "Sign-out replaces the song detail window title")
        try render(window, name: "desktop-sign-in")
        for expanded in [false, true] {
            let toolbarWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 160, height: 64),
                                         styleMask: [.borderless], backing: .buffered, defer: false)
            toolbarWindow.isReleasedWhenClosed = false
            let host = NSHostingController(rootView: MacPlayerToolbar(showsVolume: .constant(expanded))
                .environmentObject(player).environmentObject(panels).padding(16))
            host.sizingOptions = []
            toolbarWindow.contentViewController = host
            toolbarWindow.setContentSize(CGSize(width: 160, height: 64))
            try await settle()
            try render(toolbarWindow, name: expanded ? "desktop-toolbar-volume" : "desktop-toolbar-actions")
        }
        let presence = AppPresence(defaults: defaults, applyMode: { _ in })
        let settingsViews: [(String, AnyView)] = [
            ("desktop-settings-general", AnyView(AppearanceSettingsView())),
            ("desktop-settings-appearance", AnyView(MacAppearanceSettings())),
            ("desktop-settings-shortcuts", AnyView(MacKeyboardShortcutsSettings()))
        ]
        for (name, content) in settingsViews {
            let settingsWindow = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 680, height: 570),
                                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
            settingsWindow.isReleasedWhenClosed = false
            settingsWindow.title = "Settings"
            settingsWindow.toolbarStyle = .preference
            settingsWindow.appearance = NSAppearance(named: .aqua)
            let host = NSHostingController(rootView: content
                .environmentObject(player).environmentObject(panels).environmentObject(presence))
            host.sizingOptions = []
            settingsWindow.contentViewController = host
            settingsWindow.setContentSize(CGSize(width: 680, height: 570))
            try await settle()
            try render(settingsWindow, name: name)
        }
        print("Passed \(checks.count) offline desktop layout checks; renders: \(directory.path)")
    }
}

@MainActor private func checkAmbientLight(_ checks: RadioAssertions, directory: URL) async throws {
    let context = CGContext(data: nil, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(red: 0.9, green: 0.2, blue: 0.05, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
    let artwork = directory.appendingPathComponent("ambient-fixture.png")
    let bitmap = NSBitmapImageRep(cgImage: context.makeImage()!)
    try bitmap.representation(using: .png, properties: [:])!.write(to: artwork)
    let samples = try await MacAmbientPaletteLoader.samples(from: artwork)
    try checks.check(samples.allSatisfy { $0.x > 0.7 && $0.x > $0.y * 2 && $0.x > $0.z * 2 },
                     "Ambient palette preserves the artwork's dominant warm color: \(samples)")
    context.clear(CGRect(x: 0, y: 0, width: 32, height: 32))
    try checks.check(MercuryArtworkPalette.samples(from: context.makeImage()!) == MercuryArtworkPalette.fallback,
                     "Transparent artwork uses the neutral fallback")
    do {
        _ = try await MacAmbientPaletteLoader.samples(from: directory.appendingPathComponent("missing.png"))
        try checks.check(false, "Missing artwork must fail gracefully")
    } catch { try checks.check(true, "Missing artwork can fall back without failing playback") }
    let cancelled = Task { try await MacAmbientPaletteLoader.samples(from: artwork) }
    cancelled.cancel()
    do {
        _ = try await cancelled.value
        try checks.check(false, "Cancelled artwork must not publish a palette")
    } catch is CancellationError { try checks.check(true, "Cancelled artwork loads do not publish stale colors") }

    let pale = SIMD3<Double>(1, 0.94, 0.88)
    let dimmed = MercuryArtworkPalette.ambientSample(pale, dark: true)
    try checks.check(dimmed.x < 0.30 && abs(dimmed.z / dimmed.x - pale.z) < 0.001,
                     "Pale artwork keeps its hue without washing out dark-mode controls")
    try checks.check(MercuryArtworkPalette.ambientSample(.zero, dark: false).x >= 0.57,
                     "Black artwork keeps light-mode controls legible")
    try checks.check(MercuryArtworkPalette.ambientSample(pale, dark: false) == pale &&
                     MercuryArtworkPalette.ambientSample(.zero, dark: true) == .zero,
                     "Already contrasting ambient samples are unchanged")
    for scheme in [ColorScheme.dark, .light] {
        NSApp.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        func frame(at time: Double) throws -> Data {
            let renderer = ImageRenderer(content: MacAmbientLightFrame(samples: samples, time: time)
                .frame(width: 600, height: 480).environment(\.colorScheme, scheme))
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            else { throw CocoaError(.coderInvalidValue) }
            return data
        }
        let first = try frame(at: 0)
        let later = try frame(at: 12)
        func pixelDifference(_ lhs: Data, _ rhs: Data) -> Double {
            let a = NSBitmapImageRep(data: lhs)!, b = NSBitmapImageRep(data: rhs)!
            let count = a.bytesPerRow * a.pixelsHigh
            return (0..<count).reduce(0.0) { $0 + Double(abs(Int(a.bitmapData![$1]) - Int(b.bitmapData![$1]))) } / Double(count)
        }
        try checks.check(pixelDifference(first, later) > 1, "Ambient pools drift in \(scheme) appearance")
        // Compare pixels rather than PNG encoding; tolerate sub-pixel color
        // quantization from the asynchronous Canvas renderer.
        try checks.check(pixelDifference(first, frame(at: 0)) < 1,
                         "A fixed ambient time is stable for Reduce Motion in \(scheme) appearance")
        try first.write(to: directory.appendingPathComponent("ambient-\(scheme)-start.png"))
        try later.write(to: directory.appendingPathComponent("ambient-\(scheme)-later.png"))
    }
}

@MainActor private final class LayoutSilentAudio: AudioPlayback {
    var volume = 0.5
    var canResume = true
    var starts = 0
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    func start(_ url: URL) { starts += 1; onProgress?(0, 224, true) }
    func start(_ url: URL, at position: Double) { start(url) }
    func play() { onProgress?(78, 224, true) }
    func pause() { onProgress?(78, 224, false) }
    func clear() {}
}
