import SwiftUI

import AppKit
import Combine
import MediaPlayer
import UserNotifications

/// Native integrations observe the adapter; Pandora's service remains platform independent.
@MainActor
final class MacPlaybackIntegration: NSObject, UNUserNotificationCenterDelegate {
    private let player: PlayerModel
    private let defaults: UserDefaults
    private var observation: AnyCancellable?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var isRunning = false
    private var remoteTargets: [(MPRemoteCommand, Any)] = []
    private var artwork: NSImage?
    private var artworkURL: URL?
    private var artworkTask: Task<Void, Never>?
    private var notifiedID: UUID?
    private var wasPlaying = false
    private var lastDistributedID: UUID?
    private var dockArtwork: NSImage?
    private var lastDockKey = ""
    private lazy var bundleIcon = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    private lazy var pausePolicy = PlaybackInterruptionPolicy(player: player, defaults: defaults)
    private lazy var lastFM = LastFMController(player: player, defaults: defaults)
    private lazy var interruptionObserver = MacPlaybackInterruptionObserver(policy: pausePolicy, defaults: defaults)

    init(player: PlayerModel, defaults: UserDefaults = .standard) {
        self.player = player; self.defaults = defaults
        super.init()
    }
    func start() {
        guard !isRunning else { return }
        isRunning = true
        UNUserNotificationCenter.current().delegate = self
        registerRemoteCommands()
        observation = player.objectWillChange.debounce(for: .milliseconds(40), scheduler: RunLoop.main)
            .sink { [weak self] _ in Task { @MainActor in self?.update() } }
        interruptionObserver.start()
        observers.append((NotificationCenter.default, NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.update() }
        }))
        update()
    }
    /// Relinquish only Mercury's media controls and metadata before audio is released.
    func stop() {
        guard isRunning else { return }
        isRunning = false
        interruptionObserver.stop()
        observation?.cancel(); observation = nil
        artworkTask?.cancel(); artworkTask = nil
        for (center, token) in observers { center.removeObserver(token) }
        observers.removeAll()
        for (command, target) in remoteTargets { command.removeTarget(target) }
        remoteTargets.removeAll()
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        let notifications = UNUserNotificationCenter.current()
        if notifications.delegate === self { notifications.delegate = nil }
    }
    /// Remote commands also originate on MediaPlayer queues. Only the action
    /// itself hops to MainActor; the Objective-C callback must remain nonisolated.
    nonisolated static func makeRemoteHandler(_ action: @escaping @MainActor @Sendable () -> Void)
        -> @Sendable (MPRemoteCommandEvent?) -> MPRemoteCommandHandlerStatus {
        { _ in
            Task { @MainActor in action() }
            return .success
        }
    }
    private func register(_ command: MPRemoteCommand, _ action: @escaping @MainActor @Sendable () -> Void) {
        let target = command.addTarget(handler: Self.makeRemoteHandler { [weak self] in
            guard let self, self.isRunning else { return }
            action()
        })
        remoteTargets.append((command, target))
    }
    private func registerRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        register(c.playCommand) { [weak player] in player?.play() }
        register(c.pauseCommand) { [weak player] in player?.pause() }
        register(c.togglePlayPauseCommand) { [weak player] in player?.toggle() }
        register(c.nextTrackCommand) { [weak player] in player?.next() }
        register(c.likeCommand) { [weak player] in player?.rateCurrentTrack(positive: true) }
        register(c.dislikeCommand) { [weak player] in player?.rateCurrentTrack(positive: false) }
        c.previousTrackCommand.isEnabled = false
        c.changePlaybackPositionCommand.isEnabled = false
    }
    private func update() {
        guard isRunning else { return }
        let active = player.connected && player.currentTrack != nil
        updateRemoteCommands(active: active)
        guard active else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            artworkTask?.cancel(); artworkTask = nil; artwork = nil; artworkURL = nil
            lastDistributedID = nil; notifiedID = nil; wasPlaying = false
            updateDock()
            lastFM.update()
            return
        }
        updateActivePlayback()
    }
    private func updateRemoteCommands(active: Bool) {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.isEnabled = active
        c.pauseCommand.isEnabled = active
        c.togglePlayPauseCommand.isEnabled = active
        c.nextTrackCommand.isEnabled = active && !player.isLoading
        c.likeCommand.isEnabled = player.canRate
        c.dislikeCommand.isEnabled = player.canRate
        c.likeCommand.isActive = player.liked
        c.dislikeCommand.isActive = player.disliked
    }
    private func updateActivePlayback() {
        if artworkURL != player.artworkURL {
            artworkURL = player.artworkURL; artwork = nil
            artworkTask?.cancel()
            if let url = artworkURL {
                artworkTask = Task { [weak self] in
                    do {
                        let (data, response) = try await URLSession.shared.data(from: url)
                        guard let self, !Task.isCancelled, self.artworkURL == url,
                              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 5_000_000,
                              let image = NSImage(data: data) else { return }
                        self.artwork = image; self.update()
                    } catch { /* Artwork failure never interrupts audio. */ }
                }
            }
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: player.title, MPMediaItemPropertyArtist: player.artist,
            MPMediaItemPropertyAlbumTitle: player.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyIsLiveStream: false
        ]
        if player.duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = player.duration }
        if let artwork {
            info[MPMediaItemPropertyArtwork] = Self.makeNowPlayingArtwork(artwork)
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = player.isPlaying ? .playing : .paused
        if player.isPlaying, player.elapsed > 0, let id = player.currentPlaybackID {
            if lastDistributedID != id {
                lastDistributedID = id
                if defaults.bool(forKey: "broadcastSongChanges") {
                    // Public metadata only, opt-in because distributed events are visible to other apps.
                    if let payload = Self.broadcastObject(title: player.title, artist: player.artist,
                                                          album: player.album, station: player.station) {
                        // Sandboxed senders must keep userInfo nil. Use the allowed
                        // object string for a bounded, inert JSON metadata payload.
                        DistributedNotificationCenter.default().postNotificationName(
                            .init("app.mercuryradio.MercuryRadio.songChanged"), object: payload,
                            userInfo: nil, deliverImmediately: true)
                    }
                }
            }
            if notifiedID != id || (!wasPlaying && defaults.bool(forKey: "notifyResumedPlayback")) {
                notifiedID = id
                notifySong(id: id)
            }
        }
        wasPlaying = player.isPlaying
        updateDock()
        lastFM.update()
    }
    nonisolated static func broadcastObject(title: String, artist: String, album: String, station: String) -> String? {
        let payload: [String: Any] = ["title": String(title.prefix(1024)), "artist": String(artist.prefix(1024)),
            "album": String(album.prefix(1024)), "station": String(station.prefix(1024)), "playing": true]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]),
              data.count <= 32 * 1024 else { return nil }
        return String(data: data, encoding: .utf8)
    }
    /// MediaPlayer calls this handler on its own queue. Construct it outside
    /// MainActor isolation and capture only a private, immutable image copy.
    nonisolated static func makeNowPlayingArtwork(_ image: NSImage) -> MPMediaItemArtwork {
        let snapshot = image.copy() as! NSImage
        return MPMediaItemArtwork(boundsSize: snapshot.size) { _ in snapshot }
    }
    /// NSImage drawing handlers are lazy and may also be invoked off the main
    /// thread when AppKit requests a Dock icon representation.
    nonisolated static func makeDockArtwork(_ image: NSImage, inset: CGFloat = 16, playbackStatus: Bool? = nil) -> NSImage {
        let snapshot = image.copy() as! NSImage
        return NSImage(size: NSSize(width: 256, height: 256), flipped: false) { _ in
            NSGraphicsContext.saveGraphicsState()
            let imageRect = NSRect(x: inset, y: inset, width: 256 - inset * 2, height: 256 - inset * 2)
            if inset > 0 { NSBezierPath(roundedRect: imageRect, xRadius: 38, yRadius: 38).addClip() }
            snapshot.draw(in: imageRect)
            NSGraphicsContext.restoreGraphicsState()
            if let playing = playbackStatus {
                // Playback state is part of the image, not a notification badge:
                // macOS may suppress badgeLabel when badges aren't authorized.
                let badge = NSBezierPath(ovalIn: NSRect(x: 160, y: 8, width: 88, height: 88))
                NSColor(white: 0.12, alpha: 0.96).setFill(); badge.fill()
                NSColor.white.withAlphaComponent(0.9).setStroke(); badge.lineWidth = 2; badge.stroke()
                NSColor.white.setFill()
                if playing {
                    let play = NSBezierPath()
                    play.move(to: NSPoint(x: 192, y: 32))
                    play.line(to: NSPoint(x: 192, y: 72))
                    play.line(to: NSPoint(x: 224, y: 52))
                    play.close(); play.fill()
                } else {
                    for x in [CGFloat(190), CGFloat(210)] {
                        NSBezierPath(roundedRect: NSRect(x: x, y: 34, width: 11, height: 36), xRadius: 2, yRadius: 2).fill()
                    }
                }
            }
            return true
        }
    }
    private func updateDock() {
        let active = player.connected && player.currentTrack != nil
        let useArt = defaults.bool(forKey: "dockAlbumArt") && active
        let showStatus = defaults.bool(forKey: "dockPlaybackBadge") && active
        let key = "\(useArt):\(showStatus):\(player.currentPlaybackID?.uuidString ?? ""):\(player.isPlaying):\(artwork != nil)"
        guard key != lastDockKey else { return }; lastDockKey = key
        // Remove the old notification badge, which is subject to system permissions.
        NSApp.dockTile.badgeLabel = nil
        if useArt, let artwork {
            let image = Self.makeDockArtwork(artwork, playbackStatus: showStatus ? player.isPlaying : nil)
            dockArtwork = image; NSApp.applicationIconImage = image
        } else if showStatus {
            let image = Self.makeDockArtwork(bundleIcon, inset: 0, playbackStatus: player.isPlaying)
            dockArtwork = image; NSApp.applicationIconImage = image
        } else {
            dockArtwork = nil
            NSApp.applicationIconImage = nil
        }
        NSApp.dockTile.display()
    }
    private func notifySong(id: UUID, waitForArtwork: Bool = true) {
        if waitForArtwork, artwork == nil, artworkURL != nil {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(1))
                guard let self, self.player.currentPlaybackID == id, self.player.isPlaying else { return }
                self.notifySong(id: id, waitForArtwork: false)
            }
            return
        }
        guard defaults.bool(forKey: "songNotifications") else { return }
        let center = UNUserNotificationCenter.current()
        let category = UNNotificationCategory(identifier: "SONG", actions: [
            UNNotificationAction(identifier: "SKIP", title: "Skip Song"),
            UNNotificationAction(identifier: "LIKE", title: "Thumbs Up"),
            UNNotificationAction(identifier: "DISLIKE", title: "Thumbs Down")
        ], intentIdentifiers: [])
        center.setNotificationCategories([category])
        let content = UNMutableNotificationContent()
        content.title = player.title; content.subtitle = player.artist
        content.body = player.station; content.categoryIdentifier = "SONG"
        content.userInfo = ["playbackID": id.uuidString]
        if let data = artwork?.tiffRepresentation, let rep = NSBitmapImageRep(data: data),
           let png = rep.representation(using: .png, properties: [:]) {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("MercuryNotifications", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent("current.png")
            if (try? png.write(to: url, options: .atomic)) != nil,
               let attachment = try? UNNotificationAttachment(identifier: "cover", url: url) { content.attachments = [attachment] }
        }
        center.add(UNNotificationRequest(identifier: "mercury-current-song", content: content, trigger: nil))
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner])
    }
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void) {
        let id = response.notification.request.content.userInfo["playbackID"] as? String
        let action = response.actionIdentifier
        completionHandler()
        Task { @MainActor [weak self] in
            if let self, id == self.player.currentPlaybackID?.uuidString {
                switch action {
                case "SKIP": self.player.next()
                case "LIKE": self.player.rateCurrentTrack(positive: true)
                case "DISLIKE": self.player.rateCurrentTrack(positive: false)
                default: PandoraPanels.shared.showSongInfo()
                }
            }
        }
    }
}

/// Uses only documented workspace events. Display sleep is distinct from screen
/// locking or screensaver activation; user-session switching is distinct from
/// application focus. Never subscribe to undocumented distributed event names.
@MainActor final class MacPlaybackInterruptionObserver {
    private let policy: PlaybackInterruptionPolicy
    private let defaults: UserDefaults
    private let center: NotificationCenter
    private var tokens: [NSObjectProtocol] = []
    private var revision = 0
    init(policy: PlaybackInterruptionPolicy, defaults: UserDefaults,
         center: NotificationCenter = NSWorkspace.shared.notificationCenter) {
        self.policy = policy; self.defaults = defaults; self.center = center
    }
    func start() {
        guard tokens.isEmpty else { return }
        revision += 1
        let currentRevision = revision
        for (begin, end, reason, key) in [
            (NSWorkspace.willSleepNotification, NSWorkspace.didWakeNotification, "sleep", nil as String?),
            (NSWorkspace.screensDidSleepNotification, NSWorkspace.screensDidWakeNotification, "display", "pauseOnDisplaySleep"),
            (NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.sessionDidBecomeActiveNotification, "session", "pauseOnUserSwitch")
        ] {
            tokens.append(center.addObserver(forName: begin, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.tokens.isEmpty, self.revision == currentRevision else { return }
                    self.policy.begin(reason, enabled: key.map { self.defaults.bool(forKey: $0) } ?? true)
                }
            })
            tokens.append(center.addObserver(forName: end, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, !self.tokens.isEmpty, self.revision == currentRevision else { return }
                    self.policy.end(reason)
                }
            })
        }
    }
    func stop() {
        revision += 1
        for token in tokens { center.removeObserver(token) }
        tokens.removeAll()
        policy.cancel()
    }
    isolated deinit { for token in tokens { center.removeObserver(token) } }
}

/// An automatic pause may resume only if no manual playback action intervened.
@MainActor final class PlaybackInterruptionPolicy {
    private let player: PlayerModel
    private let defaults: UserDefaults
    private var reasons: Set<String> = []
    private var pausedRevision: Int?
    private var pausedID: UUID?
    init(player: PlayerModel, defaults: UserDefaults) { self.player = player; self.defaults = defaults }
    func cancel() { reasons.removeAll(); pausedRevision = nil; pausedID = nil }
    func begin(_ reason: String, enabled: Bool) {
        guard enabled, reasons.insert(reason).inserted else { return }
        guard reasons.count == 1, player.isPlaying || player.isLoading else { return }
        player.pause()
        pausedRevision = player.playbackActionRevision; pausedID = player.currentPlaybackID
    }
    func end(_ reason: String) {
        reasons.remove(reason)
        guard reasons.isEmpty else { return }
        defer { pausedRevision = nil; pausedID = nil }
        guard defaults.bool(forKey: "resumeAfterInterruption"), let pausedRevision,
              player.playbackActionRevision == pausedRevision, player.currentPlaybackID == pausedID,
              player.connected else { return }
        player.play()
    }
}

/// Flat items avoid SwiftUI submenu rebuilding during playback updates.
struct PandoraLinkMenu: View {
    let song: PandoraHistorySong
    var body: some View {
        Group {
            if let url = song.songURL { Link("Open Song on Pandora", destination: url) }
            if let url = song.artistURL { Link("Open Artist on Pandora", destination: url) }
            if let url = song.albumURL { Link("Open Album on Pandora", destination: url) }
        }
    }
}
