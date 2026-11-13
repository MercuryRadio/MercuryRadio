import AppKit
import Foundation
import MediaPlayer

@MainActor private final class ParityAudio: AudioPlayback {
    var volume = 0.5
    var canResume = false
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    var starts = 0
    func start(_ url: URL) { starts += 1; canResume = true; onProgress?(0, 180, true) }
    func start(_ url: URL, at position: Double) { start(url) }
    func play() { onProgress?(1, 180, true) }
    func pause() { onProgress?(1, 180, false) }
    func clear() { canResume = false; onProgress?(0, 0, false) }
}
private actor LastFMFixture: PandoraTransport {
    var requests: [URLRequest] = []
    let json: String
    init(_ json: String) { self.json = json }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        return (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
    func captured() -> [URLRequest] { requests }
}
/// The fixture owns immutable Cocoa artwork objects and only reads them from
/// one background queue, matching MediaPlayer's request-handler contract.
nonisolated private final class ArtworkRequestFixture: @unchecked Sendable {
    let nowPlaying: MPMediaItemArtwork
    let dock: NSImage
    let playing: NSImage
    let paused: NSImage
    init(image: NSImage) {
        nowPlaying = MacPlaybackIntegration.makeNowPlayingArtwork(image)
        dock = MacPlaybackIntegration.makeDockArtwork(image)
        playing = MacPlaybackIntegration.makeDockArtwork(image, playbackStatus: true)
        paused = MacPlaybackIntegration.makeDockArtwork(image, playbackStatus: false)
    }
}
@main struct ParityChecks {
    @MainActor static func main() async throws {
        let t = RadioAssertions()
        let suite = "Mercury.ParityChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "autoplayLastStation")
        let api = RadioTestAPI(), audio = ParityAudio()
        let service = RadioSession(pandora: api)
        let player = PlayerModel(session: service, audio: audio, defaults: defaults)
        service.signIn(email: "fixture", password: "fixture")
        try await t.wait("login", until: { player.connected })
        player.selectStation(token: "one")
        try await t.wait("play", until: { player.isPlaying })
        let genres = try await player.genreStations()
        try t.check(genres.first?.stations.first?.stationToken == "G1", "Genre tokens pass through the service")
        var feedback: [(String, Bool)] = []
        player.onFeedback = { song, positive in feedback.append((song.title, positive)) }
        player.rateCurrentTrack(positive: true)
        try await t.wait("feedback event", until: { feedback.count == 1 })
        try t.check(feedback[0].1 && audio.starts == 1, "Successful feedback is available to opt-in loved-track sync without advancing")
        api.sleepFailure = PandoraError.transport
        let previous = player.currentPlaybackID
        player.tiredOfSong()
        try await t.wait("failed snooze", until: { !player.isRating })
        try t.check(player.currentPlaybackID == previous && player.liked, "Failed snooze preserves playback and rating")
        api.sleepFailure = nil
        player.tiredOfSong()
        try await t.wait("snooze", until: { player.currentPlaybackID != previous })
        try t.check(api.sleptTracks.count == 2 && api.playlistCalls.count == 2 && feedback.count == 1, "Snooze requests fresh recommendations without saving a negative rating")
        api.delaySleep = true
        player.tiredOfSong()
        try await t.wait("snooze in flight", until: { api.sleepReply != nil })
        player.selectStation(token: "two")
        try await t.wait("switch", until: { player.stationToken == "two" && !player.isLoading })
        let switched = player.currentPlaybackID
        api.sleepReply?.resume(); api.sleepReply = nil
        try await Task.sleep(for: .milliseconds(20))
        try t.check(player.currentPlaybackID == switched && player.stationToken == "two", "A late snooze reply never skips the newly selected station")
        api.delaySleep = false
        player.setVolume(0.65); player.mute()
        try t.check(player.volume == 0, "Mute silences playback")
        player.unmute()
        try t.check(player.volume == 0.65, "Unmute restores volume")
        player.changeVolume(by: 2)
        try t.check(player.volume == 1, "Volume shortcuts clamp")
        defaults.set(true, forKey: "resumeAfterInterruption")
        let policy = PlaybackInterruptionPolicy(player: player, defaults: defaults)
        policy.begin("display", enabled: true)
        try t.check(!player.isPlaying, "Display sleep pauses playing audio")
        policy.begin("session", enabled: true)
        policy.end("display")
        try t.check(!player.isPlaying, "Nested interruptions do not resume early")
        policy.end("session")
        try t.check(player.isPlaying, "Last interruption ending resumes automatically paused playback")
        policy.begin("display", enabled: true); player.pause(); policy.end("display")
        try t.check(!player.isPlaying, "A manual pause prevents automatic resume")
        policy.begin("display", enabled: true); policy.end("display")
        try t.check(!player.isPlaying, "Previously paused playback stays paused")
        player.play(); policy.begin("display", enabled: true)
        player.selectStation(token: "one")
        try await t.wait("manual station change", until: { player.stationToken == "one" && !player.isLoading })
        player.pause(); policy.end("display")
        try t.check(!player.isPlaying, "Changing stations invalidates pending auto-resume")
        let eventCenter = NotificationCenter()
        let eventPolicy = PlaybackInterruptionPolicy(player: player, defaults: defaults)
        let events = MacPlaybackInterruptionObserver(policy: eventPolicy, defaults: defaults, center: eventCenter)
        // New triggers have their own preferences; old lock/screensaver choices
        // must not silently opt users into different pause timing.
        defaults.set(true, forKey: "pauseOnLock")
        defaults.set(true, forKey: "pauseOnScreensaver")
        events.start(); events.start()
        player.play()
        eventCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        eventCenter.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(20))
        try t.check(player.isPlaying, "Display and user-switch pausing are opt-in, independent of retired preferences")
        defaults.set(true, forKey: "pauseOnDisplaySleep")
        defaults.set(true, forKey: "pauseOnUserSwitch")
        eventCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        try await t.wait("display sleep event", until: { !player.isPlaying })
        try t.check(!player.isPlaying, "Supported display notification pauses playback")
        eventCenter.post(name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(20))
        eventCenter.post(name: NSWorkspace.screensDidWakeNotification, object: nil)
        try await Task.sleep(for: .milliseconds(20))
        try t.check(!player.isPlaying, "Display waking cannot resume while the user session remains inactive")
        eventCenter.post(name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        try await t.wait("user session returns", until: { player.isPlaying })
        try t.check(player.isPlaying, "Returning to the user session resumes after the final interruption")
        eventCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        try await t.wait("system sleep event", until: { !player.isPlaying })
        player.pause()
        eventCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await Task.sleep(for: .milliseconds(20))
        try t.check(!player.isPlaying, "Manual pause still prevents resume after a supported wake event")
        player.play()
        eventCenter.post(name: NSWorkspace.screensDidSleepNotification, object: nil)
        events.stop()
        try await Task.sleep(for: .milliseconds(20))
        try t.check(player.isPlaying, "Stopping observers invalidates an already queued pause event")
        eventCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        try await Task.sleep(for: .milliseconds(20))
        try t.check(player.isPlaying, "Stopped observers no longer react to system events")
        events.start()
        eventCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        try await t.wait("restarted sleep observer", until: { !player.isPlaying })
        events.stop(); events.start()
        eventCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await Task.sleep(for: .milliseconds(20))
        try t.check(!player.isPlaying, "Restarted observers cannot revive a canceled automatic-resume snapshot")
        events.stop()
        try t.check(PandoraProxySettings().valid && PandoraProxySettings().dictionary == nil, "Default networking uses system proxy settings")
        try t.check(PandoraProxySettings(mode: .http, host: "127.0.0.1", port: 8080).dictionary?["HTTPSPort"] as? Int == 8080, "HTTP override includes TLS CONNECT")
        try t.check(PandoraProxySettings(mode: .socks, host: "localhost", port: 1080).dictionary?["SOCKSProxy"] as? String == "localhost", "SOCKS override is available")
        for host in ["", "http://localhost", "user@host", "host/path", " host"] {
            try t.check(!PandoraProxySettings(mode: .http, host: host).valid, "Invalid proxy hosts are rejected")
        }
        try t.check(!PandoraProxySettings(mode: .http, host: "host", port: 0).valid, "Invalid proxy port rejected")
        try t.check(PandoraClient.pandoraURL("https://www.pandora.com/artist/track") != nil, "Pandora metadata URLs are allowed")
        for url in ["https://pandora.com.evil.test/x", "javascript:alert(1)", "https://user:password@pandora.com/x"] {
            try t.check(PandoraClient.pandoraURL(url) == nil, "Browser actions reject unrelated hosts and credentials")
        }
        var delivery = AudioProxyDelivery(skip: 3, remaining: 4)
        try t.check(delivery.consume(Data([0, 1])).isEmpty && delivery.skip == 1, "Full-body proxy responses skip bytes across chunks")
        try t.check(delivery.consume(Data([2, 3, 4])) == Data([3, 4]), "Proxy audio begins at the requested offset")
        try t.check(delivery.consume(Data([5, 6, 7, 8])) == Data([5, 6]) && delivery.complete, "Proxy range stops at its requested length")
        var partial = AudioProxyDelivery(skip: 0, remaining: nil)
        try t.check(partial.consume(Data([1, 2, 3])) == Data([1, 2, 3]) && !partial.complete, "Open-ended partial responses stream without whole-song buffering")
        let menu = MercuryMenuBarController(player: player, panels: PandoraPanels(player: player, defaults: defaults), defaults: defaults)
        menu.rebuildMenu()
        let firstItem = menu.menu.items.first!
        menu.menuWillOpen(menu.menu)
        let previousTitle = player.title
        player.title = "Changed while tracking"
        menu.menuNeedsUpdate(menu.menu)
        try t.check(menu.menu.items.first === firstItem && firstItem.title == previousTitle,
                    "An open native menu ignores update requests and retains its tracking objects")
        menu.menuDidClose(menu.menu)
        menu.menuNeedsUpdate(menu.menu)
        try t.check(menu.menu.items.first?.title == "Changed while tracking", "A closed menu refreshes on the next opening")
        player.title = previousTitle
        try t.check(menu.dockMenu().items.contains { $0.title == "Skip Song" && $0.isEnabled }, "Dock playback actions are available")
        try t.check(menu.dockMenu().items.contains { $0.title == "Tired of This Song" }, "Dock exposes snooze")
        try t.check(!MercuryUpdater.configurationIsValid(feed: "https://updates.example.invalid/feed", publicKey: "PLACEHOLDER"), "Updater placeholders cannot enable update downloads")
        try t.check(MercuryUpdater.configurationIsValid(feed: "https://updates.test/feed", publicKey: Data(repeating: 1, count: 32).base64EncodedString()), "Signed updater configuration can be enabled")
        try t.check(!MercuryUpdater.configurationIsValid(feed: "http://updates.test/feed", publicKey: Data(repeating: 1, count: 32).base64EncodedString()), "Updater requires HTTPS")
        let broadcast = MacPlaybackIntegration.broadcastObject(title: "A \"quoted\" song", artist: "Élodie", album: "Album", station: "Station")!
        let payload = try JSONSerialization.jsonObject(with: Data(broadcast.utf8)) as! [String: Any]
        try t.check(payload["title"] as? String == "A \"quoted\" song" && payload["artist"] as? String == "Élodie", "Sandbox-safe broadcast object preserves Unicode and escapes strings")
        try t.check(payload.count == 5 && payload["token"] == nil, "Distributed metadata contains no credential or track tokens")
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let cover = NSImage(size: NSSize(width: 64, height: 64))
        cover.addRepresentation(bitmap)
        let artworkFixture = ArtworkRequestFixture(image: cover)
        cover.size = NSSize(width: 128, height: 128)
        let artworkResult = await withCheckedContinuation { (continuation: CheckedContinuation<(Bool, NSSize?, Bool), Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let image = artworkFixture.nowPlaying.image(at: NSSize(width: 64, height: 64))
                let dockData = artworkFixture.dock.tiffRepresentation
                continuation.resume(returning: (!Thread.isMainThread, image?.size, dockData?.isEmpty == false))
            }
        }
        try t.check(artworkResult.0 && artworkResult.1 != nil, "Now Playing artwork can be requested on MediaPlayer's background queue without a MainActor trap")
        try t.check(artworkResult.1 == NSSize(width: 64, height: 64), "Now Playing requests use an immutable snapshot of the cover")
        try t.check(artworkResult.2, "Lazy Dock artwork also renders safely on a background queue")
        let statusImages = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: [artworkFixture.dock.tiffRepresentation,
                    artworkFixture.playing.tiffRepresentation, artworkFixture.paused.tiffRepresentation])
            }
        }
        try t.check(statusImages.allSatisfy { $0?.isEmpty == false }, "Dock status images render without notification permission or system badge APIs")
        try t.check(statusImages[0] != statusImages[1] && statusImages[0] != statusImages[2], "Playing and paused overlays visibly alter the base Dock image")
        try t.check(statusImages[1] != statusImages[2], "Play and pause produce distinct Dock indicators")
        if let preview = CommandLine.arguments.firstIndex(of: "--dock-preview"), CommandLine.arguments.count > preview + 1,
           let icon = NSImage(contentsOfFile: CommandLine.arguments[preview + 1]) {
            for (name, status) in [("playing", true), ("paused", false)] {
                let image = MacPlaybackIntegration.makeDockArtwork(icon, inset: 0, playbackStatus: status)
                if let data = image.tiffRepresentation, let rep = NSBitmapImageRep(data: data),
                   let png = rep.representation(using: .png, properties: [:]) {
                    try png.write(to: URL(fileURLWithPath: "/tmp/mercury-dock-\(name).png"))
                }
            }
        }
        var remoteActions = 0
        var remoteActionOnMain = false
        let remoteHandler = MacPlaybackIntegration.makeRemoteHandler {
            remoteActions += 1; remoteActionOnMain = Thread.isMainThread
        }
        let remoteAcknowledged = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: remoteHandler(nil) == .success)
            }
        }
        try t.check(remoteAcknowledged, "Media-key callbacks accept events on a background queue without a MainActor trap")
        try await t.wait("remote action reaches main actor", until: { remoteActions == 1 })
        try t.check(remoteActionOnMain, "Media-key actions execute on the main actor")
        var clock = ScrobbleClock()
        clock.advance(position: 20, playing: true)
        try t.check(!clock.eligible(duration: 180), "Restored playback position is not listened time")
        for n in 1...89 { clock.advance(position: 20 + Double(n), playing: true) }
        try t.check(!clock.eligible(duration: 180), "Scrobble waits for half the song")
        clock.advance(position: 110, playing: true)
        try t.check(clock.eligible(duration: 180) && !clock.eligible(duration: 30), "Scrobble threshold and minimum duration")
        clock.advance(position: 999, playing: true)
        try t.check(clock.listened == 90, "Seeks do not count as listening")
        clock.advance(position: 999, playing: false); clock.advance(position: 1000, playing: true)
        try t.check(clock.listened == 90, "Paused time does not count")
        try t.check(LastFMClient.signature(["b": "2", "a": "1", "format": "json"], secret: "secret") == "670699129dd49818b5abd9e7c2fd6569", "Last.fm signature sorts fields and excludes format")
        let config = LastFMConfiguration(apiKey: String(repeating: "a", count: 32), secret: String(repeating: "b", count: 32))
        let transport = LastFMFixture("{\"token\":\"fixture-token\"}")
        let client = LastFMClient(configuration: config, transport: transport)
        _ = try await client.call("auth.getToken")
        let request = await transport.captured()[0]
        try t.check(request.httpMethod == "POST" && request.url?.scheme == "https", "Last.fm uses encrypted POST requests")
        try t.check(String(decoding: request.httpBody!, as: UTF8.self).contains("api_sig="), "Last.fm requests are signed")
        let denied = LastFMClient(configuration: config, transport: LastFMFixture("{\"error\":14}"))
        do { _ = try await denied.call("auth.getSession"); try t.check(false, "Expected authorization error") }
        catch LastFMError.response(14) { try t.check(true, "Last.fm errors are detected even with HTTP 200") }
        let placeholder = LastFMClient(configuration: .init(apiKey: "PLACEHOLDER", secret: "PLACEHOLDER"), transport: transport)
        do { _ = try await placeholder.call("auth.getToken"); try t.check(false, "Expected placeholder refusal") }
        catch LastFMError.notConfigured { try t.check(await transport.captured().count == 1, "Placeholder builds never send Last.fm requests") }
        print("Passed \(t.count) Hermes parity checks (fixtures only; no network, credentials, notifications, or media-key registration)")
    }
}
