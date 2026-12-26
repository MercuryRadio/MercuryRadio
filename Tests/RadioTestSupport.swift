import Foundation

/// In-memory service fixture. Delayed replies intentionally ignore cancellation so
/// the session's generation checks, rather than cooperative mocks, protect state.
@MainActor
final class RadioTestAPI: PandoraServing {
    var loginEmail: String?
    var accountIdentifier: String? { loginEmail?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
    var logoutCount = 0
    var seedSearches: [String] = []
    var createdSeeds: [String] = []
    var deletedStations: [String] = []
    var renamedStations: [(String, String)] = []
    var mutationFailure: Error?
    var editorDetails: PandoraStationDetails?
    var detailsFailure: Error?
    var detailsRequests: [String] = []
    var delayDetails = false
    var pendingDetails: CheckedContinuation<PandoraStationDetails, Error>?
    var trackTitle: String?
    var trackArtist = "Artist"
    var trackAlbum = "Album"
    var trackRating = 0
    var addedSeeds: [(String, String)] = []
    var removedSeeds: [String] = []
    var removedFeedback: [String] = []
    func stationDetails(token: String) async throws -> PandoraStationDetails {
        detailsRequests.append(token)
        if delayDetails { return try await withCheckedThrowingContinuation { pendingDetails = $0 } }
        if let detailsFailure { throw detailsFailure }
        return editorDetails ?? PandoraStationDetails(station: stationList.first { $0.id == token }!)
    }
    func addStationSeed(token: String, musicToken: String) async throws -> PandoraStationSeed {
        addedSeeds.append((token, musicToken))
        try await prepareMutation()
        return PandoraStationSeed(seedId: "added-seed", artistName: "Added artist", songName: nil)
    }
    func removeStationSeed(id: String) async throws {
        removedSeeds.append(id)
        try await prepareMutation()
    }
    func removeStationFeedback(id: String) async throws {
        removedFeedback.append(id)
        try await prepareMutation()
    }
    var delayMutation = false
    var pendingMutation: CheckedContinuation<Void, Error>?
    func searchStationSeeds(_ query: String) async throws -> [PandoraStationSearchResult] {
        seedSearches.append(query)
        return [.init(musicToken: "artist-one", name: "Artist", artist: nil, kind: .artist)]
    }
    private func prepareMutation() async throws {
        if delayMutation { try await withCheckedThrowingContinuation { pendingMutation = $0 } }
        if let mutationFailure { throw mutationFailure }
    }
    func createStation(musicToken: String) async throws -> PandoraStation {
        createdSeeds.append(musicToken)
        try await prepareMutation()
        return PandoraStation(stationToken: "created", stationName: "New Station")
    }
    var createdTrackTokens: [String] = []
    func createStation(trackToken: String) async throws -> PandoraStation {
        createdTrackTokens.append(trackToken)
        try await prepareMutation()
        return PandoraStation(stationToken: "song-created", stationName: "Song Station")
    }
    func deleteStation(token: String) async throws {
        deletedStations.append(token)
        try await prepareMutation()
    }
    func renameStation(token: String, name: String) async throws {
        renamedStations.append((token, name))
        try await prepareMutation()
    }
    var sleptTracks: [String] = []
    var sleepFailure: Error?
    var sleepReply: CheckedContinuation<Void, Error>?
    var delaySleep = false
    func tiredOfSong(track: String) async throws {
        sleptTracks.append(track)
        if delaySleep { try await withCheckedThrowingContinuation { sleepReply = $0 } }
        if let sleepFailure { throw sleepFailure }
    }
    func genreStations() async throws -> [PandoraGenreCategory] {
        [.init(categoryName: "Jazz", stations: [.init(stationToken: "G1", stationName: "Piano Jazz")])]
    }
    var playlistCalls: [String] = []
    var ratings: [(String, String, Bool)] = []
    var stationList = [PandoraStation(stationToken: "one", stationName: "First"),
                       PandoraStation(stationToken: "two", stationName: "Second")]
    var songMetadata = PandoraSongInfo()
    var songMetadataFailure: Error?
    var songMetadataCalls: [String] = []
    func songInfo(for track: PandoraHistorySong) async throws -> PandoraSongInfo {
        songMetadataCalls.append(track.token)
        if let songMetadataFailure { throw songMetadataFailure }
        return songMetadata
    }
    var history: [String: Date] = [:]
    var historyFailure: Error?
    var delayHistory = false
    var pendingHistory: CheckedContinuation<[String: Date], Error>?
    var stationFailure: Error?
    var playlistFailure: Error?
    var ratingFailure: Error?
    var emptyPlaylist = false
    var trackArtworkURL = URL(string: "https://images.example.com/album.jpg")
    var trackOriginStationToken: String?
    var delayPlaylist = false
    var pendingPlaylist: CheckedContinuation<[PandoraTrack], Error>?
    var delayLogin = false
    var pendingLogin: CheckedContinuation<Void, Error>?
    var delayRating = false
    var pendingRating: CheckedContinuation<Void, Error>?
    var delayStations = false
    var pendingStations: CheckedContinuation<[PandoraStation], Error>?

    func login(email: String, password: String) async throws {
        loginEmail = email
        if delayLogin { try await withCheckedThrowingContinuation { pendingLogin = $0 } }
    }
    func logout() { logoutCount += 1 }
    func stations() async throws -> [PandoraStation] {
        if delayStations { return try await withCheckedThrowingContinuation { pendingStations = $0 } }
        if let stationFailure { throw stationFailure }
        return stationList
    }
    func stationHistory() async throws -> [String: Date] {
        if delayHistory { return try await withCheckedThrowingContinuation { pendingHistory = $0 } }
        if let historyFailure { throw historyFailure }
        return history
    }
    func playlist(station: String) async throws -> [PandoraTrack] {
        playlistCalls.append(station)
        if delayPlaylist { return try await withCheckedThrowingContinuation { pendingPlaylist = $0 } }
        if let playlistFailure { throw playlistFailure }
        return emptyPlaylist ? [] : tracks(station)
    }
    @discardableResult
    func rate(track: String, station: String, positive: Bool) async throws -> String? {
        ratings.append((track, station, positive))
        if delayRating { try await withCheckedThrowingContinuation { pendingRating = $0 } }
        if let ratingFailure { throw ratingFailure }
        return "feedback:\(station):\(track):\(positive)"
    }
    func tracks(_ station: String) -> [PandoraTrack] {
        (1...2).map { index in
            PandoraTrack(token: "\(station)-\(index)", title: trackTitle ?? "Song \(index)", artist: trackArtist, album: trackAlbum,
                         url: URL(string: "https://audio.example.com/\(station)/\(index).m4a")!,
                         artworkURL: trackArtworkURL, rating: trackRating, originStationToken: trackOriginStationToken)
        }
    }
}

@MainActor
final class RadioAssertions {
    private(set) var count = 0
    func check(_ condition: Bool, _ message: String) throws {
        guard condition else { throw NSError(domain: "RadioChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
        count += 1
    }
    func wait(_ message: String, until condition: () -> Bool) async throws {
        for _ in 0..<2000 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        try check(false, "Timed out: \(message)")
    }
}

@MainActor final class MemoryPlaybackHistoryStore: PlaybackHistoryStoring {
    var accounts: [String: [RadioSession.PlaybackEntry]] = [:]
    var failsLoading = false
    var failsSaving = false
    func load(account: String) throws -> [RadioSession.PlaybackEntry] {
        if failsLoading { throw CocoaError(.fileReadCorruptFile) }
        return accounts[account] ?? []
    }
    func save(_ entries: [RadioSession.PlaybackEntry], account: String) throws {
        if failsSaving { throw CocoaError(.fileWriteUnknown) }
        accounts[account] = entries
    }
}

@MainActor final class MemoryPlaybackStateStore: PlaybackStateStoring {
    var accounts: [String: RadioSession.PlaybackResumeState] = [:]
    var failure: Error?
    var writes = 0
    func load(account: String) throws -> RadioSession.PlaybackResumeState? {
        if let failure { throw failure }
        return accounts[account]
    }
    func save(_ state: RadioSession.PlaybackResumeState?, account: String) throws {
        if let failure { throw failure }
        writes += 1
        accounts[account] = state
    }
}
