import Foundation

private actor MockTransport: PandoraTransport {
    struct Reply: Sendable { let method: String; let data: Data; var status = 200; var headers: [String: String]? = nil }
    private var replies: [Reply]
    private var requests: [URLRequest] = []
    init(_ replies: [Reply]) { self.replies = replies }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let method = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "method" }?.value ?? (request.httpMethod == "HEAD" ? "HEAD" : request.url!.path)
        guard !replies.isEmpty, replies[0].method == method else { throw PandoraError.malformed }
        let reply = replies.removeFirst()
        requests.append(request)
        return (reply.data, HTTPURLResponse(url: request.url!, statusCode: reply.status, httpVersion: nil, headerFields: reply.headers)!)
    }
    func recorded() -> [URLRequest] { requests }
}

private actor DelayedTransport: PandoraTransport {
    let data: Data
    init(_ data: Data) { self.data = data }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await Task.sleep(for: .milliseconds(150))
        return (data, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
}

private actor PartnerProbe: PandoraTransport {
    private let network = PandoraRecoveringTransport()
    private var verified = false
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let method = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "method" }?.value
        guard method == "auth.partnerLogin" else {
            // Deliberately never transmit a user login in this live probe.
            verified = method == "auth.userLogin"
            throw CancellationError()
        }
        do { return try await network.send(request) }
        catch {
            let error = error as NSError
            print("Partner network diagnostic: \(error.domain) (\(error.code))")
            if let code = error.userInfo["_kCFStreamErrorCodeKey"] { print("TLS stream code: \(code)") }
            if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError { print("Underlying diagnostic: \(underlying.domain) (\(underlying.code))") }
            throw error
        }
    }
    func reachedUserLogin() -> Bool { verified }
}

private actor FaultTransport: PandoraTransport {
    let error: NSError?
    private var calls = 0
    init(_ error: NSError? = nil) { self.error = error }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        calls += 1
        if let error { throw error }
        return (Data("{}".utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
    func count() -> Int { calls }
}

@main
struct PandoraChecks {
    @MainActor static func main() async {
        do { try await run() }
        catch {
            print("Pandora check failed: \(error.localizedDescription)")
            exit(1)
        }
    }
    @MainActor static func run() async throws {
        let suite = "Mercury.PandoraChecks.\(UUID().uuidString)"
        let testDefaults = UserDefaults(suiteName: suite)!
        defer { testDefaults.removePersistentDomain(forName: suite) }
        var checks = 0
        func check(_ value: Bool, _ message: String) throws {
            guard value else { throw NSError(domain: "PandoraChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
            checks += 1
        }
        func json(_ value: [String: Any]) throws -> Data { try JSONSerialization.data(withJSONObject: value) }
        func ok(_ result: [String: Any]) throws -> Data { try json(["stat": "ok", "result": result]) }
        func failure(_ code: Int) throws -> Data { try json(["stat": "fail", "code": code, "message": "Do not expose raw service output"]) }
        func hex(_ data: Data) -> String { data.map { String(format: "%02x", $0) }.joined() }
        let encrypted = try PandoraCipher.crypt(Data(repeating: 0, count: 8), key: String(repeating: "\0", count: 8), encrypt: true)
        try check(hex(encrypted) == "4ef997456198dd78", "Standard Blowfish ECB vector")
        let block = try PandoraCipher.crypt(Data("12345678".utf8), key: PandoraCipher.encryptKey, encrypt: true)
        try check(block.count == 8, "Aligned plaintext must not gain a padding block")
        let padded = try PandoraCipher.crypt(Data("123456789".utf8), key: PandoraCipher.encryptKey, encrypt: true)
        let plain = try PandoraCipher.crypt(padded, key: PandoraCipher.encryptKey, encrypt: false)
        try check(plain == Data("123456789".utf8) + Data(repeating: 0, count: 7), "Hermes zero padding")
        let sync = hex(try PandoraCipher.crypt(Data("xxxx1700000000".utf8), key: PandoraCipher.decryptKey, encrypt: true))
        try check(try PandoraCipher.syncTime(sync) == 1_700_000_000, "Four-byte sync prefix")
        for invalid in ["", "0", "ffffffff", "zzzzzzzzzzzzzzzz"] {
            var rejected = false
            do { _ = try PandoraCipher.syncTime(invalid) } catch { rejected = true }
            try check(rejected, "Reject malformed sync time")
        }
        let partner = try ok(["partnerId": "42", "partnerAuthToken": "partner+/=&?", "syncTime": sync])
        let user = try ok(["userId": "test-user", "userAuthToken": "user+/=&?", "canListen": true])
        let stations = try ok(["stations": [["stationToken": "station-1", "stationName": "Test Radio", "artUrl": "http://images.example.com/station.jpg", "dateCreated": ["time": 1700000000000]]]])
        let playlist = try ok(["items": [
            ["trackToken": "track-1", "songName": "Test song", "songRating": 1, "stationId": "origin-station", "songDetailUrl": "https://www.pandora.com/artist/fixture/album/song/TRabc123", "musicId": 123, "artistName": "Test artist", "albumName": "Test album", "albumArtUrl": "http://images.example.com/album.jpg",
             "audioUrlMap": ["highQuality": ["audioUrl": "http://audio.example.com/high.m4a?sig=abc"], "lowQuality": ["audioUrl": "https://audio.example.com/low.m4a"]]],
            ["trackToken": "track-2", "songName": "Fallback", "songRating": "unexpected", "stationId": "", "songDetailUrl": ["unexpected": true], "audioUrlMap": ["lowQuality": ["audioUrl": "https://audio.example.com/fallback.m4a", "bitrate": 32]]],
            ["adToken": "metadata-only"],
            ["trackToken": "invalid", "songName": "Invalid", "audioUrlMap": ["highQuality": ["audioUrl": "file:///tmp/untrusted"]]]
        ]])
        let transport = MockTransport([
            .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
            .init(method: "user.getStationList", data: stations), .init(method: "station.getPlaylist", data: playlist),
            .init(method: "station.addFeedback", data: try ok(["feedbackId": "feedback-1"])), .init(method: "station.getPlaylist", data: try failure(1008)),
            .init(method: "user.getStationList", data: stations), .init(method: "station.getPlaylist", data: try failure(1001))
        ])
        var clock = 100.0
        let client = PandoraClient(transport: transport, now: { clock }, defaults: testDefaults)
        try await client.login(email: "fixture@example.invalid", password: "fixture-password")
        clock += 4
        let loaded = try await client.stations()
        try check(loaded.count == 1 && loaded[0].stationName == "Test Radio", "Station decoding")
        try check(client.accountIdentifier == "test-user", "History uses the authenticated account identity")
        try check(loaded[0].addedAt == Date(timeIntervalSince1970: 1700000000), "Station creation date")
        try check(loaded[0].artworkURL?.absoluteString == "https://images.example.com/station.jpg", "Station thumbnail URL uses HTTPS")
        let tracks = try await client.playlist(station: "station-1")
        try check(tracks.count == 2 && tracks[0].title == "Test song", "Playable playlist metadata")
        try check(tracks[1].catalogID == nil, "Invalid optional catalog hints cannot reject playable audio")
        try check(tracks[0].rating == 1 && tracks[1].rating == 0, "Playlist feedback is retained and malformed optional ratings cannot break audio")
        try check(tracks[0].originStationToken == "origin-station" && tracks[1].originStationToken == nil, "Preserve each song's source station, including tracks from Shuffle")
        try check(tracks[0].catalogID == "TRabc123", "Keep the playlist song URL identity for precise catalog metadata lookup")
        try check(tracks[0].artworkURL?.absoluteString == "https://images.example.com/album.jpg", "Album artwork metadata")
        try check(tracks[0].url.absoluteString == "https://audio.example.com/high.m4a?sig=abc", "HTTPS and quality selection")
        try check(tracks[1].url.path == "/fallback.m4a", "Lower quality fallback")
        let feedbackID = try await client.rate(track: "track-1", station: "station-1", positive: true)
        try check(feedbackID == "feedback-1", "Rating acknowledgements preserve the feedback ID needed for an exact undo")
        do { _ = try await client.playlist(station: "station-1"); try check(false, "Expected action limit") }
        catch let error as PandoraError { try check(error == .api(1008), "API errors") }
        _ = try await client.stations() // A non-auth error must preserve the session.
        do { _ = try await client.playlist(station: "station-1"); try check(false, "Expected expiration") }
        catch let error as PandoraError { try check(error.requiresLogin, "Expired token requires sign-in") }
        do { _ = try await client.stations(); try check(false, "Expected signed out") }
        catch let error as PandoraError { try check(error == .signedOut, "Expired session is cleared") }
        try check(client.accountIdentifier == nil, "Expired login cannot expose an old account identity to history storage")
        let requests = await transport.recorded()
        try check(requests.count == 8, "No request sent after session invalidation")
        try check(requests.allSatisfy { $0.url?.scheme == "https" && $0.httpMethod == "POST" }, "HTTPS-only RPC")
        try check(requests[2].url!.absoluteString.contains("%2B"), "Encode plus in authentication tokens")
        let firstBody = try JSONSerialization.jsonObject(with: requests[0].httpBody!) as! [String: Any]
        try check(firstBody["deviceModel"] as? String == "android-generic", "Unencrypted partner request")
        func decodeBody(_ request: URLRequest) throws -> [String: Any] {
            let hex = String(decoding: request.httpBody!, as: UTF8.self)
            let raw = try PandoraCipher.crypt(PandoraCipher.decodeHex(hex), key: PandoraCipher.encryptKey, encrypt: false)
            return try JSONSerialization.jsonObject(with: raw.prefix(while: { $0 != 0 })) as! [String: Any]
        }
        let loginBody = try decodeBody(requests[1])
        try check(loginBody["password"] as? String == "fixture-password", "Encrypted user credentials")
        let authBody = try decodeBody(requests[2])
        try check(authBody["includeStationArtUrl"] as? Bool == true, "Request station artwork without changing playback requests")
        try check(authBody["syncTime"] as? Int == 1_700_000_004, "Monotonic synchronization")
        try check(authBody["userAuthToken"] as? String == "user+/=&?", "User auth in encrypted body")
        let rating = try decodeBody(requests[4])
        try check(rating["stationToken"] as? String == "station-1" && rating["isPositive"] as? Bool == true, "Feedback fields")
        let managementTransport = MockTransport([
            .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
            .init(method: "music.search", data: try ok([
                "artists": [["musicToken": "artist-seed", "artistName": "Fixture Artist"]],
                "songs": [["musicToken": "song-seed", "artistName": "Fixture Artist", "songName": "Fixture Song"]]])),
            .init(method: "station.createStation", data: try ok(["stationToken": "created", "stationName": "Fixture Radio", "allowRename": true, "isQuickMix": false])),
            .init(method: "station.renameStation", data: try ok([:])),
            .init(method: "station.deleteStation", data: try ok([:]))
        ])
        let manager = PandoraClient(transport: managementTransport, defaults: testDefaults)
        try await manager.login(email: "fixture", password: "fixture")
        try check(try await manager.searchStationSeeds(" \n ").isEmpty, "Empty station searches do not send a request")
        let matches = try await manager.searchStationSeeds("  Fixture  ")
        try check(matches.count == 2 && matches[0].kind == .artist && matches[1].kind == .song && matches[1].artist == "Fixture Artist", "Decode artist and song station seeds")
        let newStation = try await manager.createStation(musicToken: matches[0].musicToken)
        try check(newStation.id == "created" && newStation.allowsRename && !newStation.isQuickMix, "Decode a created station and its editing permissions")
        try await manager.renameStation(token: newStation.id, name: "Renamed")
        try await manager.deleteStation(token: newStation.id)
        let managementRequests = await managementTransport.recorded()
        try check(try decodeBody(managementRequests[2])["searchText"] as? String == "Fixture", "Search uses the trimmed artist/song query")
        try check(try decodeBody(managementRequests[2])["includeNearMatches"] as? Bool == true, "Station search requests broader near matches instead of only exact suggestions")
        try check(try decodeBody(managementRequests[3])["musicToken"] as? String == "artist-seed", "Station creation uses the selected seed token")
        let rename = try decodeBody(managementRequests[4])
        try check(rename["stationToken"] as? String == "created" && rename["stationName"] as? String == "Renamed", "Rename request includes the selected station and name")
        try check(try decodeBody(managementRequests[5])["stationToken"] as? String == "created", "Delete request targets the selected station")
        try check(managementRequests.allSatisfy { $0.url?.scheme == "https" }, "All station management requests use HTTPS")
        let acknowledgementTransport = MockTransport([
            .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
            .init(method: "station.deleteStation", data: try json(["stat": "ok"])),
            .init(method: "station.deleteStation", data: try json(["stat": "ok", "result": NSNull()])),
            .init(method: "station.deleteStation", data: try failure(1000)),
            .init(method: "user.getStationList", data: try json(["stat": "ok"]))
        ])
        let acknowledgementClient = PandoraClient(transport: acknowledgementTransport, defaults: testDefaults)
        try await acknowledgementClient.login(email: "fixture", password: "fixture")
        try await acknowledgementClient.deleteStation(token: "without-result")
        try check(true, "Successful deletion accepts an omitted result payload")
        try await acknowledgementClient.deleteStation(token: "null-result")
        try check(true, "Successful deletion accepts an explicitly null result payload")
        do { try await acknowledgementClient.deleteStation(token: "failure"); try check(false, "Expected deletion failure") }
        catch PandoraError.api(1000) { try check(true, "Deletion still rejects a Pandora failure response") }
        do { _ = try await acknowledgementClient.stations(); try check(false, "Expected missing station list failure") }
        catch PandoraError.malformed { try check(true, "Data-returning methods still require a result payload") }
        let songStationTransport = MockTransport([
            .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
            .init(method: "station.createStation", data: try ok(["stationToken": "from-song", "stationName": "Song Radio"]))
        ])
        let songStationClient = PandoraClient(transport: songStationTransport, defaults: testDefaults)
        try await songStationClient.login(email: "fixture", password: "fixture")
        let songStation = try await songStationClient.createStation(trackToken: "history-track")
        let songStationRequests = await songStationTransport.recorded()
        let songStationBody = try decodeBody(songStationRequests[2])
        try check(songStation.id == "from-song", "Decode the station created from a history song")
        try check(songStationBody["trackToken"] as? String == "history-track" && songStationBody["musicType"] as? String == "song"
            && songStationBody["musicToken"] == nil, "Song station creation uses the exact track token and song type, not a search seed")
        do { _ = try await songStationClient.createStation(trackToken: ""); try check(false, "Reject empty song tokens") }
        catch PandoraError.malformed {}
        try check(await songStationTransport.recorded().count == 3, "An empty history token never sends a creation request")
        let quickMix = try JSONDecoder().decode(PandoraStation.self, from: json(["stationToken": "mix", "stationName": "Shuffle", "isQuickMix": true, "allowRename": false]))
        try check(quickMix.isQuickMix && !quickMix.allowsRename, "Decode QuickMix and restricted station permissions")
        let editorTransport = MockTransport([
            .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
            .init(method: "station.getStation", data: try ok([
                "stationToken": "editable", "stationName": "Editable Radio", "allowAddMusic": true,
                "dateCreated": ["time": 1700000000000], "genre": ["Classical"],
                "music": ["artists": [["seedId": "artist-id", "artistName": "Artist"]],
                          "songs": [["seedId": "song-id", "artistName": "Artist", "songName": "Song"]]],
                "feedback": ["thumbsUp": [["feedbackId": "up-id", "artistName": "Artist", "songName": "Liked"]],
                             "thumbsDown": [["feedbackId": "down-id", "artistName": "Artist", "songName": "Disliked"]]]])),
            .init(method: "station.addMusic", data: try ok(["seedId": "new-id", "artistName": "New Artist", "songName": "New Song"])),
            .init(method: "station.deleteMusic", data: try ok([:])),
            .init(method: "station.deleteFeedback", data: try ok([:]))
        ])
        let editor = PandoraClient(transport: editorTransport, defaults: testDefaults)
        try await editor.login(email: "fixture", password: "fixture")
        let details = try await editor.stationDetails(token: "editable")
        try check(details.station.id == "editable" && details.station.allowsAddMusic && details.genres == ["Classical"] && details.station.addedAt != nil,
            "Station editor decodes permissions, genre, and creation date")
        try check(details.seeds.count == 2 && details.seeds[0].kind == .artist && details.seeds[1].kind == .song && details.thumbsUp.first?.id == "up-id" && details.thumbsDown.first?.id == "down-id",
            "Station editor decodes artist/song seeds and both feedback histories")
        let addedSeed = try await editor.addStationSeed(token: "editable", musicToken: "new-token")
        try check(addedSeed.id == "new-id" && addedSeed.name == "New Song", "Adding variety returns the new seed's identity")
        try await editor.removeStationSeed(id: "new-id")
        try await editor.removeStationFeedback(id: "up-id")
        let editorRequests = await editorTransport.recorded()
        let detailRequest = try decodeBody(editorRequests[2])
        try check(detailRequest["stationToken"] as? String == "editable" && detailRequest["includeExtendedAttributes"] as? Bool == true, "Editor requests extended station attributes")
        let addSeedRequest = try decodeBody(editorRequests[3])
        try check(addSeedRequest["stationToken"] as? String == "editable" && addSeedRequest["musicToken"] as? String == "new-token", "Add seed uses the selected station and search token")
        try check(try decodeBody(editorRequests[4])["seedId"] as? String == "new-id", "Remove seed uses its seed ID")
        try check(try decodeBody(editorRequests[5])["feedbackId"] as? String == "up-id", "Remove rating uses its feedback ID")
        let emptyDetails = try JSONDecoder().decode(PandoraStationDetails.self, from: json(["stationToken": "empty", "stationName": "Empty", "allowAddMusic": false]))
        try check(emptyDetails.seeds.isEmpty && emptyDetails.thumbsUp.isEmpty && emptyDetails.thumbsDown.isEmpty && !emptyDetails.station.allowsAddMusic,
            "Missing optional seeds or feedback remain usable and variety restrictions are respected")

        for (code, expected) in [(1012, PandoraError.api(1012)), (12, .api(12))] {
            let rejected = PandoraClient(transport: MockTransport([.init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: try failure(code))]), defaults: testDefaults)
            do { try await rejected.login(email: "fixture", password: "fixture"); try check(false, "Expected rejected login") }
            catch let error as PandoraError { try check(error == expected, "Login error mapping") }
            do { _ = try await rejected.stations(); try check(false, "Expected clean state") }
            catch let error as PandoraError { try check(error == .signedOut, "Failed login clears session") }
        }
        let denied = PandoraClient(transport: MockTransport([.init(method: "auth.partnerLogin", data: Data(), status: 503)]), defaults: testDefaults)
        do { try await denied.login(email: "fixture", password: "fixture"); try check(false, "Expected HTTP failure") }
        catch let error as PandoraError { try check(error == .http(503), "HTTP status") }
        let malformed = PandoraClient(transport: MockTransport([.init(method: "auth.partnerLogin", data: Data("not json".utf8))]), defaults: testDefaults)
        do { try await malformed.login(email: "fixture", password: "fixture"); try check(false, "Expected malformed response") }
        catch let error as PandoraError { try check(error == .malformed, "Response validation") }
        let delayed = PandoraClient(transport: DelayedTransport(partner), defaults: testDefaults)
        let attempt = Task { try await delayed.login(email: "fixture", password: "fixture") }
        try await Task.sleep(for: .milliseconds(30))
        delayed.logout()
        do { try await attempt.value; try check(false, "Late login must not restore a logged-out session") }
        catch is CancellationError { checks += 1 }
        do { _ = try await delayed.stations(); try check(false, "Late token must not persist") }
        catch let error as PandoraError { try check(error == .signedOut, "Logout beats in-flight login") }
        for value in ["file:///tmp/test", "ftp://example.com/test", "https://user:password@example.com/test"] {
            try check(PandoraClient.streamURL(value) == nil, "Reject unsafe stream URLs")
        }
        let partnerRequest = requests[0]
        let disconnected = FaultTransport(URLError(.networkConnectionLost) as NSError)
        let replacement = FaultTransport()
        let recovery = PandoraRecoveringTransport(primary: disconnected, reconnect: { replacement }, delay: {})
        _ = try await recovery.send(partnerRequest)
        let firstCalls = await disconnected.count()
        let reconnectCalls = await replacement.count()
        try check(firstCalls == 1 && reconnectCalls == 1, "Reconnect after transient failure")
        for code in [URLError.Code.serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid, .cancelled, .secureConnectionFailed] {
            let failed = FaultTransport(URLError(code) as NSError)
            let unused = FaultTransport()
            let transport = PandoraRecoveringTransport(primary: failed, reconnect: { unused }, delay: {})
            do { _ = try await transport.send(partnerRequest); try check(false, "Expected non-retriable error") }
            catch is URLError { try check(await unused.count() == 0, "Do not replay trust/cancel errors") }
        }
        let feedbackFailure = FaultTransport(URLError(.timedOut) as NSError)
        let unused = FaultTransport()
        do {
            _ = try await PandoraRecoveringTransport(primary: feedbackFailure, reconnect: { unused }, delay: {}).send(requests[4])
            try check(false, "Do not replay feedback")
        } catch is URLError { try check(await unused.count() == 0, "Feedback replay prevented") }
        let alwaysFails = FaultTransport(URLError(.timedOut) as NSError)
        do {
            _ = try await PandoraRecoveringTransport(primary: alwaysFails, reconnect: { alwaysFails }, delay: {}).send(partnerRequest)
            try check(false, "Recovery must be bounded")
        } catch is URLError { try check(await alwaysFails.count() == 2, "At most two attempts") }
        let cancelled = FaultTransport(URLError(.timedOut) as NSError)
        let notCalled = FaultTransport()
        do {
            _ = try await PandoraRecoveringTransport(primary: cancelled, reconnect: { notCalled }, delay: { throw CancellationError() }).send(partnerRequest)
            try check(false, "Cancellation during backoff")
        } catch is CancellationError { try check(await notCalled.count() == 0, "Cancellation prevents reconnect") }
        let closed = NSError(domain: NSURLErrorDomain, code: URLError.secureConnectionFailed.rawValue,
                             userInfo: ["_kCFStreamErrorCodeKey": NSNumber(value: -9816)])
        try check(PandoraRecoveringTransport.isTransient(closed), "Closed TLS connection is recoverable")
        for art: Any in [NSNull(), "", "file:///tmp/not-art", "https://user:password@example.com/private.jpg"] {
            let decoded = try JSONDecoder().decode(PandoraStation.self, from: json(["stationToken": "fixture", "stationName": "Fixture", "artUrl": art]))
            try check(decoded.artworkURL == nil, "Missing or invalid station art leaves a usable station without a thumbnail")
        }
        let historyPath = "/api/v1/station/getStations"
        let csrfHeaders = ["Set-Cookie": "csrftoken=test-csrf; Path=/; Secure"]
        func historyClient(_ pages: [MockTransport.Reply]) async throws -> (PandoraClient, MockTransport) {
            let transport = MockTransport([
                .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user)
            ] + pages)
            let client = PandoraClient(transport: transport, defaults: testDefaults)
            try await client.login(email: "fixture", password: "fixture")
            return (client, transport)
        }
        let (withHistory, historyTransport) = try await historyClient([
            .init(method: "HEAD", data: Data(), headers: csrfHeaders),
            .init(method: historyPath, data: try json(["totalStations": 4, "index": 0, "stations": [
                ["stationId": "old", "lastPlayed": "2025-01-01T12:00:00-08:00"],
                ["stationId": "recent", "lastPlayed": "2026-10-20T09:30:01.123-07:00"]]])),
            .init(method: historyPath, data: try json(["totalStations": 4, "index": 2, "stations": [
                ["stationId": "never", "lastPlayed": NSNull()], ["stationId": "bad", "lastPlayed": "invalid"]]]))
        ])
        let history = try await withHistory.stationHistory()
        try check(history.count == 2 && history["recent"]! > history["old"]!, "Parse fractional/timezone dates; ignore null and invalid timestamps")
        let historyRequests = await historyTransport.recorded()
        let webRequests = Array(historyRequests.dropFirst(3))
        try check(webRequests.count == 2 && webRequests.allSatisfy {
            $0.value(forHTTPHeaderField: "X-AuthToken") == "user+/=&?" &&
            $0.value(forHTTPHeaderField: "X-CsrfToken") == "test-csrf" &&
            $0.value(forHTTPHeaderField: "Cookie") == "csrftoken=test-csrf" &&
            $0.url?.host == "www.pandora.com" && $0.url?.scheme == "https"
        }, "Web metadata reuses legacy token with matching CSRF cookie/header on fixed HTTPS host")
        let pageBody = try JSONSerialization.jsonObject(with: webRequests[1].httpBody!) as! [String: Int]
        try check(pageBody["startIndex"] == 2 && pageBody["pageSize"] == 250, "Paginate using received station count")
        let fixtures = [
            PandoraStation(stationToken: "never", stationName: "A"),
            PandoraStation(stationToken: "old", stationName: "B", lastPlayedAt: history["old"]),
            PandoraStation(stationToken: "recent", stationName: "Z", lastPlayedAt: history["recent"]),
            PandoraStation(stationToken: "tie", stationName: "C", lastPlayedAt: history["old"])
        ]
        try check(StationOrder.recentlyPlayed.sorted(fixtures).map(\.id) == ["recent", "old", "tie", "never"], "Recent first, names break ties, missing dates last")
        try check(StationOrder.nameAscending.sorted(fixtures).map(\.id) == ["never", "old", "tie", "recent"], "Existing name order unaffected by history")
        // Website auth failures must not invalidate the legacy playback session.
        let (unavailable, _) = try await historyClient( [
            .init(method: "HEAD", data: Data(), headers: csrfHeaders),
            .init(method: historyPath, data: Data(), status: 401),
            .init(method: "station.getPlaylist", data: playlist)
        ])
        do { _ = try await unavailable.stationHistory(); try check(false, "Expected website failure") }
        catch let error as PandoraError { try check(error == .http(401), "Metadata auth failure stays ancillary") }
        try check(try await unavailable.playlist(station: "station-1").count == 2, "Legacy playback survives website auth failure")
        for badPage: [String: Any] in [
            ["totalStations": 2, "index": 0, "stations": []],
            ["totalStations": 1, "index": 1, "stations": [["stationId": "wrong-page"]]],
            ["totalStations": 2, "index": 0, "stations": [["stationId": "duplicate"], ["stationId": "duplicate"]]],
            ["errorCode": 1001]
        ] {
            let (broken, _) = try await historyClient( [
                .init(method: "HEAD", data: Data(), headers: csrfHeaders),
                .init(method: historyPath, data: try json(badPage))
            ])
            do { _ = try await broken.stationHistory(); try check(false, "Reject incomplete/repeated/error pages") }
            catch let error as PandoraError { try check(error == .malformed, "Reject incomplete/repeated/error pages") }
        }
        let catalogPath = "/api/v4/catalog/getDetails"
        let lyricsPath = "/api/v4/catalog/getFullLyricsV2"
        let fullLyrics = "First fixture line\n\nSecond fixture stanza\nLast fixture line"
        let fullBio = "<p>" + String(repeating: "Complete &amp; unabridged artist biography. ", count: 300) + "</p><p>Final paragraph &#x1F3B5;</p>"
        let catalogResponse = try json([
            "annotations": ["TR:1": ["name": "Fixture song", "artistId": "AR:1", "icon": ["artUrl": "images/fixture/_500W_500H.jpg"]]],
            "trackDetails": ["pandoraId": "TR:1", "lyricData": ["lyricSnippet": "Preview only"]]
        ])
        let artistResponse = try json(["annotations": ["AR:1": ["icon": ["artUrl": "https://images.example.com/artist.jpg"]]], "artistDetails": ["bio": fullBio]])
        let metadataTrack = PandoraTrack(token: "fixture", title: "Fixture song", artist: "Fixture artist", album: "Fixture album", url: URL(string: "https://audio.example.com/unused")!, catalogID: "TR:1")
        let (metadataClient, metadataTransport) = try await historyClient([
            .init(method: "HEAD", data: Data(), headers: csrfHeaders),
            .init(method: catalogPath, data: catalogResponse),
            .init(method: lyricsPath, data: try json(["lyricText": fullLyrics, "credits": "Fixture lyric credit", "trackPandoraId": "TR:1"])),
            .init(method: catalogPath, data: artistResponse)
        ])
        let metadata = try await metadataClient.songInfo(for: PandoraHistorySong(metadataTrack))
        try check(metadata.lyrics == fullLyrics && metadata.lyricsCredit?.contains("Fixture lyric credit") == true, "Use complete lyrics with stanza breaks and credits, never the preview")
        try check(metadata.biography?.count ?? 0 > 10000 && metadata.biography?.hasSuffix("Final paragraph 🎵") == true && metadata.biography?.contains("&amp;") == false, "Preserve the whole biography while decoding inert HTML and Unicode entities")
        try check(metadata.albumArtworkURL?.host == "content-images.p-cdn.com" && metadata.artistArtworkURL?.lastPathComponent == "artist.jpg", "Catalog supplies large album and artist artwork")
        try check(PandoraClient.catalogArtworkURL("../private") == nil && PandoraClient.catalogArtworkURL("//evil.example/image.jpg") == nil, "Only catalog image paths resolve relative to the fixed image CDN")
        try check(!metadata.hadLoadingFailure, "Complete metadata has no partial failure")
        let cachedMetadata = try await metadataClient.songInfo(for: metadataTrack)
        let metadataRequests = await metadataTransport.recorded()
        try check(cachedMetadata == metadata && metadataRequests.count == 6, "Revisiting the same catalog song uses the session cache")
        let lyricBody = try JSONSerialization.jsonObject(with: metadataRequests[4].httpBody!) as! [String: Any]
        try check(lyricBody["trackPandoraId"] as? String == "TR:1" && lyricBody["returnExplicit"] as? Bool == false, "Request full lyrics by canonical ID with the account's content-filter policy")
        try check(metadataRequests.dropFirst(2).allSatisfy { $0.httpMethod == "HEAD" || $0.value(forHTTPHeaderField: "X-AuthToken") == "user+/=&?" }, "Song metadata reuses the existing login without a second authentication")
        try check(PandoraClient.catalogTrackID("https://www.pandora.com/artist/a/b/song/TRabc123") == "TRabc123" && PandoraClient.catalogTrackID("S123") == "TR:123" && PandoraClient.catalogTrackID("https://evil.example/song/TRabc123") == nil, "Keep catalog identity from trusted Pandora track URLs or music IDs")
        try check(PandoraClient.catalogText("<p>A &amp; B<br>Next</p><script>ignore this</script><p>End</p>") == "A & B\nNext\nEnd", "Biography markup becomes plain text without active content")
        let (partialClient, _) = try await historyClient([
            .init(method: "HEAD", data: Data(), headers: csrfHeaders),
            .init(method: catalogPath, data: catalogResponse),
            .init(method: lyricsPath, data: Data(), status: 403),
            .init(method: catalogPath, data: artistResponse),
            .init(method: "station.getPlaylist", data: playlist)
        ])
        let partial = try await partialClient.songInfo(for: metadataTrack)
        try check(partial.lyrics == nil && partial.biography != nil && partial.hadLoadingFailure, "Lyrics failure keeps the full artist bio and allows retry")
        try check(try await partialClient.playlist(station: "station-1").count == 2, "Metadata authorization failure leaves legacy playback connected")
        let (noLyricsClient, _) = try await historyClient([
            .init(method: "HEAD", data: Data(), headers: csrfHeaders),
            .init(method: catalogPath, data: catalogResponse),
            .init(method: lyricsPath, data: Data("null".utf8)),
            .init(method: catalogPath, data: artistResponse)
        ])
        let noLyrics = try await noLyricsClient.songInfo(for: metadataTrack)
        try check(noLyrics.lyrics == nil && !noLyrics.hadLoadingFailure && noLyrics.biography != nil, "Absent full lyrics do not masquerade as the preview or hide the biography")
        var noCatalogID = metadataTrack; noCatalogID.catalogID = nil
        let searchPath = "/api/v3/sod/search"
        let (searchMetadataClient, searchMetadataTransport) = try await historyClient([
            .init(method: "HEAD", data: Data(), headers: csrfHeaders),
            .init(method: searchPath, data: try json(["results": ["TR:wrong", "TR:1"], "annotations": [
                "TR:wrong": ["name": "Fixture song", "artistName": "Cover artist", "albumName": "Fixture album"],
                "TR:1": ["name": "Fixture song", "artistName": "Fixture artist", "albumName": "Fixture album"]
            ]])),
            .init(method: catalogPath, data: catalogResponse),
            .init(method: lyricsPath, data: try json(["lyricText": fullLyrics])),
            .init(method: catalogPath, data: artistResponse)
        ])
        let searchedMetadata = try await searchMetadataClient.songInfo(for: noCatalogID)
        try check(searchedMetadata.lyrics == fullLyrics, "Resolve legacy tracks without a catalog ID by matching artist, song, and album")
        let searchRequests = await searchMetadataTransport.recorded()
        let resolvedBody = try JSONSerialization.jsonObject(with: searchRequests[4].httpBody!) as! [String: Any]
        try check(resolvedBody["pandoraId"] as? String == "TR:1", "Reject similarly titled cover artists during metadata lookup")
        metadataClient.logout()
        do { _ = try await metadataClient.songInfo(for: metadataTrack); try check(false, "Metadata cannot outlive login") }
        catch let error as PandoraError { try check(error == .signedOut, "Signing out clears access to cached metadata") }
        // Hermes parity: genres, snooze, configurable quality and subscriber profiles.
        let qualitySuite = "Mercury.PandoraQuality.\(UUID().uuidString)"
        let qualityDefaults = UserDefaults(suiteName: qualitySuite)!
        defer { qualityDefaults.removePersistentDomain(forName: qualitySuite) }
        let extraPlaylist = try ok(["items": [["trackToken": "quality", "songName": "Quality",
            "artistDetailUrl": "https://www.pandora.com/artist/AR1", "albumDetailUrl": "https://www.pandora.com/album/AL1",
            "additionalAudioUrl": ["https://audio.test/low.aac", "https://audio.test/medium.aac", "https://audio.test/high.mp3"],
            "audioUrlMap": ["highQuality": ["audioUrl": "https://audio.test/subscriber.mp3"]]]]])
        for (quality, suffix) in [("high", "/high.mp3"), ("medium", "/medium.aac"), ("low", "/low.aac")] {
            qualityDefaults.set(quality, forKey: "audioQuality")
            let wire = MockTransport([.init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
                .init(method: "station.getPlaylist", data: extraPlaylist)])
            let qualityClient = PandoraClient(transport: wire, defaults: qualityDefaults)
            try await qualityClient.login(email: "fixture", password: "fixture")
            let batch = try await qualityClient.playlist(station: "one")
            try check(batch.first?.url.path == suffix, "User quality preference selects the matching extra audio format")
            try check(batch.first?.artistURL?.host == "www.pandora.com" && batch.first?.albumURL != nil, "Artist/album web links survive decoding")
            let sent = await wire.recorded()
            try check(try decodeBody(sent[2])["additionalAudioUrl"] as? String == "HTTP_32_AACPLUS_ADTS,HTTP_64_AACPLUS_ADTS,HTTP_128_MP3", "Ask for Hermes-compatible additional formats")
        }
        let repeatedGenres = [
            PandoraGenreCategory(categoryName: "Studying", stations: [.init(stationToken: "ambient", stationName: "Electronic Ambient"), .init(stationToken: "", stationName: "Invalid")]),
            PandoraGenreCategory(categoryName: "Wind-Down", stations: [.init(stationToken: "ambient", stationName: "Electronic Ambient"), .init(stationToken: "other", stationName: "Electronic Ambient")]),
            PandoraGenreCategory(categoryName: "Studying", stations: [.init(stationToken: "ambient", stationName: "Electronic Ambient")])
        ]
        let ambientMatches = PandoraGenreCategory.search(repeatedGenres, query: "  AMBIENT  ")
        try check(ambientMatches.map(\.id) == ["ambient", "other"], "Genre results have unique station IDs even across repeated categories")
        try check(ambientMatches[0].artist == "Studying · Wind-Down", "A merged genre retains every category without repeating category names")
        try check(PandoraGenreCategory.search(repeatedGenres, query: "wind-down").count == 2,
            "Filtering by any category still finds merged stations")
        try check(PandoraGenreCategory.search(repeatedGenres, query: "").count == 2,
            "Unfiltered genres also deduplicate seed tokens and reject empty tokens without merging distinct same-name stations")
        let genreWire = MockTransport([.init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: user),
            .init(method: "station.getGenreStations", data: try ok(["categories": [["categoryName": "Jazz", "stations": [["stationToken": "G1", "stationName": "Piano Jazz"]]]]])),
            .init(method: "user.sleepSong", data: try ok([:]))])
        let genreClient = PandoraClient(transport: genreWire, defaults: testDefaults)
        try await genreClient.login(email: "fixture", password: "fixture")
        try check(try await genreClient.genreStations().first?.stations.first?.stationToken == "G1", "Decode category and genre station token")
        try await genreClient.tiredOfSong(track: "tired-track")
        let genreRequests = await genreWire.recorded()
        try check(try decodeBody(genreRequests[3])["trackToken"] as? String == "tired-track", "Snooze uses user.sleepSong with the current track token")
        try check(!PandoraRecoveringTransport.canReplay(genreRequests[3]), "Song snooze mutations are never automatically replayed")
        let subscriberUser = try ok(["userId": "subscriber", "userAuthToken": "sub-token", "isSubscriber": true])
        let desktopSync = hex(try PandoraCipher.crypt(Data("xxxx1700000000".utf8), key: "U#IO$RZPAB%VX2", encrypt: true))
        let desktopPartner = try ok(["partnerId": "43", "partnerAuthToken": "desktop-partner", "syncTime": desktopSync])
        let subscriberWire = MockTransport([.init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: subscriberUser),
            .init(method: "auth.partnerLogin", data: desktopPartner), .init(method: "auth.userLogin", data: subscriberUser),
            .init(method: "station.getPlaylist", data: extraPlaylist)])
        qualityDefaults.set("high", forKey: "audioQuality")
        let subscriberClient = PandoraClient(transport: subscriberWire, defaults: qualityDefaults)
        try await subscriberClient.login(email: "fixture", password: "fixture")
        try check(subscriberClient.isSubscriber, "Decode subscriber entitlement")
        let subscriberBatch = try await subscriberClient.playlist(station: "one")
        try check(subscriberBatch.first?.url.path == "/subscriber.mp3", "Subscriber profile prefers the high-quality stream map")
        let subscriberRequests = await subscriberWire.recorded()
        try check(subscriberRequests[2].url?.host == "internal-tuner.pandora.com", "Subscriber partner uses the desktop endpoint")
        let subBody = try PandoraCipher.crypt(PandoraCipher.decodeHex(String(decoding: subscriberRequests[3].httpBody!, as: UTF8.self)), key: "2%3WCL*JU$MP]4", encrypt: false)
        try check(String(decoding: subBody, as: UTF8.self).contains("fixture"), "Subscriber login uses the correct profile encryption key")
        let rejectedSubscriber = MockTransport([.init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: subscriberUser),
            .init(method: "auth.partnerLogin", data: try failure(1034)),
            .init(method: "auth.partnerLogin", data: partner), .init(method: "auth.userLogin", data: subscriberUser),
            .init(method: "user.getStationList", data: stations)])
        let fallbackClient = PandoraClient(transport: rejectedSubscriber, defaults: testDefaults)
        try await fallbackClient.login(email: "fixture", password: "fixture")
        try check(try await fallbackClient.stations().count == 1, "Rejected desktop profile falls back to working login without a retry loop")
        print("Passed \(checks) native Pandora checks (no real user credentials)")
        if let argument = CommandLine.arguments.firstIndex(of: "--partner-response"), CommandLine.arguments.indices.contains(argument + 1) {
            let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[argument + 1]))
            let response = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let result = response?["result"] as? [String: Any]
            try check(response?["stat"] as? String == "ok", "Live partner envelope")
            try check(!(result?["partnerAuthToken"] as? String ?? "").isEmpty, "Live partner token returned")
            guard let encryptedTime = result?["syncTime"] as? String else { throw PandoraError.malformed }
            let serverTime = try PandoraCipher.syncTime(encryptedTime)
            try check(abs(Double(serverTime) - Date().timeIntervalSince1970) < 3600, "Live partner sync decryption")
            print("Live partner response validated and syncTime decrypted; no user login sent")
        }
        if CommandLine.arguments.contains("--live-partner") {
            let probe = PartnerProbe()
            let live = PandoraClient(transport: probe, defaults: testDefaults)
            do { try await live.login(email: "not-transmitted", password: "not-transmitted") }
            catch {
                guard await probe.reachedUserLogin() else { throw error }
            }
            try check(await probe.reachedUserLogin(), "Live partner login and sync decryption")
            print("Live Pandora partner handshake and sync decryption passed; no user login sent")
        }
    }
}
