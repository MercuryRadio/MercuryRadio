import Foundation
import CommonCrypto

// Protocol fields adapted from Hermes (MIT); see Resources/Hermes-LICENSE.txt.
nonisolated struct PandoraStation: Decodable, Identifiable, Sendable, Equatable {
    let stationToken: String
    let stationName: String
    let addedAt: Date?
    let artworkURL: URL?
    let isQuickMix: Bool
    let allowsRename: Bool
    let allowsAddMusic: Bool
    var lastPlayedAt: Date? = nil
    var id: String { stationToken }
    var displayName: String { isQuickMix ? "QuickMix (Shuffle Stations)" : stationName }
    func withArtwork(_ url: URL) -> Self {
        Self(stationToken: stationToken, stationName: stationName, addedAt: addedAt, lastPlayedAt: lastPlayedAt,
             artworkURL: url, isQuickMix: isQuickMix, allowsRename: allowsRename, allowsAddMusic: allowsAddMusic)
    }
    func renamed(to name: String) -> Self {
        Self(stationToken: stationToken, stationName: name, addedAt: addedAt, lastPlayedAt: lastPlayedAt,
             artworkURL: artworkURL, isQuickMix: isQuickMix, allowsRename: allowsRename, allowsAddMusic: allowsAddMusic)
    }
    init(stationToken: String, stationName: String, addedAt: Date? = nil, lastPlayedAt: Date? = nil, artworkURL: URL? = nil, isQuickMix: Bool = false, allowsRename: Bool = true, allowsAddMusic: Bool = true) {
        self.stationToken = stationToken; self.stationName = stationName; self.addedAt = addedAt; self.lastPlayedAt = lastPlayedAt; self.artworkURL = artworkURL
        self.isQuickMix = isQuickMix; self.allowsRename = allowsRename
        self.allowsAddMusic = allowsAddMusic
    }
    private enum CodingKeys: String, CodingKey { case stationToken, stationName, dateCreated, artUrl, isQuickMix, allowRename, allowAddMusic }
    private struct Created: Decodable {
        let time: Double?
        private enum CodingKeys: String, CodingKey { case time }
        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            time = (try? values.decode(Double.self, forKey: .time))
                ?? (try? values.decode(String.self, forKey: .time)).flatMap(Double.init)
        }
    }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        stationToken = try values.decode(String.self, forKey: .stationToken)
        stationName = try values.decode(String.self, forKey: .stationName)
        isQuickMix = (try? values.decode(Bool.self, forKey: .isQuickMix)) ?? false
        allowsRename = (try? values.decode(Bool.self, forKey: .allowRename)) ?? true
        allowsAddMusic = (try? values.decode(Bool.self, forKey: .allowAddMusic)) ?? true
        artworkURL = (try? values.decode(String.self, forKey: .artUrl)).flatMap(PandoraClient.streamURL)
        let time = (try? values.decode(Created.self, forKey: .dateCreated))?.time
        if let time, time.isFinite, time > 0 {
            addedAt = Date(timeIntervalSince1970: time > 100_000_000_000 ? time / 1000 : time)
        } else { addedAt = nil }
    }
}

nonisolated struct PandoraStationSearchResult: Identifiable, Sendable, Equatable {
    enum Kind: String, Sendable { case artist = "Artist", song = "Song", genre = "Genre" }
    let musicToken: String
    let name: String
    let artist: String?
    let kind: Kind
    var id: String { musicToken }
}

nonisolated enum PandoraAudioQuality: String, CaseIterable, Identifiable {
    case high, medium, low
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var keys: [String] {
        switch self {
        case .high: ["highQuality", "mediumQuality", "lowQuality"]
        case .medium: ["mediumQuality", "lowQuality", "highQuality"]
        case .low: ["lowQuality", "mediumQuality", "highQuality"]
        }
    }
}

nonisolated struct PandoraGenreCategory: Decodable, Identifiable, Sendable {
    struct Station: Decodable, Identifiable, Sendable {
        let stationToken: String
        let stationName: String
        var id: String { stationToken }
    }
    let categoryName: String
    let stations: [Station]
    var id: String { categoryName }
    /// A genre station can appear in several categories. Its seed token, rather
    /// than its display name or category, identifies one selectable result.
    static func search(_ categories: [Self], query: String) -> [PandoraStationSearchResult] {
        var order: [String] = []
        var names: [String: String] = [:]
        var memberships: [String: [String]] = [:]
        for category in categories {
            for station in category.stations where !station.stationToken.isEmpty {
                let token = station.stationToken
                if names[token] == nil {
                    order.append(token)
                    names[token] = station.stationName
                }
                if !(memberships[token] ?? []).contains(category.categoryName) {
                    memberships[token, default: []].append(category.categoryName)
                }
            }
        }
        let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return order.compactMap { token in
            let name = names[token]!
            let categories = memberships[token] ?? []
            guard search.isEmpty || name.localizedCaseInsensitiveContains(search)
                    || categories.contains(where: { $0.localizedCaseInsensitiveContains(search) }) else { return nil }
            return PandoraStationSearchResult(musicToken: token, name: name,
                artist: categories.joined(separator: " · "), kind: .genre)
        }
    }
}

nonisolated struct PandoraStationSeed: Decodable, Identifiable, Sendable, Equatable {
    let seedId: String
    let artistName: String
    let songName: String?
    var id: String { seedId }
    var name: String { songName ?? artistName }
    var kind: PandoraStationSearchResult.Kind { songName == nil ? .artist : .song }
}

nonisolated struct PandoraStationFeedback: Decodable, Identifiable, Sendable, Equatable {
    let feedbackId: String
    let artistName: String
    let songName: String
    var id: String { feedbackId }
}

nonisolated struct PandoraStationDetails: Decodable, Sendable, Equatable {
    var station: PandoraStation
    var seeds: [PandoraStationSeed]
    var thumbsUp: [PandoraStationFeedback]
    var thumbsDown: [PandoraStationFeedback]
    let genres: [String]
    init(station: PandoraStation, seeds: [PandoraStationSeed] = [], thumbsUp: [PandoraStationFeedback] = [], thumbsDown: [PandoraStationFeedback] = [], genres: [String] = []) {
        self.station = station; self.seeds = seeds; self.thumbsUp = thumbsUp; self.thumbsDown = thumbsDown; self.genres = genres
    }
    private enum CodingKeys: String, CodingKey { case music, feedback, genre }
    private struct Music: Decodable { let artists: [PandoraStationSeed]?; let songs: [PandoraStationSeed]? }
    private struct Feedback: Decodable { let thumbsUp: [PandoraStationFeedback]?; let thumbsDown: [PandoraStationFeedback]? }
    init(from decoder: Decoder) throws {
        station = try PandoraStation(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let music = try values.decodeIfPresent(Music.self, forKey: .music)
        let feedback = try values.decodeIfPresent(Feedback.self, forKey: .feedback)
        seeds = (music?.artists ?? []) + (music?.songs ?? [])
        thumbsUp = feedback?.thumbsUp ?? []; thumbsDown = feedback?.thumbsDown ?? []
        genres = try values.decodeIfPresent([String].self, forKey: .genre) ?? []
    }
}

nonisolated enum StationOrder: String, CaseIterable, Identifiable {
    case nameAscending, nameDescending, newest, oldest, recentlyPlayed
    var id: String { rawValue }
    var title: String {
        switch self { case .nameAscending: "Name A–Z"; case .nameDescending: "Name Z–A"; case .newest: "Newest Added"; case .oldest: "Oldest Added"; case .recentlyPlayed: "Recently Played" }
    }
    func sorted(_ stations: [PandoraStation]) -> [PandoraStation] {
        stations.sorted { a, b in
            if self == .newest || self == .oldest || self == .recentlyPlayed {
                let aTime = self == .recentlyPlayed ? a.lastPlayedAt : a.addedAt
                let bTime = self == .recentlyPlayed ? b.lastPlayedAt : b.addedAt
                if aTime != bTime {
                    guard let aDate = aTime else { return false }
                    guard let bDate = bTime else { return true }
                    return self == .oldest ? aDate < bDate : aDate > bDate
                }
            }
            let comparison = a.displayName.localizedStandardCompare(b.displayName)
            if comparison == .orderedSame { return a.id < b.id }
            return self == .nameDescending ? comparison == .orderedDescending : comparison == .orderedAscending
        }
    }
}

nonisolated struct PandoraTrack: Identifiable, Codable, Sendable, Equatable {
    let token: String
    let title: String
    let artist: String
    let album: String
    let url: URL
    var artworkURL: URL? = nil
    var catalogID: String? = nil
    var rating = 0
    var feedbackID: String? = nil
    var originStationToken: String? = nil
    var songURL: URL? = nil
    var artistURL: URL? = nil
    var albumURL: URL? = nil
    var id: String { token }
}

/// Song metadata and feedback identity, without an expiring audio URL.
nonisolated struct PandoraHistorySong: Codable, Sendable, Equatable {
    let token: String
    let title: String
    let artist: String
    let album: String
    let artworkURL: URL?
    let catalogID: String?
    var feedbackID: String? = nil
    var songURL: URL? = nil
    var artistURL: URL? = nil
    var albumURL: URL? = nil
    init(_ track: PandoraTrack) {
        token = track.token; title = track.title; artist = track.artist; album = track.album
        artworkURL = track.artworkURL; catalogID = track.catalogID
        feedbackID = track.feedbackID
        songURL = track.songURL; artistURL = track.artistURL; albumURL = track.albumURL
    }
}

nonisolated struct PandoraSongInfo: Sendable, Equatable {
    var lyrics: String? = nil
    var biography: String? = nil
    var artistArtworkURL: URL? = nil
    var albumArtworkURL: URL? = nil
    var lyricsCredit: String? = nil
    var biographyCredit: String? = nil
    var hadLoadingFailure = false
}

nonisolated enum PandoraError: LocalizedError, Equatable {
    case api(Int)
    case malformed
    case transport
    case http(Int)
    case signedOut
    case noTracks
    case invalidInput(String)
    var requiresLogin: Bool {
        switch self { case .api(1001), .api(13), .signedOut: true; default: false }
    }
    var errorDescription: String? {
        switch self {
        case .api(12): "Pandora is not available in this region."
        case .api(1001), .api(13), .signedOut: "Your Pandora session expired. Please sign in again."
        case .api(1002), .api(1011), .api(1012): "Pandora did not accept the email or password."
        case .api(1003), .api(1004): "This Pandora account is not authorized to listen."
        case .api(1006): "This station is no longer available. Refresh your stations."
        case .api(1008): "Pandora did not allow this action. Please try again later."
        case .api(1010), .api(1015), .api(1023), .api(1034): "Pandora no longer accepts this client profile."
        case .api(let code): "Pandora returned error \(code). Please try again later."
        case .malformed: "Pandora returned an unexpected response."
        case .transport: "Could not reach Pandora. Check your connection and any pending firewall or application-modification prompts, then try again."
        case .http(let code): "Pandora returned HTTP \(code). Please try again later."
        case .noTracks: "Pandora returned no playable tracks for this station. Try another station."
        case .invalidInput(let message): message
        }
    }
}

/// Matches Hermes's Blowfish ECB and zero padding, including no extra aligned block.
nonisolated enum PandoraCipher {
    static let encryptKey = "6#26FRL$ZWD"
    static let decryptKey = "R=U!LH$O2B#"
    static func crypt(_ data: Data, key: String, encrypt: Bool) throws -> Data {
        guard !data.isEmpty, encrypt || data.count % 8 == 0 else { throw PandoraError.malformed }
        var input = data
        if encrypt { input.append(contentsOf: repeatElement(UInt8(0), count: (8 - input.count % 8) % 8)) }
        var output = Data(count: input.count + 8)
        var written = 0
        let capacity = output.count
        let status = output.withUnsafeMutableBytes { target in
            input.withUnsafeBytes { source in
                key.utf8CString.withUnsafeBytes { keyBytes in
                    CCCrypt(CCOperation(encrypt ? kCCEncrypt : kCCDecrypt), CCAlgorithm(kCCAlgorithmBlowfish),
                            CCOptions(kCCOptionECBMode), keyBytes.baseAddress, key.utf8.count, nil,
                            source.baseAddress, input.count, target.baseAddress, capacity, &written)
                }
            }
        }
        guard status == kCCSuccess else { throw PandoraError.malformed }
        output.count = written
        return output
    }
    static func encrypt(_ data: Data, key: String = encryptKey) throws -> Data {
        Data(try crypt(data, key: key, encrypt: true).map { String(format: "%02x", $0) }.joined().utf8)
    }
    static func decodeHex(_ hex: String) throws -> Data {
        let chars = Array(hex.utf8)
        guard !chars.isEmpty, chars.count <= 4096, chars.count % 16 == 0 else { throw PandoraError.malformed }
        var data = Data()
        for i in stride(from: 0, to: chars.count, by: 2) {
            guard let byte = UInt8(String(decoding: chars[i...i+1], as: UTF8.self), radix: 16) else { throw PandoraError.malformed }
            data.append(byte)
        }
        return data
    }
    static func syncTime(_ hex: String, key: String = decryptKey) throws -> Int {
        let data = try crypt(decodeHex(hex), key: key, encrypt: false)
        let digits = data.dropFirst(4).prefix(while: { (48...57).contains($0) })
        guard digits.count >= 9, let time = Int(String(decoding: digits, as: UTF8.self)) else { throw PandoraError.malformed }
        return time
    }
}

nonisolated protocol PandoraTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

/// Explicit overrides leave the system proxy untouched when disabled.
nonisolated struct PandoraProxySettings: Sendable, Equatable {
    enum Mode: String, CaseIterable { case system, http, socks }
    var mode: Mode = .system
    var host = ""
    var port = 8080
    var valid: Bool {
        mode == .system || (!host.isEmpty && host == host.trimmingCharacters(in: .whitespacesAndNewlines)
            && !host.contains("://") && !host.contains("/") && !host.contains("@") && (1...65535).contains(port))
    }
    static func read(_ defaults: UserDefaults = .standard) -> Self {
        Self(mode: Mode(rawValue: defaults.string(forKey: "proxyMode") ?? "") ?? .system,
             host: defaults.string(forKey: "proxyHost") ?? "", port: defaults.object(forKey: "proxyPort") as? Int ?? 8080)
    }
    var dictionary: [AnyHashable: Any]? {
        guard valid, mode != .system else { return nil }
        if mode == .socks { return ["SOCKSEnable": 1, "SOCKSProxy": host, "SOCKSPort": port] }
        return ["HTTPEnable": 1, "HTTPProxy": host, "HTTPPort": port,
                "HTTPSEnable": 1, "HTTPSProxy": host, "HTTPSPort": port]
    }
    func configuration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = dictionary
        config.urlCache = nil; config.httpCookieStorage = nil; config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 12; config.timeoutIntervalForResource = 30
        return config
    }
}

/// Ephemeral session: never persists auth URLs, responses, cookies, or account tokens.
nonisolated final class PandoraURLTransport: PandoraTransport, Sendable {
    private let session: URLSession
    private let proxy: PandoraProxySettings
    init(proxy: PandoraProxySettings = .read()) {
        self.proxy = proxy
        let config = proxy.configuration()
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 15
        session = URLSession(configuration: config, delegate: PandoraRedirectGuard(), delegateQueue: nil)
    }
    deinit { session.finishTasksAndInvalidate() }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard proxy.valid else { throw PandoraError.invalidInput("The configured proxy host or port is invalid.") }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw PandoraError.malformed }
        return (data, response)
    }
}

nonisolated private final class PandoraRedirectGuard: NSObject, URLSessionTaskDelegate, Sendable {
    // Auth query strings must never be redirected to another host or to HTTP.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// One bounded reconnect for read/login calls when a connection drops or times out.
/// Certificate failures and feedback submissions are never replayed.
nonisolated struct PandoraRecoveringTransport: PandoraTransport {
    private let primary: any PandoraTransport
    private let reconnect: @Sendable () -> any PandoraTransport
    private let delay: @Sendable () async throws -> Void

    init(primary: any PandoraTransport = PandoraURLTransport(),
         reconnect: @escaping @Sendable () -> any PandoraTransport = { PandoraURLTransport() },
         delay: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .milliseconds(500)) }) {
        self.primary = primary; self.reconnect = reconnect; self.delay = delay
    }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do { return try await primary.send(request) }
        catch {
            try Task.checkCancellation()
            guard Self.canReplay(request), Self.isTransient(error) else { throw error }
            try await delay()
            try Task.checkCancellation()
            // A new ephemeral session avoids reusing a failed connection or TLS state.
            return try await reconnect().send(request)
        }
    }
    static func canReplay(_ request: URLRequest) -> Bool {
        guard request.url?.scheme == "https", request.url?.host == "tuner.pandora.com",
              request.httpMethod == "POST", let url = request.url,
              let method = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "method" })?.value else { return false }
        return ["auth.partnerLogin", "auth.userLogin", "user.getStationList", "station.getPlaylist"].contains(method)
    }
    static func isTransient(_ error: Error) -> Bool {
        let error = error as NSError
        guard error.domain == NSURLErrorDomain else { return false }
        switch URLError.Code(rawValue: error.code) {
        case .timedOut, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
            return true
        case .secureConnectionFailed:
            // -9816 is a peer closing without TLS notification, not a failed trust evaluation.
            let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError
            let streamCode = (error.userInfo["_kCFStreamErrorCodeKey"] as? NSNumber)?.intValue
                ?? (underlying?.userInfo["_kCFStreamErrorCodeKey"] as? NSNumber)?.intValue
            return streamCode == -9816
        default: return false
        }
    }
}

@MainActor
final class PandoraClient {
    private struct Partner: Decodable { let partnerId: String; let partnerAuthToken: String; let syncTime: String }
    private struct User: Decodable { let userId: String; let userAuthToken: String; let canListen: Bool?; let explicitContentFilterEnabled: Bool?; let isSubscriber: Bool? }
    private struct Stations: Decodable { let stations: [PandoraStation] }
    private struct Acknowledgement: Decodable { var feedbackId: String? = nil }
    private struct Envelope<T: Decodable>: Decodable { let stat: String; let code: Int?; let result: T? }
    // Optional catalog hints must never make an otherwise playable playlist fail.
    private struct MetadataString: Decodable {
        let value: String?
        init(from decoder: Decoder) throws { value = try? decoder.singleValueContainer().decode(String.self) }
    }
    private struct MetadataRating: Decodable {
        let value: Int?
        init(from decoder: Decoder) throws { value = try? decoder.singleValueContainer().decode(Int.self) }
    }
    private struct OptionalURLs: Decodable {
        let values: [String]
        init(from decoder: Decoder) throws { values = (try? decoder.singleValueContainer().decode([String].self)) ?? [] }
    }
    private struct Playlist: Decodable {
        struct Item: Decodable {
            struct Audio: Decodable { let audioUrl: String? }
            let trackToken: String?
            let songName: String?
            let artistName: String?
            let albumName: String?
            let albumArtUrl: String?
            let songDetailUrl: MetadataString?
            let artistDetailUrl: MetadataString?
            let albumDetailUrl: MetadataString?
            let additionalAudioUrl: OptionalURLs?
            let musicId: MetadataString?
            let songRating: MetadataRating?
            let stationId: MetadataString?
            let audioUrlMap: [String: Audio]?
        }
        let items: [Item]
    }
    private let transport: any PandoraTransport
    private let now: () -> TimeInterval
    private let defaults: UserDefaults
    private var subscriberProfile = false
    private(set) var isSubscriber = false
    private var partnerID: String?
    private var partnerToken: String?
    private var userID: String?
    var accountIdentifier: String? { userID }
    private var userToken: String?
    private var syncBase = 0
    private var started: TimeInterval = 0
    private var epoch = 0
    private var returnExplicitLyrics = false
    private var songInfoCache: [String: PandoraSongInfo] = [:]

    init(transport: any PandoraTransport = PandoraRecoveringTransport(), now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }, defaults: UserDefaults = .standard) {
        self.transport = transport; self.now = now; self.defaults = defaults
    }
    func logout() {
        epoch += 1
        songInfoCache.removeAll()
        partnerID = nil; partnerToken = nil; userID = nil; userToken = nil
        syncBase = 0; started = 0; returnExplicitLyrics = false; isSubscriber = false; subscriberProfile = false
    }
    func login(email: String, password: String) async throws {
        try await login(email: email, password: password, subscriber: false)
        if isSubscriber {
            do { try await login(email: email, password: password, subscriber: true) }
            catch is CancellationError { throw CancellationError() }
            catch {
                // The old desktop profile is optional: preserve the working profile
                // if Pandora no longer accepts it, without looping or losing login.
                try await login(email: email, password: password, subscriber: false)
            }
        }
    }
    private func login(email: String, password: String, subscriber: Bool) async throws {
        logout()
        subscriberProfile = subscriber
        let attempt = epoch
        do {
            let start = now()
            let partner: Partner = try await request("auth.partnerLogin", body: [
                "username": subscriber ? "pandora one" : "android", "password": subscriber ? "TVCKIBGS9AO9TSYLNNFUML0743LH82D" : "AC7IBG09A3DTSYM4R41UJWL07VLN8JI7",
                "deviceModel": subscriber ? "D01" : "android-generic", "version": "5", "includeUrls": true
            ], encrypted: false)
            try Task.checkCancellation()
            guard epoch == attempt else { throw CancellationError() }
            let time = try PandoraCipher.syncTime(partner.syncTime, key: subscriberProfile ? "U#IO$RZPAB%VX2" : PandoraCipher.decryptKey)
            partnerID = partner.partnerId; partnerToken = partner.partnerAuthToken
            syncBase = time; started = start
            let user: User = try await request("auth.userLogin", body: [
                "loginType": "user", "username": email, "password": password,
                "partnerAuthToken": partner.partnerAuthToken, "syncTime": syncTime,
                "returnIsSubscriber": true
            ])
            guard !user.userId.isEmpty, !user.userAuthToken.isEmpty else { throw PandoraError.malformed }
            if user.canListen == false { throw PandoraError.api(1003) }
            userID = user.userId; userToken = user.userAuthToken
            returnExplicitLyrics = user.explicitContentFilterEnabled == false
            isSubscriber = user.isSubscriber == true
        } catch {
            if epoch == attempt { logout() }
            throw error
        }
    }
    private var syncTime: Int { syncBase + Int(max(0, now() - started)) }
    func stations() async throws -> [PandoraStation] {
        let result: Stations = try await authenticated("user.getStationList", fields: ["includeStationArtUrl": true])
        return result.stations
    }
    func searchStationSeeds(_ query: String) async throws -> [PandoraStationSearchResult] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        struct Search: Decodable {
            struct Item: Decodable { let musicToken: String; let artistName: String; let songName: String? }
            let artists: [Item]?
            let songs: [Item]?
        }
        let result: Search = try await authenticated("music.search", fields: ["searchText": query, "includeNearMatches": true])
        let artists = (result.artists ?? []).map {
            PandoraStationSearchResult(musicToken: $0.musicToken, name: $0.artistName, artist: nil, kind: .artist)
        }
        let songs = (result.songs ?? []).compactMap { item -> PandoraStationSearchResult? in
            guard let title = item.songName else { return nil }
            return .init(musicToken: item.musicToken, name: title, artist: item.artistName, kind: .song)
        }
        var seen: Set<String> = []
        return (artists + songs).filter { !$0.musicToken.isEmpty && seen.insert($0.musicToken).inserted }
    }
    func createStation(musicToken: String) async throws -> PandoraStation {
        guard !musicToken.isEmpty else { throw PandoraError.malformed }
        return try await authenticated("station.createStation", fields: ["musicToken": musicToken])
    }
    func createStation(trackToken: String) async throws -> PandoraStation {
        guard !trackToken.isEmpty else { throw PandoraError.malformed }
        return try await authenticated("station.createStation", fields: ["trackToken": trackToken, "musicType": "song"])
    }
    func deleteStation(token: String) async throws {
        let _: Acknowledgement = try await authenticated("station.deleteStation", fields: ["stationToken": token])
    }
    func renameStation(token: String, name: String) async throws {
        let _: Acknowledgement = try await authenticated("station.renameStation", fields: ["stationToken": token, "stationName": name])
    }
    func stationDetails(token: String) async throws -> PandoraStationDetails {
        try await authenticated("station.getStation", fields: ["stationToken": token, "includeExtendedAttributes": true])
    }
    func addStationSeed(token: String, musicToken: String) async throws -> PandoraStationSeed {
        try await authenticated("station.addMusic", fields: ["stationToken": token, "musicToken": musicToken])
    }
    func removeStationSeed(id: String) async throws {
        let _: Acknowledgement = try await authenticated("station.deleteMusic", fields: ["seedId": id])
    }
    func removeStationFeedback(id: String) async throws {
        let _: Acknowledgement = try await authenticated("station.deleteFeedback", fields: ["feedbackId": id])
    }
    /// Optional website metadata. Uses the existing login, without changing the
    /// legacy playback session or treating website errors as a playback logout.
    func stationHistory() async throws -> [String: Date] {
        let context = try await websiteContext()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let standard = ISO8601DateFormatter()
        var history: [String: Date] = [:]
        var seen = Set<String>()
        var start = 0
        // Bound pagination and reject incomplete/repeated pages, rather than
        // presenting a partial response as the account's complete history.
        while start < 10_000 {
            let page: HistoryPage = try await website("v1/station/getStations", fields: ["pageSize": 250, "startIndex": start], context: context)
            guard page.totalStations >= 0, page.totalStations <= 10_000,
                  page.index == start, page.stations.count <= 250,
                  start + page.stations.count <= page.totalStations else { throw PandoraError.malformed }
            for station in page.stations {
                guard !station.stationId.isEmpty, seen.insert(station.stationId).inserted else { throw PandoraError.malformed }
                if let value = station.lastPlayed,
                   let date = fractional.date(from: value) ?? standard.date(from: value), date.timeIntervalSince1970 > 0 {
                    history[station.stationId] = date
                }
            }
            start += page.stations.count
            if start == page.totalStations { return history }
            guard !page.stations.isEmpty else { throw PandoraError.malformed }
        }
        throw PandoraError.malformed
    }
    private struct HistoryPage: Decodable {
        struct Station: Decodable { let stationId: String; let lastPlayed: String? }
        let stations: [Station]
        let totalStations: Int
        let index: Int
    }
    private struct WebsiteContext { let token: String; let csrf: String; let epoch: Int }
    private func websiteSend(_ request: URLRequest, attempt: Int) async throws -> (Data, HTTPURLResponse) {
        try Task.checkCancellation()
        guard epoch == attempt else { throw CancellationError() }
        let result: (Data, HTTPURLResponse)
        do { result = try await transport.send(request) }
        catch is CancellationError { throw CancellationError() }
        catch { throw PandoraError.transport }
        try Task.checkCancellation()
        guard epoch == attempt else { throw CancellationError() }
        guard (200..<300).contains(result.1.statusCode) else { throw PandoraError.http(result.1.statusCode) }
        guard result.0.count <= 4 * 1024 * 1024 else { throw PandoraError.malformed }
        return result
    }
    private func websiteContext() async throws -> WebsiteContext {
        guard let token = userToken else { throw PandoraError.signedOut }
        let attempt = epoch
        let root = URL(string: "https://www.pandora.com/")!
        var request = URLRequest(url: root, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "HEAD"
        let (_, response) = try await websiteSend(request, attempt: attempt)
        let headers = response.allHeaderFields.reduce(into: [String: String]()) { headers, pair in
            if let key = pair.key as? String, let value = pair.value as? String { headers[key] = value }
        }
        guard let csrf = HTTPCookie.cookies(withResponseHeaderFields: headers, for: root)
            .first(where: { $0.name.lowercased() == "csrftoken" }), !csrf.value.isEmpty else { throw PandoraError.malformed }
        return WebsiteContext(token: token, csrf: csrf.value, epoch: attempt)
    }
    private func website<T: Decodable>(_ path: String, fields: [String: Any], context: WebsiteContext) async throws -> T {
        var request = URLRequest(url: URL(string: "https://www.pandora.com/api/" + path)!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(context.token, forHTTPHeaderField: "X-AuthToken")
        request.setValue(context.csrf, forHTTPHeaderField: "X-CsrfToken")
        request.setValue("csrftoken=" + context.csrf, forHTTPHeaderField: "Cookie")
        request.setValue("https://www.pandora.com", forHTTPHeaderField: "Origin")
        request.httpBody = try JSONSerialization.data(withJSONObject: fields)
        let (data, _) = try await websiteSend(request, attempt: context.epoch)
        if let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any], object["errorCode"] != nil { throw PandoraError.malformed }
        guard let decoded = try? JSONDecoder().decode(T.self, from: data) else { throw PandoraError.malformed }
        return decoded
    }
    private struct CatalogAnnotation: Decodable {
        struct Art: Decodable { let artUrl: String? }
        let name: String?
        let artistName: String?
        let albumName: String?
        let artistId: String?
        let icon: Art?
    }
    private struct CatalogDetails: Decodable {
        struct Track: Decodable { let pandoraId: String? }
        struct Artist: Decodable { let bio: String?; let heroImage: CatalogAnnotation.Art? }
        let annotations: [String: CatalogAnnotation]?
        let trackDetails: Track?
        let artistDetails: Artist?
    }
    private struct CatalogSearch: Decodable {
        let results: [String]
        let annotations: [String: CatalogAnnotation]
    }
    private struct FullLyrics: Decodable { let lyricText: String?; let credits: String?; let trackPandoraId: String? }

    /// Catalog metadata is optional and never mutates the legacy playback login.
    /// Full lyrics come from the full-lyrics endpoint, never the preview snippet.
    func songInfo(for track: PandoraTrack) async throws -> PandoraSongInfo {
        try await songInfo(for: PandoraHistorySong(track))
    }
    func songInfo(for track: PandoraHistorySong) async throws -> PandoraSongInfo {
        guard userToken != nil else { throw PandoraError.signedOut }
        var catalogID = track.catalogID.flatMap(Self.catalogTrackID)
        if let catalogID, let cached = songInfoCache[catalogID] { return cached }
        let context = try await websiteContext()
        if catalogID == nil {
            let search: CatalogSearch = try await website("v3/sod/search", fields: [
                "query": track.artist + " " + track.title, "types": ["TR"], "start": 0, "count": 50, "annotate": true
            ], context: context)
            let candidates = search.results.filter { id in
                guard id.hasPrefix("TR:"), let item = search.annotations[id] else { return false }
                return Self.sameCatalogText(item.name, track.title) && Self.sameCatalogText(item.artistName, track.artist)
            }
            let albumMatches = candidates.filter { Self.sameCatalogText(search.annotations[$0]?.albumName, track.album) }
            // Never attach a cover/remix or a similarly named artist's biography.
            catalogID = albumMatches.first ?? (candidates.count == 1 ? candidates.first : nil)
        }
        guard let catalogID else { return PandoraSongInfo() }
        if let cached = songInfoCache[catalogID] { return cached }
        let catalog: CatalogDetails = try await website("v4/catalog/getDetails", fields: ["pandoraId": catalogID], context: context)
        guard let canonicalID = catalog.trackDetails?.pandoraId,
              let annotation = catalog.annotations?[canonicalID] else { throw PandoraError.malformed }
        var info = PandoraSongInfo(albumArtworkURL: annotation.icon?.artUrl.flatMap(Self.catalogArtworkURL))
        do {
            let lyrics: FullLyrics? = try await website("v4/catalog/getFullLyricsV2", fields: [
                "trackPandoraId": canonicalID, "returnExplicit": returnExplicitLyrics
            ], context: context)
            if let returnedID = lyrics?.trackPandoraId, returnedID != canonicalID { throw PandoraError.malformed }
            info.lyrics = lyrics?.lyricText.flatMap(Self.catalogText)
            if info.lyrics != nil {
                let credit = lyrics?.credits.flatMap(Self.catalogText)
                info.lyricsCredit = [credit, "Lyrics Licensed & Provided by LyricFind"].compactMap { $0 }.joined(separator: "\n")
            }
        } catch is CancellationError { throw CancellationError() }
        catch { info.hadLoadingFailure = true }
        if let artistID = annotation.artistId, artistID.hasPrefix("AR:") || artistID.hasPrefix("CO:") {
            do {
                let artist: CatalogDetails = try await website("v4/catalog/getDetails", fields: ["pandoraId": artistID], context: context)
                info.biography = artist.artistDetails?.bio.flatMap(Self.catalogText)
                info.artistArtworkURL = (artist.annotations?[artistID]?.icon?.artUrl ?? artist.artistDetails?.heroImage?.artUrl).flatMap(Self.catalogArtworkURL)
            } catch is CancellationError { throw CancellationError() }
            catch { info.hadLoadingFailure = true }
        }
        try Task.checkCancellation()
        guard epoch == context.epoch else { throw CancellationError() }
        if !info.hadLoadingFailure { songInfoCache[catalogID] = info }
        return info
    }
    nonisolated static func catalogArtworkURL(_ raw: String) -> URL? {
        if let absolute = streamURL(raw) { return absolute }
        // The web catalog returns paths relative to its configured image CDN.
        guard raw.hasPrefix("images/"), !raw.split(separator: "/").contains("..") else { return nil }
        return streamURL("https://content-images.p-cdn.com/" + raw)
    }
    nonisolated static func catalogTrackID(_ raw: String?) -> String? {
        guard let raw else { return nil }
        if raw.range(of: "^TR:[0-9]+$", options: .regularExpression) != nil { return raw }
        if raw.range(of: "^S[0-9]+$", options: .regularExpression) != nil { return "TR:" + raw.dropFirst() }
        if raw.range(of: "^TR[A-Za-z0-9]+$", options: .regularExpression) != nil { return raw }
        if let url = URL(string: raw), ["www.pandora.com", "pandora.com"].contains(url.host?.lowercased() ?? ""),
           ["https", "http"].contains(url.scheme?.lowercased() ?? ""), url.user == nil, url.password == nil {
            let token = url.lastPathComponent
            if token.range(of: "^TR[A-Za-z0-9]+$", options: .regularExpression) != nil { return token }
        }
        return nil
    }
    nonisolated private static func sameCatalogText(_ lhs: String?, _ rhs: String) -> Bool {
        guard let lhs, !rhs.isEmpty else { return false }
        func normalized(_ value: String) -> String {
            value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return normalized(lhs) == normalized(rhs)
    }
    /// Convert service-provided biography markup to inert, selectable text.
    nonisolated static func catalogText(_ html: String) -> String? {
        var text = html.replacingOccurrences(of: "(?is)<(script|style)[^>]*>.*?</\\1\\s*>", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "(?i)<br\\s*/?>|</(?:p|div|h[1-6]|li)\\s*>", with: "\n", options: .regularExpression)
        text = text.replacingOccurrences(of: "<[/!]?[A-Za-z][^>]*>", with: "", options: .regularExpression)
        let named = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ndash": "–", "mdash": "—", "hellip": "…", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”", "copy": "©"]
        let regex = try! NSRegularExpression(pattern: "&(#x[0-9a-fA-F]+|#[0-9]+|[A-Za-z]+);")
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text), let keyRange = Range(match.range(at: 1), in: text) else { continue }
            let key = String(text[keyRange])
            var replacement = named[key]
            if key.hasPrefix("#") {
                let hex = key.hasPrefix("#x")
                if let number = UInt32(key.dropFirst(hex ? 2 : 1), radix: hex ? 16 : 10), let scalar = UnicodeScalar(number) { replacement = String(scalar) }
            }
            if let replacement { text.replaceSubrange(range, with: replacement) }
        }
        text = text.replacingOccurrences(of: "\n[ \t]*\n(?:[ \t]*\n)+", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
    func playlist(station: String) async throws -> [PandoraTrack] {
        let result: Playlist = try await authenticated("station.getPlaylist", fields: ["stationToken": station,
            "additionalAudioUrl": "HTTP_32_AACPLUS_ADTS,HTTP_64_AACPLUS_ADTS,HTTP_128_MP3"])
        let quality = PandoraAudioQuality(rawValue: defaults.string(forKey: "audioQuality") ?? "") ?? .high
        // Metadata-only/ad markers have no stream. Only server-supplied audio URLs are played.
        let tracks = result.items.compactMap { item -> PandoraTrack? in
            guard let token = item.trackToken, let title = item.songName else { return nil }
            // Prefer the map's high stream on the subscriber profile (up to 192 kbps),
            // otherwise prefer the requested extra MP3/AAC formats when supplied.
            let extras = item.additionalAudioUrl?.values ?? []
            let candidates = quality.keys.flatMap { key -> [String] in
                let index = key == "highQuality" ? 2 : (key == "mediumQuality" ? 1 : 0)
                let extra = extras.indices.contains(index) ? extras[index] : nil
                let mapped = item.audioUrlMap?[key]?.audioUrl
                return (subscriberProfile && index == 2 ? [mapped, extra] : [extra, mapped]).compactMap { $0 }
            }
            guard let url = candidates.compactMap(Self.streamURL).first else { return nil }
            return PandoraTrack(token: token, title: title, artist: item.artistName ?? "", album: item.albumName ?? "", url: url, artworkURL: item.albumArtUrl.flatMap(Self.streamURL), catalogID: Self.catalogTrackID(item.musicId?.value) ?? Self.catalogTrackID(item.songDetailUrl?.value), rating: item.songRating?.value ?? 0, originStationToken: item.stationId?.value.flatMap { $0.isEmpty ? nil : $0 },
                songURL: item.songDetailUrl?.value.flatMap(Self.pandoraURL),
                artistURL: item.artistDetailUrl?.value.flatMap(Self.pandoraURL),
                albumURL: item.albumDetailUrl?.value.flatMap(Self.pandoraURL))
        }
        guard !tracks.isEmpty else { throw PandoraError.noTracks }
        return tracks
    }
    nonisolated static func streamURL(_ value: String) -> URL? {
        guard var parts = URLComponents(string: value), let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil, ["http", "https"].contains(parts.scheme?.lowercased() ?? "") else { return nil }
        // Hermes-era API responses may still advertise HTTP. Keep transport encrypted.
        parts.scheme = "https"
        return parts.url
    }
    @discardableResult
    func rate(track: String, station: String, positive: Bool) async throws -> String? {
        let result: Acknowledgement = try await authenticated("station.addFeedback", fields: ["trackToken": track, "stationToken": station, "isPositive": positive])
        return result.feedbackId.flatMap { $0.isEmpty ? nil : $0 }
    }
    func tiredOfSong(track: String) async throws {
        let _: Acknowledgement = try await authenticated("user.sleepSong", fields: ["trackToken": track])
    }
    func genreStations() async throws -> [PandoraGenreCategory] {
        struct Genres: Decodable { let categories: [PandoraGenreCategory] }
        let result: Genres = try await authenticated("station.getGenreStations")
        return result.categories
    }
    nonisolated static func pandoraURL(_ value: String) -> URL? {
        guard let url = streamURL(value), let host = url.host?.lowercased(),
              host == "pandora.com" || host.hasSuffix(".pandora.com") else { return nil }
        return url
    }
    private func authenticated<T: Decodable>(_ method: String, fields: [String: Any] = [:]) async throws -> T {
        guard let userToken, userID != nil else { throw PandoraError.signedOut }
        var body = fields
        body["userAuthToken"] = userToken; body["syncTime"] = syncTime
        do { return try await request(method, body: body) }
        catch let error as PandoraError {
            if error.requiresLogin { logout() }
            throw error
        }
    }
    private func request<T: Decodable>(_ method: String, body: [String: Any], encrypted: Bool = true) async throws -> T {
        let attempt = epoch
        var parts = URLComponents(string: subscriberProfile ? "https://internal-tuner.pandora.com/services/json/" : "https://tuner.pandora.com/services/json/")!
        parts.queryItems = [URLQueryItem(name: "method", value: method)]
        for (name, value) in [("partner_id", partnerID), ("auth_token", userToken ?? partnerToken), ("user_id", userID)] {
            if let value { parts.queryItems?.append(URLQueryItem(name: name, value: value)) }
        }
        // URLComponents leaves '+' literal, while the service's form parser treats it as space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let json = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        request.httpBody = encrypted ? try PandoraCipher.encrypt(json, key: subscriberProfile ? "2%3WCL*JU$MP]4" : PandoraCipher.encryptKey) : json
        let data: Data
        let response: HTTPURLResponse
        do { (data, response) = try await transport.send(request) }
        catch is CancellationError { throw CancellationError() }
        catch { throw PandoraError.transport } // Never surface token-bearing URLSession error URLs.
        try Task.checkCancellation()
        guard epoch == attempt else { throw CancellationError() }
        guard (200..<300).contains(response.statusCode) else { throw PandoraError.http(response.statusCode) }
        guard data.count <= 4 * 1024 * 1024,
              let envelope = try? JSONDecoder().decode(Envelope<T>.self, from: data) else { throw PandoraError.malformed }
        if envelope.stat == "fail" { throw PandoraError.api(envelope.code ?? 0) }
        guard envelope.stat == "ok" else { throw PandoraError.malformed }
        // Mutation acknowledgements may omit result or explicitly return null.
        // Data-returning methods must still supply a decodable result.
        if T.self == Acknowledgement.self { return envelope.result ?? (Acknowledgement() as! T) }
        guard let result = envelope.result else { throw PandoraError.malformed }
        return result
    }
}
