import Foundation
import Combine

@MainActor
private final class TestAudio: AudioPlayback {
    var volume = 0.5
    var canResume = false
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    var started: [URL] = []
    var startPositions: [Double] = []
    var playCount = 0
    var clearCount = 0
    func start(_ url: URL) { started.append(url); canResume = true; onProgress?(0, 180, true) }
    func start(_ url: URL, at position: Double) { startPositions.append(position); start(url) }
    func play() { playCount += 1; onProgress?(12, 180, true) }
    func pause() { onProgress?(12, 180, false) }
    func clear() { clearCount += 1; canResume = false; onProgress?(0, 0, false) }
}

@MainActor
private final class TestHistorySync: HistorySyncing {
    var calls: [String] = []
    var remote: [RadioSession.PlaybackEntry] = []
    var pending: CheckedContinuation<[RadioSession.PlaybackEntry], Error>?
    var delay = false
    var fail = false
    var stationSelections: [String: SyncedStationSelection] = [:]
    var delayStation = false
    var pendingStation: CheckedContinuation<SyncedStationSelection?, Error>?
    func synchronizeStation(account: String, selection: SyncedStationSelection?) async throws -> SyncedStationSelection? {
        if delayStation { return try await withCheckedThrowingContinuation { pendingStation = $0 } }
        if fail { throw URLError(.notConnectedToInternet) }
        let winner = SyncedStationSelection.newest(selection, stationSelections[account])
        stationSelections[account] = winner
        return winner
    }
    func synchronize(account: String, entries: [RadioSession.PlaybackEntry]) async throws -> [RadioSession.PlaybackEntry] {
        calls.append(account)
        if delay { return try await withCheckedThrowingContinuation { pending = $0 } }
        if fail { throw URLError(.notConnectedToInternet) }
        return RadioSession.mergedHistory(entries, remote)
    }
}

@main
struct PlayerModelChecks {
    @MainActor static func main() async throws {
        let test = RadioAssertions()
        let api = RadioTestAPI()
        let session = RadioSession(pandora: api)
        let audio = TestAudio()
        let suite = "Mercury.PlayerChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Double.nan, forKey: "pandoraVolume")
        let model = PlayerModel(session: session, audio: audio, defaults: defaults)
        try test.check(model.stationOrder == .recentlyPlayed, "Station sorting defaults to Recently Played")
        model.stations = [
            PandoraStation(stationToken: "z", stationName: "Zulu", addedAt: Date(timeIntervalSince1970: 2), lastPlayedAt: Date(timeIntervalSince1970: 1)),
            PandoraStation(stationToken: "a", stationName: "Alpha", addedAt: Date(timeIntervalSince1970: 1), lastPlayedAt: Date(timeIntervalSince1970: 2))
        ]
        for (order, expected) in [(StationOrder.nameAscending, ["a", "z"]), (.nameDescending, ["z", "a"]),
                                  (.newest, ["z", "a"]), (.oldest, ["a", "z"]), (.recentlyPlayed, ["a", "z"])] {
            model.setStationOrder(order)
            try test.check(model.orderedStations.map(\.id) == expected, "Shared station order: \(order.title)")
        }
        model.setStationOrder(.nameDescending)
        let restoredSort = PlayerModel(session: RadioSession(pandora: RadioTestAPI()), audio: TestAudio(), defaults: defaults)
        try test.check(restoredSort.stationOrder == .nameDescending, "Station sorting persists across launches")
        try test.check(audio.started.isEmpty, "Changing station sort order does not start playback")
        let quickMix = PandoraStation(stationToken: "mix", stationName: "QuickMix", isQuickMix: true)
        try test.check(model.showQuickMix, "QuickMix is visible by default")
        try test.check(quickMix.displayName == "QuickMix (Shuffle Stations)", "QuickMix has the explanatory display label")
        try test.check(PandoraStation(stationToken: "regular", stationName: "Regular Radio").displayName == "Regular Radio", "Regular station names stay unchanged")
        model.stations = [quickMix, PandoraStation(stationToken: "regular", stationName: "Regular Radio")]
        model.setShowQuickMix(false)
        try test.check(model.visibleStations.map(\.id) == ["regular"] && model.stations.count == 2,
                       "Hiding QuickMix filters the list without removing the Pandora station")
        let hiddenQuickMix = PlayerModel(session: RadioSession(pandora: RadioTestAPI()), audio: TestAudio(), defaults: defaults)
        try test.check(!hiddenQuickMix.showQuickMix, "QuickMix visibility persists across launches")
        model.setShowQuickMix(true)
        try test.check(model.visibleStations.count == 2 && audio.started.isEmpty, "Showing QuickMix restores it without changing playback")
        model.stations = []
        try test.check(model.title == "Welcome to Mercury Radio" && !model.connected, "Initial presentation is unchanged")
        try test.check(model.volume == 0.5 && audio.volume == 0.5, "Invalid saved volume falls back to the default")
        model.play()
        try test.check(model.loginFocusRequest == 1 && audio.started.isEmpty, "Play when signed out focuses login")
        var connections: [Bool] = []
        let observer = model.$connected.dropFirst().sink { connections.append($0) }
        defer { observer.cancel() }
        // Authenticate the service directly: this test never invokes credential storage.
        session.signIn(email: "fixture", password: "fixture")
        try await test.wait("model login", until: { !model.isLoggingIn })
        try test.check(model.connected && model.title == "Choose a Pandora station" && model.stations.count == 2, "Service state reaches the UI")
        model.selectStation(token: "one")
        try await test.wait("model playback", until: { model.isPlaying })
        try test.check(model.title == "Song 1" && model.artist == "Artist" && model.album == "Album" && model.artworkURL != nil, "Track presentation includes all metadata")
        try test.check(model.stationToken == "one" && model.station == "First" && model.canRate && audio.started.count == 1, "Selection starts audio through the adapter")
        try test.check(model.playbackHistory.isEmpty, "Selected or buffering tracks are not yet song history")
        try test.check(model.songInfoEntries.count == 1 && model.songInfoEntries[0].id == model.currentPlaybackID, "Song Info includes the current song before its first playback progress event")
        api.songMetadata = PandoraSongInfo(lyrics: "Fixture complete lyrics", biography: "Fixture complete biography")
        let metadata = try await model.songInfo(for: model.songInfoEntries[0].track)
        try test.check(metadata.lyrics == "Fixture complete lyrics" && audio.started.count == 1 && api.playlistCalls.count == 1, "Inspecting song metadata neither starts audio nor fetches another playlist")
        api.songMetadataFailure = PandoraError.api(1001)
        do { _ = try await model.songInfo(for: model.songInfoEntries[0].track) } catch { }
        try test.check(model.connected && model.error == nil && model.title == "Song 1", "Song Info errors stay outside playback alerts and session expiry")
        api.songMetadataFailure = nil
        audio.onProgress?(32, 180, true)
        try test.check(model.playbackHistory.count == 1 && model.playbackHistory[0].track.title == "Song 1" && model.playbackHistory[0].station == "First", "Advancing audio records song metadata and its station")
        try test.check(model.elapsed == 32 && model.duration == 180, "Audio progress reaches the UI")
        model.pause()
        try test.check(!model.isPlaying, "Pause updates controls immediately")
        model.play()
        try test.check(model.isPlaying && audio.playCount == 1 && audio.started.count == 1, "Resume uses the current audio item without fetching a new track")
        audio.onProgress?(48, 180, true)
        try test.check(model.playbackHistory.count == 1, "Resume and repeated progress do not duplicate history")
        try test.check(model.songInfoEntries.count == 1, "A current song is not duplicated when it enters confirmed playback history")
        audio.onEnd?()
        try await test.wait("end of track", until: { audio.started.count == 2 })
        try test.check(model.title == "Song 2" && api.playlistCalls.count == 1, "Audio completion advances through the service queue")
        model.rateCurrentTrack(positive: true)
        try await test.wait("model feedback", until: { !model.isRating })
        try test.check(model.liked && model.canRate, "Feedback state updates UI controls")
        model.rateCurrentTrack(positive: true)
        try await test.wait("model undo feedback", until: { !model.isRating })
        try test.check(!model.liked && !model.disliked && model.currentTrack?.rating == 0
                       && model.songInfoEntries.last?.rating == RadioSession.SongRating.none, "Undo reaches current controls and Song Info before history has recorded the current song")
        try test.check(connections == [true], "Routine state updates do not re-publish connection and re-dock windows")
        audio.onFailure?("Fixture playback error")
        try test.check(!model.isPlaying && model.error == "Fixture playback error", "Audio errors reach the existing alert state")
        try test.check(model.playbackHistory.count == 1, "A stream that fails before advancing is absent from history")
        model.setVolume(2)
        try test.check(model.volume == 1 && audio.volume == 1 && defaults.double(forKey: "pandoraVolume") == 1, "Volume clamps and persists using the existing preference key")
        model.setVolume(.nan)
        try test.check(model.volume == 1, "Nonfinite volume is ignored")
        model.setVolume(-1)
        try test.check(model.volume == 0 && audio.volume == 0, "Volume clamps at zero")
        api.playlistFailure = PandoraError.api(1001)
        model.next()
        try await test.wait("model expiry", until: { !model.connected })
        try test.check(model.title == "Sign in to Pandora" && model.artist == "PANDORA" && model.album.isEmpty && model.artworkURL == nil, "Expiry clears track presentation")
        try test.check(model.stations.isEmpty && model.stationToken == nil && !model.isPlaying && !model.canRate && !model.liked, "Expiry clears controls and stops audio")
        try test.check(model.loginFocusRequest == 2 && connections == [true, false], "Expiry requests login and publishes one disconnect")
        try test.check(model.playbackHistory.isEmpty, "Session expiry clears song history from the UI")
        api.playlistFailure = nil
        session.signIn(email: "fixture", password: "fixture")
        try await test.wait("station editing model login", until: { model.connected })
        model.selectStation(token: "one")
        try await test.wait("station editing model playback", until: { model.currentTrack != nil })
        try await model.renameStation(token: "one", name: "Renamed station")
        try test.check(model.station == "Renamed station" && model.currentTrack != nil, "Station rename reaches the visual client without interrupting its track")
        try await model.deleteStation(token: "one")
        try test.check(model.title == "Choose a Pandora station" && model.album.isEmpty && model.artworkURL == nil
            && model.currentTrack == nil && model.stationToken == nil && !model.isPlaying,
            "Removing the active station clears artwork and playback controls in the visual client")
        let storageDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("Mercury.HistoryChecks.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: storageDirectory) }
        let fileStore = FilePlaybackHistoryStore(directory: storageDirectory)
        let archiveEntry = RadioSession.PlaybackEntry(id: UUID(), track: api.tracks("two")[0], station: "Second", stationToken: "two",
                                                    playedAt: Date(timeIntervalSince1970: 1700000000), rating: .up)
        try fileStore.save([archiveEntry], account: "history-account@example.com")
        let reopenedStore = FilePlaybackHistoryStore(directory: storageDirectory)
        try test.check(try reopenedStore.load(account: "history-account@example.com") == [archiveEntry], "A new filesystem adapter restores history and feedback metadata from disk")
        try test.check(try reopenedStore.load(account: "another-account").isEmpty, "Saved history is isolated by Pandora account")
        let files = try FileManager.default.contentsOfDirectory(at: storageDirectory, includingPropertiesForKeys: nil)
        let archiveFile = files[0]
        let archiveText = try String(contentsOf: archiveFile, encoding: .utf8)
        try test.check(!archiveFile.lastPathComponent.contains("history-account") && !archiveText.contains("audio.example.com")
            && !archiveText.contains("password") && !archiveText.contains("userAuthToken"), "History archives omit account names, stream URLs, passwords, and login tokens")
        let filePermissions = try FileManager.default.attributesOfItem(atPath: archiveFile.path)[.posixPermissions] as? NSNumber
        let directoryPermissions = try FileManager.default.attributesOfItem(atPath: storageDirectory.path)[.posixPermissions] as? NSNumber
        try test.check(filePermissions?.intValue == 0o600 && directoryPermissions?.intValue == 0o700, "Saved history files and their directory are private to the user")
        try fileStore.save([archiveEntry, archiveEntry], account: "history-account@example.com")
        try test.check(try fileStore.load(account: "history-account@example.com").count == 1, "Duplicate archive identities cannot duplicate history rows")
        try Data("invalid archive".utf8).write(to: archiveFile)
        do { _ = try fileStore.load(account: "history-account@example.com"); try test.check(false, "Reject corrupt history") } catch is DecodingError {}
        try Data(repeating: 32, count: 4 * 1024 * 1024 + 1).write(to: archiveFile)
        do { _ = try fileStore.load(account: "history-account@example.com"); try test.check(false, "Reject oversized history") } catch is CocoaError {}
        let uiHistory = MemoryPlaybackHistoryStore()
        uiHistory.accounts["history-ui"] = [archiveEntry]
        let uiAPI = RadioTestAPI()
        let uiSession = RadioSession(pandora: uiAPI, historyStore: uiHistory)
        let uiAudio = TestAudio()
        let historyModel = PlayerModel(session: uiSession, audio: uiAudio, defaults: defaults)
        uiSession.signIn(email: "history-ui", password: "fixture")
        try await test.wait("history visual login", until: { historyModel.connected })
        try test.check(historyModel.songInfoEntries == [archiveEntry] && historyModel.canRateHistoryEntry(archiveEntry) && uiAudio.started.isEmpty,
            "The visual client exposes restored entries and enables feedback without playing an old audio URL")
        try await historyModel.rateHistoryEntry(id: archiveEntry.id, positive: false)
        try test.check(historyModel.playbackHistory[0].rating == .down && uiAPI.ratings.last?.1 == "two"
            && historyModel.ratingHistoryID == nil && uiAudio.started.isEmpty,
            "Historical rating results update Song Info without starting audio")
        let resumeStore = MemoryPlaybackStateStore()
        let resumeHistory = MemoryPlaybackHistoryStore()
        let resumeAPI = RadioTestAPI()
        let resumeSession = RadioSession(pandora: resumeAPI, historyStore: resumeHistory, playbackStore: resumeStore)
        let resumeAudio = TestAudio()
        let resumeModel = PlayerModel(session: resumeSession, audio: resumeAudio, defaults: defaults)
        resumeSession.signIn(email: "resume-account", password: "fixture")
        try await test.wait("initial resume login", until: { resumeModel.connected })
        resumeModel.selectStation(token: "two")
        try await test.wait("initial resume song", until: { resumeModel.isPlaying })
        resumeAudio.onProgress?(72, 180, true)
        resumeModel.checkpointPlayback()
        try test.check(resumeModel.isPlaying && resumeAudio.canResume && resumeAudio.started.count == 1,
                       "Saving an iOS background checkpoint leaves background playback running")
        try test.check(resumeStore.accounts["resume-account"]?.shouldAutoplay == true,
                       "Leaving an active iOS window saves playing intent for the next launch")
        let interruptedID = resumeModel.currentPlaybackID
        try test.check(resumeStore.accounts["resume-account"]?.position == 72, "Playback checkpoints remember the interrupted position")
        try test.check(resumeStore.accounts["resume-account"]?.queue.count == 1, "Playback checkpoints include unplayed queue entries")
        let restartedAPI = RadioTestAPI()
        let restartedSession = RadioSession(pandora: restartedAPI, historyStore: resumeHistory, playbackStore: resumeStore)
        let restartedAudio = TestAudio()
        let restartedModel = PlayerModel(session: restartedSession, audio: restartedAudio, defaults: defaults)
        restartedSession.signIn(email: "resume-account", password: "fixture")
        try await test.wait("autoplay resumed song", until: { restartedModel.isPlaying })
        try test.check(restartedModel.stationToken == "two" && restartedModel.currentPlaybackID == interruptedID
                       && restartedAPI.playlistCalls.isEmpty && restartedAudio.startPositions == [72],
                       "Autoplay restores the last station and same song at its saved position without a new playlist")
        restartedAudio.onProgress?(73, 180, true)
        try test.check(restartedModel.playbackHistory.count == 1, "Continuing the same playback occurrence does not duplicate saved history")
        restartedAudio.onEnd?()
        try await test.wait("restored queue", until: { restartedAudio.started.count == 2 })
        try test.check(restartedModel.title == "Song 2" && restartedAudio.startPositions.last == 0 && restartedAPI.playlistCalls.isEmpty,
                       "A resumed song advances into its restored queue with the next song starting at zero")
        let expiredStore = MemoryPlaybackStateStore()
        let expiredCheckpoint = resumeStore.accounts["resume-account"]!
        expiredStore.accounts["resume-account"] = expiredCheckpoint
        let expiredAPI = RadioTestAPI()
        let expiredSession = RadioSession(pandora: expiredAPI,
            historyNow: { expiredCheckpoint.fetchedAt.addingTimeInterval(901) }, playbackStore: expiredStore)
        let expiredAudio = TestAudio()
        let expiredModel = PlayerModel(session: expiredSession, audio: expiredAudio, defaults: defaults)
        expiredSession.signIn(email: "resume-account", password: "fixture")
        try await test.wait("overnight automatic station restore", until: { expiredModel.isPlaying })
        try test.check(expiredModel.stationToken == "two" && expiredAPI.playlistCalls == ["two"]
                       && expiredAudio.startPositions == [0],
                       "An iPad-style relaunch resumes the saved playing station with fresh music after cached URLs expire")
        defaults.set(false, forKey: "autoplayLastStation")
        let manualAPI = RadioTestAPI()
        let manualSession = RadioSession(pandora: manualAPI, playbackStore: resumeStore)
        let manualAudio = TestAudio()
        let manualModel = PlayerModel(session: manualSession, audio: manualAudio, defaults: defaults)
        manualSession.signIn(email: "resume-account", password: "fixture")
        try await test.wait("manual resume login", until: { manualModel.connected })
        try await Task.sleep(for: .milliseconds(10))
        try test.check(manualAudio.started.isEmpty && manualModel.stationToken == nil, "Disabling autoplay leaves playback stopped after login")
        manualModel.selectStation(token: "two")
        try test.check(manualAudio.started.count == 1 && manualAPI.playlistCalls.isEmpty && manualModel.title == "Song 2",
                       "Manually selecting the saved station still restores its interrupted song")
        // Simulate the cached audio URL being rejected before playback advances.
        manualAudio.onFailure?("expired stream")
        try await test.wait("expired resume fallback", until: { manualAPI.playlistCalls.count == 1 && manualAudio.started.count == 2 })
        try test.check(manualModel.error == nil && manualModel.stationToken == "two", "An unusable saved stream retries the same station with a fresh playlist")
        manualAudio.onFailure?("fresh stream also failed")
        try test.check(manualModel.error == "fresh stream also failed" && manualAPI.playlistCalls.count == 1,
                       "Fresh-stream failure is reported instead of retrying forever")
        defaults.set(true, forKey: "autoplayLastStation")
        let otherAPI = RadioTestAPI()
        let otherSession = RadioSession(pandora: otherAPI, playbackStore: resumeStore)
        let otherAudio = TestAudio()
        let otherModel = PlayerModel(session: otherSession, audio: otherAudio, defaults: defaults)
        otherSession.signIn(email: "different-account", password: "fixture")
        try await test.wait("other resume account", until: { otherModel.connected })
        try await Task.sleep(for: .milliseconds(10))
        try test.check(otherAudio.started.isEmpty, "A different account cannot autoplay another account’s saved song")
        let resumeDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("Mercury.ResumeChecks.\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: resumeDirectory) }
        let diskResume = FilePlaybackStateStore(directory: resumeDirectory)
        let checkpoint = resumeStore.accounts["resume-account"]!
        try diskResume.save(checkpoint, account: "resume-account")
        try test.check(try FilePlaybackStateStore(directory: resumeDirectory).load(account: "resume-account") == checkpoint,
                       "A new playback-state adapter restores the complete checkpoint from disk")
        try test.check(try diskResume.load(account: "other-account") == nil, "Playback-state files are scoped to the authenticated account")
        let resumeFile = try FileManager.default.contentsOfDirectory(at: resumeDirectory, includingPropertiesForKeys: nil)[0]
        let resumePermissions = try FileManager.default.attributesOfItem(atPath: resumeFile.path)[.posixPermissions] as? NSNumber
        let resumeDirectoryPermissions = try FileManager.default.attributesOfItem(atPath: resumeDirectory.path)[.posixPermissions] as? NSNumber
        try test.check(resumePermissions?.intValue == 0o600 && resumeDirectoryPermissions?.intValue == 0o700,
                       "Cached stream URLs are kept in private playback-state files")
        let resumeText = try String(contentsOf: resumeFile, encoding: .utf8)
        try test.check(resumeText.contains("audio.example.com") && !resumeText.contains("password") && !resumeText.contains("userAuthToken"),
                       "Only the separate resume cache contains stream URLs; it stores no login credentials")
        try diskResume.save(nil, account: "resume-account")
        try test.check(try diskResume.load(account: "resume-account") == nil, "Clearing playback state removes its cached URLs")
        try diskResume.save(checkpoint, account: "resume-account")
        try Data("bad checkpoint".utf8).write(to: resumeFile)
        do { _ = try diskResume.load(account: "resume-account"); try test.check(false, "Reject corrupt playback state") } catch is DecodingError {}
        try Data(repeating: 32, count: 512 * 1024 + 1).write(to: resumeFile)
        do { _ = try diskResume.load(account: "resume-account"); try test.check(false, "Reject oversized playback state") } catch is CocoaError {}
        // Termination pauses through the adapter to capture the latest native clock.
        let clearsBeforeQuit = manualAudio.clearCount
        let volumeBeforeQuit = manualAudio.volume
        manualModel.prepareForTermination()
        try test.check(manualAudio.clearCount == clearsBeforeQuit + 1 && !manualAudio.canResume
                       && manualAudio.volume == volumeBeforeQuit && !manualModel.isPlaying,
                       "Quit releases the audio item without changing the app volume")
        try test.check(resumeStore.accounts["resume-account"]?.position == 12,
                       "Quit captures the final audio position rather than an older periodic checkpoint")
        try test.check(resumeStore.accounts["resume-account"]?.shouldAutoplay == true,
                       "The shutdown pause preserves playing intent for the next launch")
        manualModel.play()
        manualModel.pause()
        manualModel.checkpointPlayback()
        try test.check(!manualModel.isPlaying && resumeStore.accounts["resume-account"]?.shouldAutoplay == false,
                       "Backgrounding after an explicit Pause keeps playback stopped for the next launch")
        try test.check(resumeStore.accounts["resume-account"]?.shouldAutoplay == false,
                       "An explicit Pause immediately saves stopped playback intent")
        manualModel.prepareForTermination()
        try test.check(resumeStore.accounts["resume-account"]?.shouldAutoplay == false,
                       "Quitting after Pause keeps stopped intent")
        try diskResume.save(resumeStore.accounts["resume-account"], account: "resume-account")
        try test.check(try FilePlaybackStateStore(directory: resumeDirectory).load(account: "resume-account")?.shouldAutoplay == false,
                       "Paused intent survives a fresh disk-store instance")
        let pausedAPI = RadioTestAPI()
        let pausedSession = RadioSession(pandora: pausedAPI, playbackStore: resumeStore)
        let pausedAudio = TestAudio()
        let pausedModel = PlayerModel(session: pausedSession, audio: pausedAudio, defaults: defaults)
        pausedSession.signIn(email: "resume-account", password: "fixture")
        try await test.wait("restore stopped station", until: { pausedModel.stationToken == "two" })
        try test.check(!pausedModel.isPlaying && pausedAudio.started.isEmpty && pausedAPI.playlistCalls.isEmpty
                       && pausedModel.currentTrack != nil && pausedModel.elapsed == 12 && pausedModel.duration == 180,
                       "Relaunch restores the paused station and position without starting audio or fetching a playlist")
        pausedModel.play()
        try test.check(pausedAudio.startPositions == [12] && pausedModel.isPlaying
                       && resumeStore.accounts["resume-account"]?.shouldAutoplay == true,
                       "Explicit Play resumes the held song and restores playing intent")
        // Buffering/clock callbacks describe audio state, not a user's Pause command.
        pausedAudio.onProgress?(13, 180, false)
        pausedModel.prepareForTermination()
        try test.check(resumeStore.accounts["resume-account"]?.shouldAutoplay == true,
                       "Buffering and shutdown clock callbacks cannot turn playing intent into a manual pause")
        pausedAudio.canResume = false
        pausedModel.pause()
        try test.check(resumeStore.accounts["resume-account"]?.shouldAutoplay == false,
                       "Pause intent is saved even before audio can provide a resumable progress clock")
        manualSession.signOut()
        try test.check(resumeStore.accounts["resume-account"] == nil, "Explicit sign-out removes the account’s resume cache")
        let quittingAPI = RadioTestAPI()
        let quittingSession = RadioSession(pandora: quittingAPI)
        let quittingAudio = TestAudio()
        let quitting = PlayerModel(session: quittingSession, audio: quittingAudio, defaults: defaults)
        quittingSession.signIn(email: "quitting", password: "fixture")
        try await test.wait("quit request login", until: { quitting.connected })
        quittingAPI.delayPlaylist = true
        quitting.selectStation(token: "one")
        try await test.wait("quit request in flight", until: { quittingAPI.pendingPlaylist != nil })
        let lateQuitReply = quittingAPI.pendingPlaylist!; quittingAPI.pendingPlaylist = nil
        quitting.prepareForTermination()
        lateQuitReply.resume(returning: quittingAPI.tracks("one"))
        try await Task.sleep(for: .milliseconds(20))
        try test.check(quittingAudio.started.isEmpty && !quittingAudio.canResume,
                       "A playlist completing after shutdown cannot restart audio")
        // iCloud is opt-in on each device; these tests use an injected service,
        // never the real container or an Apple account.
        let syncAPI = RadioTestAPI()
        let syncStore = MemoryPlaybackHistoryStore()
        let syncSession = RadioSession(pandora: syncAPI, historyStore: syncStore)
        let syncAudio = TestAudio()
        let syncService = TestHistorySync()
        let syncDefaults = UserDefaults(suiteName: suite + ".sync")!
        defer { syncDefaults.removePersistentDomain(forName: suite + ".sync") }
        syncDefaults.set(false, forKey: "autoplayLastStation")
        #if !MERCURY_CLOUD
        syncDefaults.set(true, forKey: "syncSongHistoryWithICloud")
        let localModel = PlayerModel(session: RadioSession(pandora: RadioTestAPI()), audio: TestAudio(), defaults: syncDefaults)
        localModel.setHistorySyncEnabled(true)
        try test.check(!localModel.historySyncAvailable && !localModel.historySyncEnabled,
                       "A local build ignores an earlier iCloud opt-in")
        try test.check(syncDefaults.bool(forKey: "syncSongHistoryWithICloud"), "Local builds preserve the provisioned app's preference")
        syncDefaults.removeObject(forKey: "syncSongHistoryWithICloud")
        #endif
        let syncModel = PlayerModel(session: syncSession, audio: syncAudio, defaults: syncDefaults, historySync: syncService)
        syncSession.signIn(email: "sync-one", password: "fixture")
        try await test.wait("sync fixture login", until: { syncModel.connected })
        syncModel.syncHistoryNow()
        try await Task.sleep(for: .milliseconds(350))
        try test.check(!syncModel.historySyncEnabled && syncService.calls.isEmpty, "Sync defaults off and performs no cloud requests")
        let remoteEntry = RadioSession.PlaybackEntry(id: UUID(), track: syncAPI.tracks("one")[0], station: "First", stationToken: "one", playedAt: Date(timeIntervalSince1970: 1000))
        syncService.remote = [remoteEntry]
        syncModel.setHistorySyncEnabled(true)
        try await test.wait("remote history imported", until: { syncModel.playbackHistory.count == 1 && !syncModel.isSyncingHistory })
        try test.check(syncDefaults.bool(forKey: "syncSongHistoryWithICloud"), "Opt-in persists on this device")
        try test.check(syncModel.playbackHistory.first?.id == remoteEntry.id && syncAudio.started.isEmpty, "Importing history leaves playback alone")
        try test.check(syncStore.accounts["sync-one"]?.count == 1, "Imported history is saved locally")
        syncModel.syncHistoryNow()
        try await Task.sleep(for: .milliseconds(400))
        try test.check(syncModel.playbackHistory.count == 1, "Repeated sync does not duplicate a playback occurrence")
        syncService.delay = true
        syncModel.syncHistoryNow()
        try await test.wait("delayed sync", until: { syncService.pending != nil })
        let disabledReply = syncService.pending!; syncService.pending = nil
        syncModel.setHistorySyncEnabled(false)
        let another = RadioSession.PlaybackEntry(id: UUID(), track: syncAPI.tracks("one")[1], station: "First", stationToken: "one")
        disabledReply.resume(returning: [another])
        try await Task.sleep(for: .milliseconds(30))
        try test.check(syncModel.playbackHistory == [remoteEntry] && syncModel.historySyncStatus == "Off", "Disabling sync ignores an in-flight result and retains local history")
        let callsWhenDisabled = syncService.calls.count
        syncModel.syncHistoryNow()
        try test.check(syncService.calls.count == callsWhenDisabled, "Manual sync cannot bypass opt-out")
        syncModel.setHistorySyncEnabled(true)
        try await test.wait("account-change sync", until: { syncService.pending != nil })
        let oldAccountReply = syncService.pending!; syncService.pending = nil
        syncSession.signOut()
        syncSession.signIn(email: "sync-two", password: "fixture")
        try await test.wait("new sync account", until: { syncModel.connected })
        syncService.remote = []; syncService.delay = false
        oldAccountReply.resume(returning: [remoteEntry])
        try await Task.sleep(for: .milliseconds(400))
        try test.check(syncModel.playbackHistory.isEmpty && syncStore.accounts["sync-two"] == nil,
                       "A late sync result cannot leak history into another Pandora account")
        syncService.fail = true
        syncModel.syncHistoryNow()
        try await test.wait("offline sync error", until: { syncModel.historySyncStatus.hasPrefix("Sync unavailable") })
        try test.check(syncModel.connected && syncModel.error == nil, "Cloud failure does not sign out or interrupt playback")
        syncService.fail = false; syncService.delay = true
        syncModel.syncHistoryNow()
        try await test.wait("sync while local playback changes", until: { syncService.pending != nil })
        let playbackRaceReply = syncService.pending!; syncService.pending = nil
        syncModel.selectStation(token: "one")
        try await test.wait("new song during sync", until: { syncModel.currentTrack != nil })
        syncAudio.onProgress?(2, 180, true)
        let localDuringSync = syncModel.playbackHistory.first!.id
        syncService.delay = false
        playbackRaceReply.resume(returning: [remoteEntry])
        try await test.wait("merge in-flight local playback", until: { syncModel.playbackHistory.count == 2 && !syncModel.isSyncingHistory })
        try test.check(syncModel.playbackHistory.contains { $0.id == localDuringSync },
                       "A song recorded during a cloud request survives the incoming merge")
        syncModel.setHistorySyncEnabled(false)

        var rated = remoteEntry
        rated.rating = .up; rated.updatedAt = Date(timeIntervalSince1970: 1100)
        try test.check(RadioSession.mergedHistory([remoteEntry], [rated]).first?.rating == .up,
                       "Newer feedback wins across devices")
        try test.check(RadioSession.mergedHistory([rated], [remoteEntry]).first?.rating == .up,
                       "Old cloud feedback cannot overwrite newer local feedback")
        let repeatEntry = RadioSession.PlaybackEntry(id: UUID(), track: syncAPI.tracks("one")[0], station: "First", stationToken: "one")
        try test.check(RadioSession.mergedHistory([remoteEntry], [repeatEntry]).count == 2,
                       "Two actual plays of the same song remain distinct")
        let many = (0..<600).map { index in
            RadioSession.PlaybackEntry(id: UUID(), track: syncAPI.tracks("one")[0], station: "First", stationToken: "one", playedAt: Date(timeIntervalSince1970: Double(index)))
        }
        let bounded = RadioSession.mergedHistory(Array(many.prefix(300)), Array(many.suffix(300)))
        try test.check(bounded.count == 500 && bounded.first?.playedAt == Date(timeIntervalSince1970: 100),
                       "Combined history retains the newest 500 entries in chronological order")
        let legacyData = try JSONEncoder().encode(remoteEntry)
        try test.check(try JSONDecoder().decode(RadioSession.PlaybackEntry.self, from: legacyData).updatedAt == nil,
                       "Existing history without feedback timestamps still decodes")
        // Two independent device checkpoints share metadata-only listening state.
        let stationCloud = TestHistorySync()
        let phoneDefaults = UserDefaults(suiteName: suite + ".phone-station")!
        let tabletDefaults = UserDefaults(suiteName: suite + ".tablet-station")!
        defer {
            phoneDefaults.removePersistentDomain(forName: suite + ".phone-station")
            tabletDefaults.removePersistentDomain(forName: suite + ".tablet-station")
        }
        phoneDefaults.set(true, forKey: "syncSongHistoryWithICloud")
        tabletDefaults.set(true, forKey: "syncSongHistoryWithICloud")
        let phoneStore = MemoryPlaybackStateStore()
        let phoneSession = RadioSession(pandora: RadioTestAPI(), playbackStore: phoneStore)
        let phoneAudio = TestAudio()
        let phone = PlayerModel(session: phoneSession, audio: phoneAudio, defaults: phoneDefaults, historySync: stationCloud)
        phoneSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("phone station login", until: { phone.connected })
        phone.selectStation(token: "one")
        try await test.wait("phone station uploaded", until: { stationCloud.stationSelections["handoff"]?.stationToken == "one" && !phone.isSyncingHistory })
        let phoneCheckpoint = phoneStore.accounts["handoff"]!
        let tabletSession = RadioSession(pandora: RadioTestAPI())
        let tablet = PlayerModel(session: tabletSession, audio: TestAudio(), defaults: tabletDefaults, historySync: stationCloud)
        tabletSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("tablet restores phone station", until: { tablet.stationToken == "one" && tablet.isPlaying })
        tablet.selectStation(token: "two")
        try await test.wait("tablet station uploaded", until: { stationCloud.stationSelections["handoff"]?.stationToken == "two" && !tablet.isSyncingHistory })
        let returningAPI = RadioTestAPI()
        let returningSession = RadioSession(pandora: returningAPI, playbackStore: phoneStore)
        let returningAudio = TestAudio()
        let returningPhone = PlayerModel(session: returningSession, audio: returningAudio, defaults: phoneDefaults, historySync: stationCloud)
        returningSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("phone restores tablet station", until: { returningPhone.stationToken == "two" && returningPhone.isPlaying })
        try test.check(returningAPI.playlistCalls == ["two"] && returningAudio.startPositions == [0],
                       "Newer tablet station wins over the phone checkpoint and fetches its own fresh playlist")
        let futurePause = SyncedStationSelection(stationToken: "two", selectedAt: Date().addingTimeInterval(10), shouldAutoplay: false)
        stationCloud.stationSelections["handoff"] = futurePause
        phone.syncHistoryNow()
        try await test.wait("active phone imports latest metadata", until: { !phone.isSyncingHistory })
        try test.check(phone.stationToken == "one" && phone.isPlaying,
                       "Background station sync never interrupts a station already playing")
        let pausedStore = MemoryPlaybackStateStore(); pausedStore.accounts["handoff"] = phoneCheckpoint
        let pausedCloudSession = RadioSession(pandora: RadioTestAPI(), playbackStore: pausedStore)
        let pausedCloudAudio = TestAudio()
        let pausedCloudPhone = PlayerModel(session: pausedCloudSession, audio: pausedCloudAudio, defaults: phoneDefaults, historySync: stationCloud)
        pausedCloudSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("cloud paused station restored", until: { pausedCloudPhone.stationToken == "two" })
        try test.check(!pausedCloudPhone.isPlaying && pausedCloudAudio.started.isEmpty,
                       "A paused cloud station is selected without starting audio")
        let manualCloud = TestHistorySync(); manualCloud.delayStation = true
        let manualCloudSession = RadioSession(pandora: RadioTestAPI())
        let manualCloudPhone = PlayerModel(session: manualCloudSession, audio: TestAudio(), defaults: phoneDefaults, historySync: manualCloud)
        manualCloudSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("delayed station startup", until: { manualCloud.pendingStation != nil })
        manualCloudPhone.selectStation(token: "one")
        let lateStationReply = manualCloud.pendingStation!; manualCloud.pendingStation = nil; manualCloud.delayStation = false
        lateStationReply.resume(returning: futurePause)
        try await test.wait("manual station remains selected", until: { manualCloudPhone.isPlaying && !manualCloudPhone.isSyncingHistory })
        try test.check(manualCloudPhone.stationToken == "one", "A manual selection beats a late cloud startup reply")
        let slowCloud = TestHistorySync(); slowCloud.delayStation = true
        let slowStore = MemoryPlaybackStateStore(); slowStore.accounts["handoff"] = phoneCheckpoint
        let slowSession = RadioSession(pandora: RadioTestAPI(), playbackStore: slowStore)
        let slowPhone = PlayerModel(session: slowSession, audio: TestAudio(), defaults: tabletDefaults,
                                   historySync: slowCloud, startupSyncTimeout: .milliseconds(350))
        slowSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("slow cloud local fallback", until: { slowPhone.isPlaying })
        // A cached cloud choice is allowed as an offline fallback; it must not
        // subsequently be replaced by a late server reply during active playback.
        let fallbackStation = slowPhone.stationToken
        let slowReply = slowCloud.pendingStation!; slowCloud.pendingStation = nil; slowCloud.delayStation = false
        slowReply.resume(returning: futurePause)
        try await test.wait("late slow reply imported", until: { !slowPhone.isSyncingHistory })
        try test.check(slowPhone.stationToken == fallbackStation && slowPhone.isPlaying,
                       "Cloud startup times out and late replies cannot switch the fallback playback")
        let unknownSelection = SyncedStationSelection(stationToken: "deleted", selectedAt: Date().addingTimeInterval(20), shouldAutoplay: true)
        let unknownStore = MemoryPlaybackStateStore(); unknownStore.accounts["handoff"] = phoneCheckpoint
        let unknownSession = RadioSession(pandora: RadioTestAPI(), playbackStore: unknownStore)
        let unknownModel = PlayerModel(session: unknownSession, audio: TestAudio(), defaults: defaults)
        defaults.set(false, forKey: "autoplayLastStation")
        unknownSession.signIn(email: "handoff", password: "fixture")
        try await test.wait("missing station login", until: { unknownModel.connected })
        unknownSession.restoreLastStation(stationToken: unknownSelection.stationToken)
        try test.check(unknownModel.stationToken == "one", "A missing cloud station falls back to the device checkpoint")
        defaults.set(true, forKey: "autoplayLastStation")
        let serializedStation = String(data: try JSONEncoder().encode(futurePause), encoding: .utf8)!
        try test.check(!serializedStation.contains("url") && !serializedStation.contains("password") && !serializedStation.contains("queue"),
                       "Synced station metadata contains no stream URL, queue, or credentials")
        for device in [phone, tablet, returningPhone, pausedCloudPhone, manualCloudPhone, slowPhone] { device.setHistorySyncEnabled(false) }

        print("Passed \(test.count) player adapter checks (fake audio and temporary history files; no network, windows, or Keychain)")
    }
}
