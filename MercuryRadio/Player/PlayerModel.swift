import Foundation
import Combine
import CryptoKit

/// UI adapter: presents service state and connects platform audio and credential storage.
@MainActor
final class PlayerModel: ObservableObject {
    @Published var title = "Welcome to Mercury Radio"
    @Published var artist = "Sign in to listen to Pandora"
    @Published var isPlaying = false
    @Published var elapsed = 0.0
    @Published var duration = 0.0
    @Published private(set) var volume = 0.5
    @Published var stations: [PandoraStation] = []
    @Published private(set) var stationOrder: StationOrder
    var orderedStations: [PandoraStation] { stationOrder.sorted(visibleStations) }
    func setStationOrder(_ order: StationOrder) {
        stationOrder = order
        defaults.set(order.rawValue, forKey: "stationOrder")
    }

    @Published private(set) var showQuickMix: Bool
    var visibleStations: [PandoraStation] { stations.filter { showQuickMix || !$0.isQuickMix } }

    func setShowQuickMix(_ show: Bool) {
        showQuickMix = show
        defaults.set(show, forKey: "showQuickMix")
    }
    @Published private(set) var playbackHistory: [RadioSession.PlaybackEntry] = []
    @Published private(set) var ratingHistoryID: UUID?
    @Published private(set) var historySyncEnabled: Bool
    @Published private(set) var historySyncStatus = "Off"
    @Published private(set) var isSyncingHistory = false
    private let historySync: any HistorySyncing
    private var historySyncAccount: String?
    private var historySyncGeneration = 0
    private var historySyncRequested = false
    private var historySyncTask: Task<Void, Never>?
    private var historySyncTimer: Task<Void, Never>?
    @Published private(set) var historyStorageError: String?
    @Published private(set) var playbackStorageError: String?
    @Published var station = ""
    @Published var error: String?
    @Published var connected = false
    @Published private(set) var loginFocusRequest = 0
    @Published var isLoggingIn = false
    @Published var isLoading = false
    @Published var isRating = false
    @Published private(set) var historyStatus: RadioSession.HistoryStatus = .idle
    @Published var isRefreshingStations = false
    var disliked: Bool { currentTrack?.rating == -1 }
    @Published var liked = false
    @Published private(set) var artworkURL: URL?
    @Published private(set) var album = ""
    @Published private(set) var stationToken: String?
    var onFeedback: ((PandoraHistorySong, Bool) -> Void)?
    private let session: RadioSession
    private let audio: any AudioPlayback
    private let defaults: UserDefaults
    private(set) var connectionRevision = 0
    private var resumingPlaybackID: UUID?
    var autoplayLastStation: Bool { defaults.object(forKey: "autoplayLastStation") as? Bool ?? true }
    @Published private(set) var currentTrack: PandoraTrack?
    @Published private(set) var currentPlaybackID: UUID?
    private(set) var playbackActionRevision = 0
    var canRate: Bool { connected && currentTrack != nil && !isRating && !isLoading && ratingHistoryID == nil }

    convenience init(pandora: PandoraClient = PandoraClient()) {
        self.init(session: RadioSession(pandora: pandora, historyStore: FilePlaybackHistoryStore(), playbackStore: FilePlaybackStateStore()), audio: AVPlayerPlayback())
    }

    init(session: RadioSession, audio: any AudioPlayback, defaults: UserDefaults = .standard, historySync: any HistorySyncing = CloudHistorySync()) {
        stationOrder = defaults.string(forKey: "stationOrder").flatMap(StationOrder.init(rawValue:)) ?? .recentlyPlayed
        showQuickMix = defaults.object(forKey: "showQuickMix") as? Bool ?? true
        self.historySync = historySync
        historySyncEnabled = defaults.bool(forKey: "syncSongHistoryWithICloud")
        self.session = session; self.audio = audio; self.defaults = defaults
        let saved = defaults.object(forKey: "pandoraVolume") as? Double ?? 0.5
        volume = saved.isFinite ? min(1, max(0, saved)) : 0.5
        let mutedVolume = defaults.double(forKey: "pandoraVolumeBeforeMute")
        volumeBeforeMute = mutedVolume.isFinite && mutedVolume > 0 ? min(1, mutedVolume) : 0.5
        audio.volume = volume
        session.onFeedback = { [weak self] song, positive in self?.onFeedback?(song, positive) }
        session.onChange = { [weak self] state in self?.present(state) }
        session.onEvent = { [weak self] event in
            guard let self else { return }
            switch event {
            case .stopAudio: self.resumingPlaybackID = nil; self.audio.clear()
            case .play(let track):
                self.resumingPlaybackID = self.session.state.resumePosition == nil ? nil : self.session.state.playbackID
                self.audio.start(track.url, at: self.session.state.resumePosition ?? 0)
            case .requestLogin: self.focusLogin()
            case .failure(let error): self.error = error.localizedDescription
            }
        }
        audio.onProgress = { [weak self] elapsed, duration, playing in
            guard let self else { return }
            self.elapsed = elapsed; self.duration = duration; self.isPlaying = playing
            if self.audio.canResume {
                self.session.updatePlaybackProgress(position: elapsed, duration: duration, playing: playing)
                if self.playbackStorageError != self.session.state.playbackStorageError {
                    self.playbackStorageError = self.session.state.playbackStorageError
                }
            }
            if playing && elapsed.isFinite && elapsed > 0 {
                self.resumingPlaybackID = nil
                self.session.recordPlaybackStarted()
            }
        }
        audio.onEnd = { [weak self] in self?.next() }
        audio.onFailure = { [weak self] message in
            guard let self else { return }
            self.isPlaying = false
            if let id = self.resumingPlaybackID, id == self.session.state.playbackID, let token = self.stationToken {
                self.resumingPlaybackID = nil
                // A recently saved URL can still expire before its nominal TTL.
                // Retry this station once with a fresh playlist, not a stale queue.
                self.session.selectStation(token: token)
            } else { self.error = message }
        }
        present(session.state)
    }

    isolated deinit {
        historySyncTask?.cancel()
        historySyncTimer?.cancel()
    }

    private func present(_ state: RadioSession.State) {
        let historyChanged = playbackHistory != state.playbackHistory
        let didConnect = !connected && state.connected
        if connected != state.connected { connectionRevision += 1; connected = state.connected }
        stations = state.stations
        if playbackHistory != state.playbackHistory { playbackHistory = state.playbackHistory }
        ratingHistoryID = state.ratingHistoryID; historyStorageError = state.historyStorageError
        playbackStorageError = state.playbackStorageError
        stationToken = state.stationToken; station = state.station
        isLoggingIn = state.isLoggingIn; isLoading = state.isLoading
        historyStatus = state.historyStatus
        isRating = state.isRating; isRefreshingStations = state.isRefreshingStations
        currentTrack = state.currentTrack; currentPlaybackID = state.playbackID; liked = state.liked
        if !audio.canResume, let position = state.resumePosition {
            elapsed = position; duration = state.resumeDuration ?? 0
        }
        switch state.selection {
        case .welcome: break
        case .signedOut:
            title = "Sign in to Pandora"; artist = "PANDORA"
            artworkURL = nil; album = ""
        case .stations:
            title = state.stations.isEmpty ? "No Pandora stations found" : "Choose a Pandora station"
            artist = "PANDORA"
            artworkURL = nil; album = ""
        case .loading:
            title = "Loading \(state.station)…"; artist = "PANDORA"
            artworkURL = nil; album = ""
        case .track:
            if let track = state.currentTrack {
                title = track.title; artist = track.artist
                artworkURL = track.artworkURL; album = track.album
            }
        }
        updateHistorySync(historyChanged: historyChanged || didConnect)
        if didConnect && autoplayLastStation {
            let revision = connectionRevision
            Task { @MainActor [weak self] in
                guard let self, self.connected, self.connectionRevision == revision, self.autoplayLastStation else { return }
                self.session.restoreLastStation()
            }
        }
    }

    /// This preference stays on this device; opting in never opts in another device.
    func setHistorySyncEnabled(_ enabled: Bool) {
        guard enabled != historySyncEnabled else { return }
        historySyncEnabled = enabled
        defaults.set(enabled, forKey: "syncSongHistoryWithICloud")
        stopHistorySync()
        updateHistorySync(historyChanged: true)
    }

    private func stopHistorySync() {
        historySyncGeneration += 1
        historySyncTask?.cancel(); historySyncTask = nil
        historySyncTimer?.cancel(); historySyncTimer = nil
        historySyncRequested = false; isSyncingHistory = false
    }

    private func updateHistorySync(historyChanged: Bool) {
        let account = session.historyAccountIdentifier
        if historySyncAccount != account {
            stopHistorySync()
            historySyncAccount = account
        }
        guard historySyncEnabled else { historySyncStatus = "Off"; return }
        guard account != nil else { historySyncStatus = "Sign in to Pandora to sync song history."; return }
        if historySyncTimer == nil {
            historySyncTimer = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .seconds(300)) } catch { return }
                    self?.syncHistoryNow()
                }
            }
        }
        if historyChanged { syncHistoryNow() }
    }

    func syncHistoryNow() {
        guard historySyncEnabled, let account = historySyncAccount, connected else { return }
        historySyncRequested = true
        guard historySyncTask == nil else { return }
        let revision = historySyncGeneration
        historySyncTask = Task { @MainActor [weak self] in
            // Coalesce feedback changes and the multiple publications during login.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            guard let self, revision == self.historySyncGeneration else { return }
            self.isSyncingHistory = true
            defer {
                if revision == self.historySyncGeneration {
                    self.historySyncTask = nil; self.isSyncingHistory = false
                }
            }
            repeat {
                self.historySyncRequested = false
                self.historySyncStatus = "Syncing…"
                do {
                    let entries = try await self.historySync.synchronize(account: account, entries: self.playbackHistory)
                    try Task.checkCancellation()
                    guard revision == self.historySyncGeneration, self.historySyncEnabled,
                          self.session.historyAccountIdentifier == account else { return }
                    // Merge into the latest local state, including songs or feedback
                    // recorded while the network request was in flight.
                    self.session.mergePlaybackHistory(entries, account: account)
                    self.historySyncStatus = "Last synced \(Date().formatted(date: .omitted, time: .shortened))"
                } catch is CancellationError { return }
                catch {
                    guard !Task.isCancelled, revision == self.historySyncGeneration else { return }
                    self.historySyncStatus = "Sync unavailable. Your local history is safe. \(CloudHistorySync.recoveryMessage(for: error))"
                    return
                }
            } while self.historySyncRequested && !Task.isCancelled
        }
    }

    var songInfoEntries: [RadioSession.PlaybackEntry] {
        guard let currentTrack, let currentPlaybackID,
              !playbackHistory.contains(where: { $0.id == currentPlaybackID }) else { return playbackHistory }
        let origin = currentTrack.originStationToken ?? stationToken
        let stationName = stations.first(where: { $0.id == origin })?.displayName ?? station
        return playbackHistory + [.init(id: currentPlaybackID, track: currentTrack, station: stationName, stationToken: origin,
                                       rating: liked ? .up : RadioSession.SongRating(rawValue: currentTrack.rating))]
    }
    func songInfo(for track: PandoraTrack) async throws -> PandoraSongInfo {
        try await session.songInfo(for: track)
    }
    func songInfo(for track: PandoraHistorySong) async throws -> PandoraSongInfo {
        try await session.songInfo(for: track)
    }
    func canRateHistoryEntry(_ entry: RadioSession.PlaybackEntry) -> Bool {
        connected && !isRating && ratingHistoryID == nil && entry.stationToken.map { token in
            stations.contains { $0.id == token && !$0.isQuickMix }
        } == true
    }
    func rateHistoryEntry(id: UUID, positive: Bool) async throws { try await session.rateHistoryEntry(id: id, positive: positive) }

    func play() {
        playbackActionRevision += 1
        guard connected else { focusLogin(); return }
        guard !isLoading else { return }
        if audio.canResume && currentTrack != nil { session.setPlaybackIntent(playing: true); audio.play() }
        else { session.resumePlayback() }
    }
    func pause() { playbackActionRevision += 1; session.setPlaybackIntent(playing: false); audio.pause(); session.cancelLoading() }
    func toggle() { isPlaying || isLoading ? pause() : play() }
    func next() { playbackActionRevision += 1; session.next() }
    func tiredOfSong() { session.tiredOfSong() }
    func genreStations() async throws -> [PandoraGenreCategory] { try await session.genreStations() }
    func changeVolume(by step: Double) { setVolume(volume + step) }
    private var volumeBeforeMute = 0.5
    func mute() {
        if volume > 0 { volumeBeforeMute = volume; defaults.set(volume, forKey: "pandoraVolumeBeforeMute") }
        setVolume(0)
    }
    func unmute() { setVolume(volumeBeforeMute > 0 ? volumeBeforeMute : 0.5) }
    func toggleMute() { volume > 0 ? mute() : unmute() }
    func setVolume(_ value: Double) {
        guard value.isFinite else { return }
        volume = min(1, max(0, value)); audio.volume = volume
        defaults.set(volume, forKey: "pandoraVolume")
    }
    func focusLogin() { loginFocusRequest += 1 }
    func signIn(email: String, password: String, remember: Bool) {
        session.signIn(email: email, password: password) { [weak self] in
            do {
                if remember { try PandoraCredentials.save(email: email, password: password) }
                else { try PandoraCredentials.delete() }
            } catch { self?.error = error.localizedDescription }
        }
    }
    func cancelLogin() { session.cancelLogin() }
    func prepareForTermination() {
        stopHistorySync()
        audio.pause()
        session.prepareForTermination()
        // clear() reports a zero clock; save the final position before releasing audio.
        audio.shutdown()
    }
    func signOut() {
        session.signOut()
        do { try PandoraCredentials.delete() } catch { self.error = error.localizedDescription }
    }
    func refreshStations() { session.refreshStations() }
    func searchStationSeeds(_ query: String) async throws -> [PandoraStationSearchResult] { try await session.searchStationSeeds(query) }
    func createStation(musicToken: String) async throws -> PandoraStation { try await session.createStation(musicToken: musicToken) }
    func createStation(trackToken: String) async throws -> PandoraStation { try await session.createStation(trackToken: trackToken) }
    func deleteStation(token: String) async throws { try await session.deleteStation(token: token) }
    func renameStation(token: String, name: String) async throws { try await session.renameStation(token: token, name: name) }
    func stationDetails(token: String) async throws -> PandoraStationDetails { try await session.stationDetails(token: token) }
    func addStationSeed(token: String, musicToken: String) async throws -> PandoraStationSeed { try await session.addStationSeed(token: token, musicToken: musicToken) }
    func removeStationSeed(token: String, id: String) async throws { try await session.removeStationSeed(token: token, id: id) }
    func removeStationFeedback(token: String, id: String) async throws { try await session.removeStationFeedback(token: token, id: id) }
    func selectStation(token: String) { playbackActionRevision += 1; session.selectStation(token: token) }
    func selectStation(_ index: Int) { playbackActionRevision += 1; session.selectStation(index) }
    func rateCurrentTrack(positive: Bool) { session.rateCurrentTrack(positive: positive) }
}

/// Apple filesystem adapter. The shared service receives only PlaybackHistoryStoring.
/// Stream URLs and account credentials are deliberately absent from the archive.
@MainActor
final class FilePlaybackHistoryStore: PlaybackHistoryStoring {
    private nonisolated struct Archive: Codable { let version: Int; let entries: [RadioSession.PlaybackEntry] }
    private let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MercuryRadio/PlaybackHistory", isDirectory: true)
    }
    private func file(account: String) -> URL {
        let key = SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(key + ".json")
    }
    func load(account: String) throws -> [RadioSession.PlaybackEntry] {
        let url = file(account: account)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= 4 * 1024 * 1024 else {
            throw CocoaError(.coderReadCorrupt)
        }
        let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: url))
        guard archive.version == 1 else { throw CocoaError(.coderReadCorrupt) }
        var seen: Set<UUID> = []
        return Array(archive.entries.reversed().filter { seen.insert($0.id).inserted }.prefix(RadioSession.historyLimit).reversed())
    }
    func save(_ entries: [RadioSession.PlaybackEntry], account: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        let data = try JSONEncoder().encode(Archive(version: 1, entries: Array(entries.suffix(RadioSession.historyLimit))))
        let url = file(account: account)
        try data.write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}

/// Private, account-scoped resume cache. Unlike history, this deliberately includes
/// expiring stream URLs so a recent interrupted song can be resumed without a new playlist.
@MainActor
final class FilePlaybackStateStore: PlaybackStateStoring {
    private nonisolated struct Archive: Codable { let version: Int; let state: RadioSession.PlaybackResumeState }
    private let directory: URL
    init(directory: URL? = nil) {
        self.directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MercuryRadio/PlaybackState", isDirectory: true)
    }
    private func file(account: String) -> URL {
        let key = SHA256.hash(data: Data(account.utf8)).map { String(format: "%02x", $0) }.joined()
        return directory.appendingPathComponent(key + ".json")
    }
    func load(account: String) throws -> RadioSession.PlaybackResumeState? {
        let url = file(account: account)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard ((attributes[.size] as? NSNumber)?.intValue ?? Int.max) <= 512 * 1024 else { throw CocoaError(.coderReadCorrupt) }
        let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: url))
        guard archive.version == 1, archive.state.queue.count <= 50 else { throw CocoaError(.coderReadCorrupt) }
        return archive.state
    }
    func save(_ state: RadioSession.PlaybackResumeState?, account: String) throws {
        let url = file(account: account)
        guard let state else {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        try JSONEncoder().encode(Archive(version: 1, state: state)).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
