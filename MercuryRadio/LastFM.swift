import AppKit
import Combine
import CryptoKit
import Security
import SwiftUI

/// Desktop token authentication: no callback server or Last.fm password is needed.
nonisolated struct LastFMConfiguration {
    let apiKey: String
    let secret: String
    var isLocalTesting = false
    var isConfigured: Bool {
        apiKey.count == 32 && secret.count == 32 && apiKey.allSatisfy(\.isHexDigit) && secret.allSatisfy(\.isHexDigit)
    }
    static func bundled() -> Self {
        let url = Bundle.main.url(forResource: "LastFM", withExtension: "plist")
        let values = url.flatMap { NSDictionary(contentsOf: $0) } as? [String: String] ?? [:]
        let release = Self(apiKey: values["APIKey"] ?? "", secret: values["SharedSecret"] ?? "")
        #if DEBUG
        if !release.isConfigured,
           let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let localURL = support.appendingPathComponent("MercuryRadio/LastFM-Testing.plist")
            let local = NSDictionary(contentsOf: localURL) as? [String: String] ?? [:]
            let testing = Self(apiKey: local["APIKey"] ?? "", secret: local["SharedSecret"] ?? "", isLocalTesting: true)
            if testing.isConfigured { return testing }
        }
        #endif
        return release
    }
}
nonisolated enum LastFMError: LocalizedError {
    case notConfigured, transport, response(Int)
    var errorDescription: String? {
        switch self {
        case .notConfigured: "Last.fm will be available after Mercury Radio's API registration is configured."
        case .transport: "Last.fm could not be reached. Listening continues normally."
        case .response(14): "Authorize Mercury Radio in your browser, then click Finish Connecting."
        case .response(9): "Please reconnect your Last.fm account."
        case .response(let code): "Last.fm returned error \(code). Please try again later."
        }
    }
}
nonisolated struct LastFMClient: Sendable {
    let configuration: LastFMConfiguration
    let transport: any PandoraTransport
    init(configuration: LastFMConfiguration, transport: any PandoraTransport = PandoraURLTransport()) {
        self.configuration = configuration; self.transport = transport
    }
    static func signature(_ fields: [String: String], secret: String) -> String {
        let value = fields.keys.filter { $0 != "format" && $0 != "callback" && $0 != "api_sig" }.sorted()
            .map { $0 + fields[$0]! }.joined() + secret
        return Insecure.MD5.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    func call(_ method: String, fields: [String: String] = [:], session: String? = nil) async throws -> [String: Any] {
        guard configuration.isConfigured else { throw LastFMError.notConfigured }
        var fields = fields
        fields["method"] = method; fields["api_key"] = configuration.apiKey
        if let session { fields["sk"] = session }
        fields["api_sig"] = Self.signature(fields, secret: configuration.secret)
        fields["format"] = "json"
        var form = URLComponents()
        form.queryItems = fields.keys.sorted().map { URLQueryItem(name: $0, value: fields[$0]) }
        var request = URLRequest(url: URL(string: "https://ws.audioscrobbler.com/2.0/")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data((form.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        let data: Data; let response: HTTPURLResponse
        do { (data, response) = try await transport.send(request) }
        catch is CancellationError { throw CancellationError() }
        catch { throw LastFMError.transport }
        guard data.count < 1_000_000,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw LastFMError.transport }
        if let code = json["error"] as? Int { throw LastFMError.response(code) }
        guard response.statusCode == 200 else { throw LastFMError.transport }
        return json
    }
}

@MainActor final class LastFMAccount: ObservableObject {
    static let shared = LastFMAccount()
    @Published var status = "Not connected"
    @Published var busy = false
    private(set) var sessionKey: String?
    private var token: String?
    private var revision = 0
    let client = LastFMClient(configuration: .bundled())
    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "app.mercuryradio.MercuryRadio.LastFM",
         kSecAttrAccount as String: "session:" + client.configuration.apiKey]
    }
    func restore() {
        guard client.configuration.isConfigured, sessionKey == nil else { return }
        var q = query; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &result) == errSecSuccess, let data = result as? Data,
           let value = try? JSONDecoder().decode(Saved.self, from: data) {
            sessionKey = value.key; status = "Connected as \(value.name)"
        }
    }
    private struct Saved: Codable { let name: String; let key: String }
    func connect() {
        guard !busy else { return }
        guard client.configuration.isConfigured else { status = LastFMError.notConfigured.localizedDescription; return }
        revision += 1; let attempt = revision
        busy = true
        Task {
            defer { if attempt == revision { busy = false } }
            do {
                let response = try await client.call("auth.getToken")
                guard attempt == revision, let token = response["token"] as? String, token.count == 32 else { throw LastFMError.transport }
                self.token = token
                var parts = URLComponents(string: "https://www.last.fm/api/auth/")!
                parts.queryItems = [URLQueryItem(name: "api_key", value: client.configuration.apiKey), URLQueryItem(name: "token", value: token)]
                NSWorkspace.shared.open(parts.url!)
                status = "Authorize in your browser, then finish connecting."
            } catch { if attempt == revision { status = error.localizedDescription } }
        }
    }
    var awaitingAuthorization: Bool { token != nil }
    func finish() {
        guard !busy, let token else { return }
        busy = true; let attempt = revision
        Task {
            defer { if attempt == revision { busy = false } }
            do {
                let response = try await client.call("auth.getSession", fields: ["token": token])
                guard attempt == revision, let session = response["session"] as? [String: Any],
                      let name = session["name"] as? String, let key = session["key"] as? String, !key.isEmpty else { throw LastFMError.transport }
                let data = try JSONEncoder().encode(Saved(name: name, key: key))
                var q = query; q[kSecValueData as String] = data
                q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                SecItemDelete(query as CFDictionary)
                guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteNoPermission) }
                sessionKey = key; self.token = nil; status = "Connected as \(name)"
            } catch { if attempt == revision { status = error.localizedDescription } }
        }
    }
    func disconnect() {
        revision += 1; busy = false; token = nil; sessionKey = nil
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.set(false, forKey: "lastFMEnabled")
        status = "Not connected"
    }
    func report(_ error: Error) { status = error.localizedDescription }
}

/// Counts time actually advancing, excluding pauses and restored/seeked positions.
nonisolated struct ScrobbleClock {
    private(set) var listened = 0.0
    private var previous: Double?
    mutating func advance(position: Double, playing: Bool) {
        defer { previous = playing ? position : nil }
        guard playing, position.isFinite, let previous else { return }
        let delta = position - previous
        if delta > 0 && delta <= 2 { listened += delta }
    }
    func eligible(duration: Double) -> Bool {
        duration.isFinite && duration > 30 && listened >= min(duration / 2, 240)
    }
}
@MainActor final class LastFMController {
    private let player: PlayerModel
    private let defaults: UserDefaults
    private let account: LastFMAccount
    private var id: UUID?
    private var clock = ScrobbleClock()
    private var startTime = Date()
    private var sentNowPlaying = false
    private var submitted = false
    private var loaded = false
    private var submitting = false
    private var nextRetry = Date.distantPast
    private struct Pending: Codable {
        let id: UUID; let keyID: String; let artist: String; let title: String; let album: String; let timestamp: Int
    }
    private var queue: [Pending] = []
    private let queueURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("MercuryRadio/LastFMQueue.json")
    init(player: PlayerModel, defaults: UserDefaults, account: LastFMAccount = .shared) {
        self.player = player; self.defaults = defaults; self.account = account
        player.onFeedback = { [weak self] song, positive in self?.syncRating(song, positive: positive) }
    }
    private func keyID(_ key: String) -> String { SHA256.hash(data: Data(key.utf8)).map { String(format: "%02x", $0) }.joined() }
    func update() {
        guard defaults.bool(forKey: "lastFMEnabled"), account.client.configuration.isConfigured else { return }
        if !loaded {
            loaded = true; account.restore()
            if let data = try? Data(contentsOf: queueURL), data.count < 1_000_000 {
                queue = Array(((try? JSONDecoder().decode([Pending].self, from: data)) ?? []).suffix(500))
            }
        }
        guard let key = account.sessionKey else { return }
        if id != player.currentPlaybackID {
            id = player.currentPlaybackID; clock = ScrobbleClock(); startTime = Date()
            sentNowPlaying = false; submitted = false
        }
        if player.isPlaying, let track = player.currentTrack, !track.artist.isEmpty, !track.title.isEmpty {
            clock.advance(position: player.elapsed, playing: true)
            if !sentNowPlaying {
                sentNowPlaying = true
                Task {
                    do { _ = try await account.client.call("track.updateNowPlaying", fields: ["artist": track.artist, "track": track.title, "album": track.album], session: key) }
                    catch { account.report(error) }
                }
            }
            if !submitted, clock.eligible(duration: player.duration), let id {
                submitted = true
                queue.append(Pending(id: id, keyID: keyID(key), artist: track.artist, title: track.title,
                                     album: track.album, timestamp: Int(startTime.timeIntervalSince1970)))
                queue = Array(queue.suffix(500)); saveQueue()
            }
        } else { clock.advance(position: player.elapsed, playing: false) }
        flush(key: key)
    }
    private func saveQueue() {
        do {
            try FileManager.default.createDirectory(at: queueURL.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(queue).write(to: queueURL, options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: queueURL.path)
        } catch { account.report(error) }
    }
    private func flush(key: String) {
        guard !submitting, Date() >= nextRetry, let pending = queue.first(where: { $0.keyID == keyID(key) }) else { return }
        submitting = true
        Task {
            defer { submitting = false }
            do {
                _ = try await account.client.call("track.scrobble", fields: ["artist": pending.artist, "track": pending.title,
                    "album": pending.album, "timestamp": String(pending.timestamp), "chosenByUser": "0"], session: key)
                queue.removeAll { $0.id == pending.id }; saveQueue()
            } catch {
                account.report(error); nextRetry = Date().addingTimeInterval(60)
                if case LastFMError.response(let code) = error, ![9, 11, 16, 29].contains(code) {
                    queue.removeAll { $0.id == pending.id }; saveQueue()
                }
            }
        }
    }
    private func syncRating(_ song: PandoraHistorySong, positive: Bool) {
        guard defaults.bool(forKey: "lastFMEnabled"), defaults.bool(forKey: "lastFMSyncRatings"),
              let key = account.sessionKey else { return }
        Task {
            do { _ = try await account.client.call(positive ? "track.love" : "track.unlove", fields: ["artist": song.artist, "track": song.title], session: key) }
            catch { account.report(error) }
        }
    }
}

struct LastFMSettingsView: View {
    @ObservedObject private var account = LastFMAccount.shared
    @AppStorage("lastFMEnabled") private var enabled = false
    @AppStorage("lastFMSyncRatings") private var ratings = false
    var body: some View {
        Section("Last.fm") {
            if account.client.configuration.isConfigured {
                if account.client.configuration.isLocalTesting {
                    Text("Using Hermes application credentials for local testing. Replace these credentials before releasing Mercury Radio.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle("Scrobble songs to Last.fm", isOn: $enabled)
                Toggle("Sync thumbs with Last.fm loved tracks", isOn: $ratings).disabled(!enabled)
                Text(account.status).font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button(account.awaitingAuthorization ? "Finish Connecting" : "Connect Last.fm") {
                        if account.awaitingAuthorization { account.finish() } else { account.connect() }
                    }.disabled(account.busy)
                    Button("Disconnect", action: account.disconnect).disabled(account.busy)
                }
            } else {
                Text("Last.fm integration is prepared for a future release. API registration is not configured in this build.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}
