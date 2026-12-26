import Foundation

@MainActor
protocol PandoraServing: AnyObject {
    var accountIdentifier: String? { get }
    func login(email: String, password: String) async throws
    func logout()
    func stations() async throws -> [PandoraStation]
    func songInfo(for track: PandoraHistorySong) async throws -> PandoraSongInfo
    func stationHistory() async throws -> [String: Date]
    func searchStationSeeds(_ query: String) async throws -> [PandoraStationSearchResult]
    func createStation(musicToken: String) async throws -> PandoraStation
    func createStation(trackToken: String) async throws -> PandoraStation
    func deleteStation(token: String) async throws
    func renameStation(token: String, name: String) async throws
    func stationDetails(token: String) async throws -> PandoraStationDetails
    func addStationSeed(token: String, musicToken: String) async throws -> PandoraStationSeed
    func removeStationSeed(id: String) async throws
    func removeStationFeedback(id: String) async throws
    func playlist(station: String) async throws -> [PandoraTrack]
    @discardableResult func rate(track: String, station: String, positive: Bool) async throws -> String?
    func tiredOfSong(track: String) async throws
    func genreStations() async throws -> [PandoraGenreCategory]
}
extension PandoraClient: PandoraServing {}
extension PandoraServing {
    func createStation(trackToken: String) async throws -> PandoraStation { throw PandoraError.invalidInput("Creating stations from songs is unavailable with this service.") }
    func tiredOfSong(track: String) async throws { throw PandoraError.invalidInput("Song snoozing is unavailable with this service.") }
    func genreStations() async throws -> [PandoraGenreCategory] { throw PandoraError.invalidInput("Genre browsing is unavailable with this service.") }
}

@MainActor protocol PlaybackHistoryStoring {
    func load(account: String) throws -> [RadioSession.PlaybackEntry]
    func save(_ entries: [RadioSession.PlaybackEntry], account: String) throws
}

@MainActor protocol PlaybackStateStoring {
    func load(account: String) throws -> RadioSession.PlaybackResumeState?
    func save(_ state: RadioSession.PlaybackResumeState?, account: String) throws
}

/// Shared Swift service for Apple clients. No UI, audio, or credential storage.
@MainActor
final class RadioSession {
    enum Selection { case welcome, signedOut, stations, loading, track }
    enum HistoryStatus { case idle, loading, available, unavailable }
    nonisolated enum SongRating: Int, Codable, Sendable { case down = -1, none = 0, up = 1 }
    nonisolated struct PlaybackEntry: Identifiable, Equatable, Codable, Sendable {
        let id: UUID
        var track: PandoraHistorySong
        let station: String
        let stationToken: String?
        let playedAt: Date
        var rating: SongRating
        var updatedAt: Date? = nil
        init(id: UUID, track: PandoraTrack, station: String, stationToken: String? = nil, playedAt: Date = Date(), rating: SongRating? = nil) {
            self.id = id; self.track = PandoraHistorySong(track); self.station = station
            self.stationToken = track.originStationToken ?? stationToken; self.playedAt = playedAt
            self.rating = rating ?? SongRating(rawValue: track.rating) ?? .none
        }
    }
    /// Short-lived playback checkpoint, separate from the metadata-only song history.
    nonisolated struct PlaybackResumeState: Codable, Equatable, Sendable {
        var stationToken: String
        var track: PandoraTrack?
        var queue: [PandoraTrack]
        var playbackID: UUID?
        var fetchedAt: Date
        var position: Double
        var duration: Double
        // nil preserves autoplay for checkpoints written before intent was stored.
        var shouldAutoplay: Bool? = nil
    }
    struct State {
        var connected = false
        var isLoggingIn = false
        var isLoading = false
        var isRating = false
        var isRefreshingStations = false
        var historyStatus: HistoryStatus = .idle
        var stations: [PandoraStation] = []
        var stationToken: String?
        var station = ""
        var currentTrack: PandoraTrack?
        var playbackID: UUID?
        var playbackHistory: [PlaybackEntry] = []
        var ratingHistoryID: UUID?
        var historyStorageError: String?
        var playbackStorageError: String?
        var resumePosition: Double?
        var resumeDuration: Double?
        var liked = false
        var selection: Selection = .welcome
        var canRate: Bool { connected && currentTrack != nil && !isRating && !isLoading && ratingHistoryID == nil }
    }
    enum Event { case stopAudio, play(PandoraTrack), requestLogin, failure(Error) }
    private(set) var state = State()
    var onFeedback: ((PandoraHistorySong, Bool) -> Void)?
    var onChange: ((State) -> Void)?
    var onEvent: ((Event) -> Void)?
    private let pandora: any PandoraServing
    private let now: () -> Date
    private let historyNow: () -> Date
    private var recentStationPlays: [String: Date] = [:]
    private var historyGeneration = 0
    private var historyTask: Task<Void, Never>?
    private var generation = 0
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var queue: [PandoraTrack] = []
    private var fetchedAt = Date.distantPast
    private var recordedPlaybackID: UUID?
    private var accountGeneration = 0
    private var stationRevision = 0
    static let historyLimit = 500
    private let historyStore: (any PlaybackHistoryStoring)?
    private var historyAccount: String?
    private let playbackStore: (any PlaybackStateStoring)?
    private var pendingResume: PlaybackResumeState?
    private var fetchedAtDate = Date.distantPast
    private var currentTrackCanResume = false
    private var playbackPosition = 0.0
    private var playbackDuration = 0.0
    private var lastCheckpoint = Date.distantPast
    private var lastProgressWasPlaying = false
    private var playbackShouldAutoplay = true

    init(pandora: any PandoraServing = PandoraClient(), now: @escaping () -> Date = { Date(timeIntervalSince1970: ProcessInfo.processInfo.systemUptime) }, historyNow: @escaping () -> Date = { Date() }, historyStore: (any PlaybackHistoryStoring)? = nil, playbackStore: (any PlaybackStateStoring)? = nil) {
        self.pandora = pandora; self.now = now; self.historyNow = historyNow; self.historyStore = historyStore
        self.playbackStore = playbackStore
    }
    private func publish() { onChange?(state) }
    private func cancel() {
        generation += 1
        tasks.values.forEach { $0.cancel() }; tasks.removeAll()
        state.isLoading = false; state.isRating = false; state.isRefreshingStations = false
    }
    private func perform(_ operation: @escaping @MainActor () async throws -> Void,
                         failed: (@MainActor (Error) -> Void)? = nil) {
        let id = UUID(), attempt = generation
        tasks[id] = Task { [weak self] in
            guard let self else { return }
            defer { self.tasks[id] = nil }
            do { try await operation() }
            catch {
                guard !Task.isCancelled, self.generation == attempt else { return }
                if let failed { failed(error) } else { self.failure(error) }
            }
        }
    }
    func signIn(email: String, password: String, authenticated: @escaping () -> Void = {}) {
        guard !state.isLoggingIn else { return }
        accountGeneration += 1
        pendingResume = nil
        cancelHistory(); cancel(); onEvent?(.stopAudio)
        state.isLoggingIn = true; publish()
        let attempt = generation
        perform({ [self] in
            try await pandora.login(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            guard !Task.isCancelled, generation == attempt else { return }
            let stations = try await pandora.stations()
            guard !Task.isCancelled, generation == attempt else { return }
            authenticated()
            recentStationPlays.removeAll()
            state = State(); state.connected = true; state.stations = stations; state.selection = .stations
            historyAccount = pandora.accountIdentifier
            if let historyAccount, let historyStore {
                do { state.playbackHistory = Array(try historyStore.load(account: historyAccount).suffix(Self.historyLimit)) }
                catch { state.historyStorageError = "Saved song history couldn’t be loaded." }
            }
            if let historyAccount, let playbackStore {
                do { pendingResume = try playbackStore.load(account: historyAccount) }
                catch { state.playbackStorageError = "Saved playback couldn’t be restored." }
            }
            queue.removeAll(); publish(); refreshHistory()
        }, failed: { [self] error in
            pandora.logout(); state.connected = false; state.isLoggingIn = false
            publish(); onEvent?(.failure(error))
        })
    }
    func cancelLogin() {
        guard state.isLoggingIn else { return }
        accountGeneration += 1
        cancelHistory(); cancel(); pandora.logout(); state.connected = false; state.isLoggingIn = false; publish()
    }
    func signOut(forgetPlayback: Bool = true) {
        if forgetPlayback, let historyAccount { try? playbackStore?.save(nil, account: historyAccount) }
        pendingResume = nil
        accountGeneration += 1
        cancelHistory(); cancel(); pandora.logout(); queue.removeAll()
        recentStationPlays.removeAll()
        historyAccount = nil
        state = State(); state.selection = .signedOut
        publish(); onEvent?(.stopAudio)
    }
    func cancelLoading() {
        guard state.isLoading else { return }
        cancel(); publish()
    }
    func refreshStations() {
        guard state.connected, !state.isRefreshingStations else { return }
        state.isRefreshingStations = true; publish()
        let attempt = generation
        let revision = stationRevision
        perform { [self] in
            let stations = try await pandora.stations()
            guard !Task.isCancelled, generation == attempt else { return }
            guard revision == stationRevision else { state.isRefreshingStations = false; publish(); return }
            let previousHistory = Dictionary(uniqueKeysWithValues: state.stations.compactMap { station in
                station.lastPlayedAt.map { (station.stationToken, $0) }
            })
            state.stations = stations.map { station in
                var updated = station
                updated.lastPlayedAt = [station.lastPlayedAt, previousHistory[station.stationToken], recentStationPlays[station.stationToken]].compactMap { $0 }.max()
                return updated
            }
            state.isRefreshingStations = false; publish(); refreshHistory()
        }
    }
    private func stationRequest<T>(_ operation: () async throws -> T) async throws -> T {
        guard state.connected else { throw PandoraError.signedOut }
        let account = accountGeneration
        do {
            let result = try await operation()
            guard !Task.isCancelled, accountGeneration == account, state.connected else { throw CancellationError() }
            return result
        } catch {
            guard accountGeneration == account, !Task.isCancelled else { throw CancellationError() }
            if (error as? PandoraError)?.requiresLogin == true { signOut(); onEvent?(.requestLogin) }
            throw error
        }
    }
    func searchStationSeeds(_ query: String) async throws -> [PandoraStationSearchResult] {
        try await stationRequest { try await pandora.searchStationSeeds(query) }
    }
    func createStation(musicToken: String) async throws -> PandoraStation {
        guard state.connected else { throw PandoraError.signedOut }
        let station = try await stationRequest { try await pandora.createStation(musicToken: musicToken) }
        return try await completeCreatedStation(station)
    }
    func createStation(trackToken: String) async throws -> PandoraStation {
        let station = try await stationRequest { try await pandora.createStation(trackToken: trackToken) }
        return try await completeCreatedStation(station)
    }
    private func completeCreatedStation(_ result: PandoraStation) async throws -> PandoraStation {
        let station = insertCreatedStation(result)
        guard station.artworkURL == nil else { return station }
        let account = accountGeneration
        // Creation returns only basic station fields. Fetch the art-enabled list,
        // but merge only this station so concurrent edits are never overwritten.
        let refreshed = try? await stationRequest { try await pandora.stations() }
        guard !Task.isCancelled, accountGeneration == account, state.connected,
              let index = state.stations.firstIndex(where: { $0.id == station.id }) else { throw CancellationError() }
        if let url = refreshed?.first(where: { $0.id == station.id })?.artworkURL {
            state.stations[index] = state.stations[index].withArtwork(url)
            publish()
        }
        // Artwork failure must not turn a successful creation into an error.
        return state.stations[index]
    }
    private func insertCreatedStation(_ result: PandoraStation) -> PandoraStation {
        var station = result
        if station.artworkURL == nil, let url = state.stations.first(where: { $0.id == station.id })?.artworkURL {
            station = station.withArtwork(url)
        }
        station.lastPlayedAt = [station.lastPlayedAt, state.stations.first(where: { $0.id == station.id })?.lastPlayedAt,
                                recentStationPlays[station.id]].compactMap { $0 }.max()
        stationRevision += 1
        state.stations.removeAll { $0.id == station.id }
        state.stations.append(station)
        if state.stationToken == station.id { state.station = station.displayName }
        publish()
        return station
    }
    func deleteStation(token: String) async throws {
        guard state.connected else { throw PandoraError.signedOut }
        guard let station = state.stations.first(where: { $0.id == token }), !station.isQuickMix else {
            throw PandoraError.invalidInput("This station cannot be removed.")
        }
        try await stationRequest { try await pandora.deleteStation(token: token) }
        stationRevision += 1
        state.stations.removeAll { $0.id == token }
        recentStationPlays[token] = nil
        if pendingResume?.stationToken == token {
            pendingResume = nil
            if let historyAccount { try? playbackStore?.save(nil, account: historyAccount) }
        }
        if state.stationToken == token {
            cancel(); queue.removeAll(); onEvent?(.stopAudio)
            state.stationToken = nil; state.station = ""; state.currentTrack = nil; state.playbackID = nil
            state.liked = false; state.selection = .stations
            if let historyAccount { try? playbackStore?.save(nil, account: historyAccount) }
        }
        publish()
    }
    func renameStation(token: String, name: String) async throws {
        guard state.connected else { throw PandoraError.signedOut }
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw PandoraError.invalidInput("Enter a station name.") }
        guard let station = state.stations.first(where: { $0.id == token }), !station.isQuickMix, station.allowsRename else {
            throw PandoraError.invalidInput("This station cannot be renamed.")
        }
        try await stationRequest { try await pandora.renameStation(token: token, name: name) }
        stationRevision += 1
        if let index = state.stations.firstIndex(where: { $0.id == token }) {
            state.stations[index] = state.stations[index].renamed(to: name)
        }
        if state.stationToken == token { state.station = name }
        publish()
    }
    private func editableStation(_ token: String) throws -> PandoraStation {
        guard state.connected else { throw PandoraError.signedOut }
        guard let station = state.stations.first(where: { $0.id == token }), !station.isQuickMix else {
            throw PandoraError.invalidInput("This station cannot be edited.")
        }
        return station
    }
    func stationDetails(token: String) async throws -> PandoraStationDetails {
        _ = try editableStation(token)
        let details = try await stationRequest { try await pandora.stationDetails(token: token) }
        guard details.station.id == token else { throw PandoraError.malformed }
        return details
    }
    func addStationSeed(token: String, musicToken: String) async throws -> PandoraStationSeed {
        guard try editableStation(token).allowsAddMusic else { throw PandoraError.invalidInput("Pandora does not allow changing this station's variety.") }
        guard !musicToken.isEmpty else { throw PandoraError.invalidInput("Select an artist or song.") }
        return try await stationRequest { try await pandora.addStationSeed(token: token, musicToken: musicToken) }
    }
    func removeStationSeed(token: String, id: String) async throws {
        guard try editableStation(token).allowsAddMusic else { throw PandoraError.invalidInput("Pandora does not allow changing this station's variety.") }
        guard !id.isEmpty else { throw PandoraError.malformed }
        try await stationRequest { try await pandora.removeStationSeed(id: id) }
    }
    func removeStationFeedback(token: String, id: String) async throws {
        _ = try editableStation(token)
        guard !id.isEmpty else { throw PandoraError.malformed }
        try await stationRequest { try await pandora.removeStationFeedback(id: id) }
    }
    private func cancelHistory() {
        historyGeneration += 1
        historyTask?.cancel(); historyTask = nil
    }
    private func refreshHistory() {
        cancelHistory()
        guard state.connected else { return }
        let attempt = historyGeneration
        state.historyStatus = .loading; publish()
        historyTask = Task { [weak self] in
            guard let self else { return }
            defer { if historyGeneration == attempt { historyTask = nil } }
            do {
                let history = try await pandora.stationHistory()
                guard !Task.isCancelled, historyGeneration == attempt, state.connected else { return }
                state.stations = state.stations.map { station in
                    var updated = station
                    // Pandora can return history from before the latest station
                    // switch. Keep this session's choices until it catches up.
                    updated.lastPlayedAt = [history[station.stationToken], recentStationPlays[station.stationToken]].compactMap { $0 }.max()
                    return updated
                }
                state.historyStatus = .available
            } catch {
                guard !Task.isCancelled, historyGeneration == attempt, state.connected else { return }
                // Ancillary metadata never interrupts music, expires the legacy
                // login, or raises a playback error dialog.
                state.historyStatus = .unavailable
            }
            publish()
        }
    }
    func selectStation(token: String) {
        guard let index = state.stations.firstIndex(where: { $0.stationToken == token }) else { return }
        selectStation(index)
    }
    func selectStation(_ index: Int) { selectStation(index, autoplay: true) }
    private func selectStation(_ index: Int, autoplay: Bool) {
        guard state.connected, state.stations.indices.contains(index) else { return }
        let resume = pendingResume
        pendingResume = nil
        cancel(); onEvent?(.stopAudio); queue.removeAll()
        let station = state.stations[index]
        let selectedAt = historyNow()
        playbackShouldAutoplay = autoplay
        if autoplay {
            recentStationPlays[station.stationToken] = selectedAt
            state.stations[index].lastPlayedAt = selectedAt
        }
        state.currentTrack = nil; state.playbackID = nil; state.liked = false
        currentTrackCanResume = false
        state.stationToken = station.stationToken; state.station = station.displayName; state.selection = .loading
        playbackPosition = 0; playbackDuration = 0; state.resumePosition = nil; state.resumeDuration = nil
        if let resume, resume.stationToken == station.id, let track = resume.track,
           let id = resume.playbackID, resume.queue.count <= 50,
           resume.position.isFinite, resume.position >= 0, resume.duration.isFinite, resume.duration >= 0,
           resume.duration == 0 || resume.position < resume.duration - 1,
           historyNow().timeIntervalSince(resume.fetchedAt) >= 0,
           historyNow().timeIntervalSince(resume.fetchedAt) < 900,
           track.rating != -1, Self.isPlaybackURL(track.url), resume.queue.allSatisfy({ Self.isPlaybackURL($0.url) }) {
            currentTrackCanResume = true
            queue = resume.queue
            fetchedAtDate = resume.fetchedAt
            fetchedAt = now().addingTimeInterval(-historyNow().timeIntervalSince(resume.fetchedAt))
            playbackPosition = resume.position; playbackDuration = resume.duration
            state.currentTrack = track; state.playbackID = id; state.resumePosition = resume.position; state.resumeDuration = resume.duration
            recordedPlaybackID = state.playbackHistory.contains(where: { $0.id == id }) ? id : nil
            state.selection = .track; state.liked = track.rating == 1
            publish()
            if autoplay { onEvent?(.play(track)) }
            refreshHistory()
        } else if autoplay { next() }
        else {
            // Keep the station ready without requesting a playlist or starting audio.
            state.selection = .stations
            savePlaybackState(); publish()
        }
    }
    func next() {
        guard state.connected else { onEvent?(.requestLogin); return }
        guard !state.isLoading else { return }
        guard let token = state.stationToken else {
            if !state.stations.isEmpty { selectStation(0) }
            return
        }
        playbackShouldAutoplay = true
        currentTrackCanResume = false
        cancel(); onEvent?(.stopAudio); state.isLoading = true
        state.resumePosition = nil; state.resumeDuration = nil; playbackPosition = 0; playbackDuration = 0
        savePlaybackState()
        if now().timeIntervalSince(fetchedAt) > 900 { queue.removeAll() }
        guard queue.isEmpty else { advance(); return }
        publish()
        let attempt = generation
        perform { [self] in
            let tracks = try await pandora.playlist(station: token)
            guard !Task.isCancelled, generation == attempt else { return }
            guard !tracks.isEmpty else { throw PandoraError.noTracks }
            queue = tracks; fetchedAt = now(); fetchedAtDate = historyNow(); advance()
        }
    }
    private func advance() {
        guard !queue.isEmpty else { return }
        let changedStation = state.currentTrack == nil
        let track = queue.removeFirst()
        state.playbackID = UUID()
        currentTrackCanResume = true
        playbackPosition = 0; playbackDuration = 0; state.resumePosition = nil; state.resumeDuration = nil
        state.currentTrack = track; state.selection = .track; state.liked = track.rating == 1; state.isLoading = false
        savePlaybackState()
        publish(); onEvent?(.play(track))
        if changedStation { refreshHistory() }
    }
    /// Called after authentication; disabled autoplay leaves this pending for a manual selection.
    func restoreLastStation(stationToken: String? = nil, shouldAutoplay: Bool = true) {
        guard state.connected, state.stationToken == nil else { return }
        if let stationToken, let index = state.stations.firstIndex(where: { $0.stationToken == stationToken }) {
            // A different station must fetch its own fresh stream, never replay
            // a song or queue cached on another device.
            selectStation(index, autoplay: shouldAutoplay)
        } else if let resume = pendingResume,
                  let index = state.stations.firstIndex(where: { $0.stationToken == resume.stationToken }) {
            selectStation(index, autoplay: resume.shouldAutoplay != false)
        }
    }
    /// Explicit user intent is independent of buffering or the pause used at shutdown.
    func setPlaybackIntent(playing: Bool) {
        guard state.connected, state.stationToken != nil else { return }
        playbackShouldAutoplay = playing
        savePlaybackState()
    }
    /// Start a restored, paused item only after the user presses Play.
    func resumePlayback() {
        guard state.connected, !state.isLoading else { return }
        playbackShouldAutoplay = true
        if currentTrackCanResume, let track = state.currentTrack,
           historyNow().timeIntervalSince(fetchedAtDate) >= 0,
           historyNow().timeIntervalSince(fetchedAtDate) < 900 {
            savePlaybackState()
            onEvent?(.play(track))
        } else { next() }
    }
    private static func isPlaybackURL(_ url: URL) -> Bool {
        ["https", "http"].contains(url.scheme?.lowercased() ?? "") && url.host != nil
    }
    func updatePlaybackProgress(position: Double, duration: Double, playing: Bool) {
        guard state.connected, !state.isLoading, currentTrackCanResume, state.currentTrack != nil,
              position.isFinite, position >= 0, duration.isFinite, duration >= 0 else { return }
        let changed = playbackPosition != position || playbackDuration != duration
        let wasPlaying = lastProgressWasPlaying
        playbackPosition = position; playbackDuration = duration; lastProgressWasPlaying = playing
        // Save a pause once, rather than on each paused half-second callback.
        if (!playing && (wasPlaying || changed)) || (playing && historyNow().timeIntervalSince(lastCheckpoint) >= 5) {
            savePlaybackState()
        }
    }
    /// Freeze a checkpoint and invalidate outstanding reads/writes before releasing audio.
    func prepareForTermination() {
        savePlaybackState()
        accountGeneration += 1
        cancelHistory(); cancel()
        state.ratingHistoryID = nil
    }
    func savePlaybackState() {
        guard state.connected, let historyAccount, let playbackStore, let token = state.stationToken else { return }
        var track = state.isLoading || !currentTrackCanResume ? nil : state.currentTrack
        if state.liked { track?.rating = 1 }
        let checkpoint = PlaybackResumeState(stationToken: token, track: track,
            queue: track == nil ? [] : Array(queue.prefix(50)), playbackID: state.playbackID,
            fetchedAt: fetchedAtDate, position: playbackPosition, duration: playbackDuration, shouldAutoplay: playbackShouldAutoplay)
        do {
            try playbackStore.save(checkpoint, account: historyAccount)
            lastCheckpoint = historyNow(); state.playbackStorageError = nil
        } catch { state.playbackStorageError = "Playback position couldn’t be saved." }
    }

    /// Called by an audio adapter after the current item starts advancing.
    /// A playback occurrence, rather than a track token, distinguishes repeats
    /// from pause/resume and repeated progress notifications.
    func recordPlaybackStarted() {
        guard state.connected, !state.isLoading, let track = state.currentTrack,
              let id = state.playbackID, recordedPlaybackID != id else { return }
        recordedPlaybackID = id
        let origin = track.originStationToken ?? state.stationToken
        let stationName = state.stations.first(where: { $0.id == origin })?.displayName ?? state.station
        state.playbackHistory.append(PlaybackEntry(id: id, track: track, station: stationName, stationToken: origin,
                                                  playedAt: historyNow(), rating: state.liked ? .up : SongRating(rawValue: track.rating)))
        state.playbackHistory = Array(state.playbackHistory.suffix(Self.historyLimit))
        saveHistory()
        publish()
    }
    func songInfo(for track: PandoraTrack) async throws -> PandoraSongInfo {
        try await songInfo(for: PandoraHistorySong(track))
    }
    func songInfo(for track: PandoraHistorySong) async throws -> PandoraSongInfo {
        guard state.connected else { throw PandoraError.signedOut }
        return try await pandora.songInfo(for: track)
    }
    /// Repeating a selected thumb deletes that feedback; it never submits the opposite thumb.
    private func changeRating(song: PandoraHistorySong, station: String, previous: SongRating, positive: Bool)
        async throws -> (rating: SongRating, feedbackID: String?) {
        let selected: SongRating = positive ? .up : .down
        if previous != selected {
            let id = try await stationRequest { try await pandora.rate(track: song.token, station: station, positive: positive) }
            return (selected, id)
        }
        var feedbackID = song.feedbackID
        if feedbackID == nil {
            // Older archives and playlist-provided ratings have no feedback receipt.
            // Match both artist and title, rejecting ambiguous matches rather than deleting another song.
            let details = try await stationRequest { try await pandora.stationDetails(token: station) }
            guard details.station.id == station else { throw PandoraError.malformed }
            let entries = positive ? details.thumbsUp : details.thumbsDown
            func same(_ a: String, _ b: String) -> Bool {
                let a = a.trimmingCharacters(in: .whitespacesAndNewlines)
                let b = b.trimmingCharacters(in: .whitespacesAndNewlines)
                return !a.isEmpty && !b.isEmpty && a.caseInsensitiveCompare(b) == .orderedSame
            }
            let matches = entries.filter { same($0.artistName, song.artist) && same($0.songName, song.title) }
            guard matches.count == 1 else {
                throw PandoraError.invalidInput("This song’s saved thumb could not be identified uniquely. Refresh the station’s feedback in Edit Station and try again.")
            }
            feedbackID = matches[0].feedbackId
        }
        guard let feedbackID, !feedbackID.isEmpty else { throw PandoraError.malformed }
        // stationRequest rejects an account change or cancellation before a lookup can lead to a delete.
        try await stationRequest { try await pandora.removeStationFeedback(id: feedbackID) }
        return (.none, nil)
    }
    func rateCurrentTrack(positive: Bool) {
        guard state.canRate, let track = state.currentTrack, let station = track.originStationToken ?? state.stationToken else { return }
        state.isRating = true; publish()
        let attempt = generation
        let previous = SongRating(rawValue: track.rating) ?? .none
        perform { [self] in
            let change = try await changeRating(song: PandoraHistorySong(track), station: station, previous: previous, positive: positive)
            guard !Task.isCancelled, generation == attempt else { return }
            state.isRating = false; state.liked = change.rating == .up
            state.currentTrack?.rating = change.rating.rawValue
            state.currentTrack?.feedbackID = change.feedbackID
            onFeedback?(PandoraHistorySong(track), change.rating == .up)
            updateHistoryRating(track: track.token, station: station, rating: change.rating, feedbackID: change.feedbackID)
            savePlaybackState(); publish()
            if change.rating == .down { queue.removeAll(); next() }
        }
    }
    func tiredOfSong() {
        guard state.canRate, let track = state.currentTrack else { return }
        let attempt = generation
        state.isRating = true; publish()
        perform { [self] in
            try await pandora.tiredOfSong(track: track.token)
            guard !Task.isCancelled, generation == attempt else { return }
            state.isRating = false
            queue.removeAll()
            next()
        }
    }
    func genreStations() async throws -> [PandoraGenreCategory] {
        try await stationRequest { try await pandora.genreStations() }
    }
    var historyAccountIdentifier: String? { state.connected ? historyAccount : nil }

    /// Merge playback occurrences, preserving repeated plays of the same song.
    /// Old archives have no updatedAt; their playback date is the initial version.
    static func mergedHistory(_ local: [PlaybackEntry], _ remote: [PlaybackEntry]) -> [PlaybackEntry] {
        var entries: [UUID: PlaybackEntry] = [:]
        for entry in local + remote {
            if let previous = entries[entry.id] {
                let previousDate = previous.updatedAt ?? previous.playedAt
                let incomingDate = entry.updatedAt ?? entry.playedAt
                guard incomingDate > previousDate ||
                    (incomingDate == previousDate && entry.rating.rawValue > previous.rating.rawValue) else { continue }
            }
            entries[entry.id] = entry
        }
        return Array(entries.values.sorted {
            $0.playedAt == $1.playedAt ? $0.id.uuidString < $1.id.uuidString : $0.playedAt < $1.playedAt
        }.suffix(historyLimit))
    }

    func mergePlaybackHistory(_ entries: [PlaybackEntry], account: String) {
        guard historyAccountIdentifier == account else { return }
        let merged = Self.mergedHistory(state.playbackHistory, entries)
        guard merged != state.playbackHistory else { return }
        state.playbackHistory = merged
        saveHistory(); publish()
    }

    private func saveHistory() {
        guard let historyAccount, let historyStore else { return }
        do { try historyStore.save(state.playbackHistory, account: historyAccount); state.historyStorageError = nil }
        catch { state.historyStorageError = "Song history couldn’t be saved." }
    }
    private func updateHistoryRating(track: String, station: String, rating: SongRating, feedbackID: String?) {
        for index in state.playbackHistory.indices where state.playbackHistory[index].track.token == track && state.playbackHistory[index].stationToken == station {
            state.playbackHistory[index].rating = rating
            state.playbackHistory[index].updatedAt = historyNow()
            state.playbackHistory[index].track.feedbackID = feedbackID
        }
        saveHistory(); publish()
    }
    func rateHistoryEntry(id: UUID, positive: Bool) async throws {
        guard state.connected else { throw PandoraError.signedOut }
        guard !state.isRating, state.ratingHistoryID == nil else { throw PandoraError.invalidInput("A rating is already being saved.") }
        let entry: PlaybackEntry
        if let previous = state.playbackHistory.first(where: { $0.id == id }) { entry = previous }
        else if state.playbackID == id, let track = state.currentTrack, !state.isLoading {
            entry = PlaybackEntry(id: id, track: track, station: state.station, stationToken: state.stationToken)
        } else { throw PandoraError.invalidInput("This song is no longer in your history.") }
        guard let station = entry.stationToken, state.stations.contains(where: { $0.id == station && !$0.isQuickMix }) else {
            throw PandoraError.invalidInput("This song’s station is no longer available for feedback.")
        }
        let account = accountGeneration
        state.ratingHistoryID = id; publish()
        defer { if accountGeneration == account { state.ratingHistoryID = nil; publish() } }
        let change = try await changeRating(song: entry.track, station: station, previous: entry.rating, positive: positive)
        onFeedback?(entry.track, change.rating == .up)
        updateHistoryRating(track: entry.track.token, station: station, rating: change.rating, feedbackID: change.feedbackID)
        if state.playbackID == id {
            state.liked = change.rating == .up
            state.currentTrack?.rating = change.rating.rawValue
            state.currentTrack?.feedbackID = change.feedbackID
            savePlaybackState(); publish()
            if change.rating == .down { queue.removeAll(); next() }
        }
    }
    private func failure(_ error: Error) {
        state.isLoading = false; state.isRating = false; state.isRefreshingStations = false
        if (error as? PandoraError)?.requiresLogin == true {
            signOut(forgetPlayback: false); onEvent?(.requestLogin)
        } else { publish() }
        onEvent?(.failure(error))
    }
}
