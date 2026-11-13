import Foundation

@main
struct RadioSessionChecks {
    @MainActor static func main() async throws {
        let test = RadioAssertions()
        let api = RadioTestAPI()
        var clock = Date(timeIntervalSince1970: 1_700_000_000)
        let session = RadioSession(pandora: api, now: { clock })
        var played: [String] = []
        var stops = 0
        var errors = 0
        var loginRequests = 0
        session.onEvent = {
            switch $0 {
            case .play(let track): played.append(track.token)
            case .stopAudio: stops += 1
            case .failure: errors += 1
            case .requestLogin: loginRequests += 1
            }
        }
        var authenticated = 0
        session.signIn(email: "  listener@example.com\n", password: "fixture") { authenticated += 1 }
        try await test.wait("login", until: { !session.state.isLoggingIn })
        try test.check(session.state.connected && session.state.stations.count == 2 && authenticated == 1, "Login loads stations before reporting authentication")
        try test.check(api.loginEmail == "listener@example.com", "Trim login email")
        try test.check(played.isEmpty && session.state.stationToken == nil, "Login does not automatically start audio")
        session.next()
        try await test.wait("first track", until: { played.count == 1 })
        try test.check(played == ["one-1"] && session.state.station == "First", "Play without selection chooses the first station")
        session.next()
        try await test.wait("cached track", until: { played.count == 2 })
        try test.check(played.last == "one-2" && api.playlistCalls.count == 1, "Advance through a cached batch")
        session.next()
        try await test.wait("refill", until: { played.count == 3 })
        try test.check(api.playlistCalls.count == 2, "Refill an exhausted queue")
        clock = clock.addingTimeInterval(901)
        session.next()
        try await test.wait("expired queue", until: { played.count == 4 })
        try test.check(played.last == "one-1" && api.playlistCalls.count == 3, "Discard cached URLs after fifteen minutes")
        session.rateCurrentTrack(positive: true)
        try await test.wait("positive rating", until: { !session.state.isRating })
        try test.check(session.state.liked && played.count == 4 && api.ratings.last?.0 == "one-1", "Like current song without advancing")
        session.rateCurrentTrack(positive: false)
        try await test.wait("negative rating", until: { played.count == 5 })
        try test.check(played.last == "one-1" && api.playlistCalls.count == 4 && !session.state.liked && api.ratings.last?.2 == false, "Successful dislike discards the batch and fetches new recommendations once")
        api.ratingFailure = PandoraError.transport
        session.rateCurrentTrack(positive: false)
        try await test.wait("rating failure", until: { !session.state.isRating })
        try test.check(errors == 1 && played.count == 5 && session.state.connected, "Failed dislike does not skip or disconnect")
        api.ratingFailure = nil
        session.selectStation(token: "two")
        try await test.wait("station switch", until: { played.count == 6 })
        try test.check(played.last == "two-1" && api.playlistCalls.last == "two", "Station change discards the previous queue")
        api.stationList = [PandoraStation(stationToken: "two", stationName: "Renamed")]
        session.refreshStations()
        try await test.wait("refresh", until: { !session.state.isRefreshingStations })
        try test.check(session.state.stations.first?.stationName == "Renamed" && played.count == 6, "Refreshing stations leaves playback alone")

        // An old station's response must not replace a more recent selection.
        api.delayPlaylist = true
        session.selectStation(token: "two")
        try await test.wait("delayed playlist", until: { api.pendingPlaylist != nil })
        let oldReply = api.pendingPlaylist!; api.pendingPlaylist = nil
        api.delayPlaylist = false
        session.selectStation(token: "two")
        try await test.wait("new selection", until: { played.count == 7 })
        oldReply.resume(returning: api.tracks("stale"))
        // A main-actor yield allows the resumed request to attempt state publication.
        try await Task.sleep(for: .milliseconds(10))
        try test.check(played.count == 7 && session.state.currentTrack?.token == "two-1", "Ignore stale playlist responses after reselection")

        api.delayPlaylist = true
        session.selectStation(token: "two")
        try await test.wait("paused load", until: { api.pendingPlaylist != nil })
        session.cancelLoading()
        api.pendingPlaylist!.resume(returning: api.tracks("late")); api.pendingPlaylist = nil
        try await Task.sleep(for: .milliseconds(10))
        try test.check(!session.state.isLoading && played.count == 7, "Pause during load prevents late autoplay")

        api.delayPlaylist = false; api.playlistFailure = PandoraError.api(1001)
        session.next()
        try await test.wait("expiry", until: { !session.state.connected })
        try test.check(session.state.stations.isEmpty && session.state.currentTrack == nil && session.state.stationToken == nil && loginRequests == 1, "Session expiry clears playback/session state and requests login")
        try test.check(errors == 2 && stops > 0, "Expiry surfaces an error and stops audio")
        session.next()
        try test.check(loginRequests == 2, "Play while signed out requests login")

        api.playlistFailure = nil; api.emptyPlaylist = true
        session.signIn(email: "fixture", password: "fixture")
        try await test.wait("relogin", until: { !session.state.isLoggingIn })
        session.next()
        try await test.wait("empty playlist", until: { !session.state.isLoading })
        try test.check(errors == 3 && session.state.connected, "Empty playlist fails without hanging or expiring the session")
        api.delayStations = true
        session.refreshStations()
        try await test.wait("delayed refresh", until: { api.pendingStations != nil })
        session.signOut()
        api.pendingStations!.resume(returning: api.stationList); api.pendingStations = nil
        try await Task.sleep(for: .milliseconds(10))
        try test.check(session.state.stations.isEmpty && !session.state.connected && !session.state.isRefreshingStations, "Late refresh cannot repopulate a signed-out session")
        api.delayStations = false; api.delayLogin = true
        session.signIn(email: "fixture", password: "fixture") { authenticated += 1 }
        try await test.wait("delayed login", until: { api.pendingLogin != nil })
        session.cancelLogin()
        api.pendingLogin!.resume(); api.pendingLogin = nil
        try await Task.sleep(for: .milliseconds(10))
        try test.check(!session.state.connected && !session.state.isLoggingIn && authenticated == 1, "Cancelled login cannot reconnect or persist credentials")
        // History is independent of playback generations and account lifetime.
        let historyAPI = RadioTestAPI()
        historyAPI.delayHistory = true
        var historyClock = Date(timeIntervalSince1970: 1_700_000_000)
        let historySession = RadioSession(pandora: historyAPI, historyNow: { historyClock })
        var historyPlays = 0
        var historyErrors = 0
        historySession.onEvent = { event in
            if case .play = event { historyPlays += 1 }
            if case .failure = event { historyErrors += 1 }
        }
        historySession.signIn(email: "fixture", password: "fixture")
        try await test.wait("history request", until: { historyAPI.pendingHistory != nil })
        try test.check(historySession.state.connected && !historySession.state.isLoggingIn, "History does not block login")
        let loginHistory = historyAPI.pendingHistory!; historyAPI.pendingHistory = nil
        historyAPI.delayHistory = false
        historyAPI.history = ["one": Date(timeIntervalSince1970: 100)]
        historySession.selectStation(0)
        try test.check(historySession.state.stations[0].lastPlayedAt == historyClock, "Choosing a station updates Recently Played immediately, before playlist or history replies")
        try await test.wait("play with history", until: { historyPlays == 1 && historySession.state.historyStatus == .available })
        loginHistory.resume(returning: ["two": Date(timeIntervalSince1970: 200)])
        try await Task.sleep(for: .milliseconds(10))
        try test.check(historySession.state.stations[0].lastPlayedAt == historyClock && historySession.state.stations[1].lastPlayedAt == nil, "Stale server history cannot replace the station's new local play time")
        historyClock = historyClock.addingTimeInterval(1)
        historySession.selectStation(token: "two")
        try test.check(StationOrder.recentlyPlayed.sorted(historySession.state.stations).map(\.id) == ["two", "one"], "A newly chosen station moves above the previous station immediately")
        try await test.wait("second station history", until: { historyPlays == 2 && historySession.state.historyStatus == .available })
        try test.check(StationOrder.recentlyPlayed.sorted(historySession.state.stations).first?.id == "two", "The selected station stays first after delayed server history refresh")
        historyAPI.historyFailure = PandoraError.api(1001)
        historySession.refreshStations()
        try await test.wait("history unavailable", until: { historySession.state.historyStatus == .unavailable })
        try test.check(historySession.state.connected && historySession.state.currentTrack?.token == "two-1" && historyPlays == 2 && historyErrors == 0, "History failures do not expire login, change track, or raise playback alerts")
        try test.check(historySession.state.stations.first(where: { $0.id == "two" })?.lastPlayedAt == historyClock, "Refreshing the station list preserves local recency even when server history fails")
        historyAPI.historyFailure = nil; historyAPI.delayHistory = true
        historySession.refreshStations()
        try await test.wait("late history", until: { historyAPI.pendingHistory != nil })
        let staleHistory = historyAPI.pendingHistory!; historyAPI.pendingHistory = nil
        historySession.signOut()
        historyAPI.delayHistory = false; historyAPI.history = ["two": Date(timeIntervalSince1970: 300)]
        historySession.signIn(email: "other-account", password: "fixture")
        try await test.wait("new account history", until: { historySession.state.historyStatus == .available })
        staleHistory.resume(returning: ["one": Date(timeIntervalSince1970: 400)])
        try await Task.sleep(for: .milliseconds(10))
        try test.check(historySession.state.stations[0].lastPlayedAt == nil && historySession.state.stations[1].lastPlayedAt == historyAPI.history["two"], "Late account history cannot cross sign-out and login")
        let songAPI = RadioTestAPI()
        let songSession = RadioSession(pandora: songAPI)
        songSession.signIn(email: "fixture", password: "fixture")
        try await test.wait("song history login", until: { songSession.state.connected })
        songSession.selectStation(token: "one")
        try await test.wait("song history first track", until: { songSession.state.currentTrack != nil })
        songSession.recordPlaybackStarted()
        songSession.recordPlaybackStarted()
        try test.check(songSession.state.playbackHistory.count == 1, "A playback occurrence is recorded once")
        songSession.next()
        songSession.recordPlaybackStarted()
        songSession.selectStation(token: "two")
        try await test.wait("song history station switch", until: { songSession.state.currentTrack?.token == "two-1" })
        songSession.recordPlaybackStarted()
        try test.check(songSession.state.playbackHistory.map(\.station) == ["First", "First", "Second"], "Song history spans tracks and station changes in play order")
        songSession.selectStation(token: "one")
        try await test.wait("repeat song", until: { songSession.state.currentTrack?.token == "one-1" })
        songSession.recordPlaybackStarted()
        let songHistory = songSession.state.playbackHistory
        try test.check(songHistory.count == 4 && songHistory[0].track.token == songHistory[3].track.token && songHistory[0].id != songHistory[3].id, "A repeated song is a new history entry, with a unique identity")
        songSession.signOut()
        songSession.recordPlaybackStarted()
        try test.check(songSession.state.playbackHistory.isEmpty, "Sign-out clears history and ignores late playback reports")
        songSession.signIn(email: "other-account", password: "fixture")
        try await test.wait("fresh history session", until: { songSession.state.connected })
        try test.check(songSession.state.playbackHistory.isEmpty, "A new login begins with empty song history")
        let managementAPI = RadioTestAPI()
        let management = RadioSession(pandora: managementAPI)
        var managementStops = 0
        management.onEvent = { if case .stopAudio = $0 { managementStops += 1 } }
        management.signIn(email: "fixture", password: "fixture")
        try await test.wait("station management login", until: { management.state.connected })
        management.selectStation(token: "one")
        try await test.wait("station management track", until: { management.state.currentTrack != nil })
        let playingID = management.state.playbackID
        let stopsBeforeManagement = managementStops
        let seeds = try await management.searchStationSeeds("Artist")
        try test.check(seeds.first?.musicToken == "artist-one" && managementAPI.seedSearches == ["Artist"], "Station creation searches for artist or song seeds")
        let createdArt = URL(string: "https://images.example.com/created.jpg")!
        managementAPI.stationList.append(PandoraStation(stationToken: "created", stationName: "New Station", artworkURL: createdArt))
        let createdStation = try await management.createStation(musicToken: seeds[0].musicToken)
        try test.check(management.state.stations.contains(where: { $0.id == createdStation.id }) && managementAPI.createdSeeds == ["artist-one"], "Creating a station updates the station list")
        try test.check(createdStation.artworkURL == createdArt && management.state.stations.first(where: { $0.id == "created" })?.artworkURL == createdArt,
            "Creation fetches station artwork and publishes it immediately without restarting")
        try test.check(management.state.playbackID == playingID && managementStops == stopsBeforeManagement, "Searching and adding a station leave playback running")
        managementAPI.stationList.append(PandoraStation(stationToken: "song-created", stationName: "Song Station", artworkURL: createdArt))
        let historyStation = try await management.createStation(trackToken: "older-history-track")
        try test.check(managementAPI.createdTrackTokens == ["older-history-track"] && management.state.stations.contains(where: { $0.id == historyStation.id }),
            "Creating from history uses the chosen song and immediately updates the station list")
        try test.check(management.state.playbackID == playingID && managementStops == stopsBeforeManagement,
            "Song station creation waits for the UI to explicitly switch playback")
        try test.check(historyStation.artworkURL == createdArt, "Song-based station creation also loads art immediately")
        managementAPI.stationFailure = PandoraError.transport
        let noArtStation = try await management.createStation(trackToken: "art-unavailable")
        try test.check(noArtStation.artworkURL == createdArt, "Recreating an existing station preserves its artwork even if the network is unavailable")
        try await management.deleteStation(token: noArtStation.id)
        let missingArtStation = try await management.createStation(trackToken: "fresh-without-art")
        try test.check(missingArtStation.artworkURL == nil && management.state.stations.contains(where: { $0.id == missingArtStation.id }),
            "A failed artwork fetch does not turn successful creation into an error")
        managementAPI.stationFailure = nil
        managementAPI.mutationFailure = PandoraError.transport
        do { _ = try await management.createStation(trackToken: "rejected-track"); try test.check(false, "Expected song station failure") }
        catch PandoraError.transport {}
        try test.check(management.state.playbackID == playingID && management.state.stations.filter { $0.id == historyStation.id }.count == 1,
            "A rejected song station leaves playback and the station list intact")
        managementAPI.mutationFailure = nil
        try await management.renameStation(token: "one", name: "  New name  ")
        try test.check(management.state.stations.first?.stationName == "New name" && management.state.station == "New name" && management.state.playbackID == playingID,
            "Renaming trims the name and updates the list and current station without restarting playback")
        do { try await management.renameStation(token: "one", name: " \n "); try test.check(false, "Reject empty station names") }
        catch PandoraError.invalidInput {} // Validation must happen before making a request.
        try test.check(managementAPI.renamedStations.count == 1, "An empty station name never reaches Pandora")
        managementAPI.mutationFailure = PandoraError.transport
        do { try await management.deleteStation(token: "two"); try test.check(false, "Expected delete failure") } catch PandoraError.transport {}
        try test.check(management.state.stations.contains(where: { $0.id == "two" }) && management.state.playbackID == playingID, "A failed delete leaves stations and playback intact")
        managementAPI.mutationFailure = nil
        try await management.deleteStation(token: "two")
        try test.check(!management.state.stations.contains(where: { $0.id == "two" }) && management.state.playbackID == playingID && managementStops == stopsBeforeManagement,
            "Removing an unplayed station leaves the current track running")
        managementAPI.delayStations = true
        management.refreshStations()
        try await test.wait("management refresh race", until: { managementAPI.pendingStations != nil })
        try await management.renameStation(token: "one", name: "Latest name")
        managementAPI.pendingStations!.resume(returning: managementAPI.stationList); managementAPI.pendingStations = nil
        try await test.wait("management refresh complete", until: { !management.state.isRefreshingStations })
        try test.check(management.state.stations.first?.stationName == "Latest name" && management.state.stations.contains(where: { $0.id == "created" }), "An older station refresh cannot undo a successful edit or creation")
        managementAPI.delayStations = false
        try await management.deleteStation(token: "one")
        try test.check(management.state.currentTrack == nil && management.state.stationToken == nil && management.state.connected && managementStops == stopsBeforeManagement + 1,
            "Removing the playing station stops it after Pandora confirms deletion and keeps the account connected")
        management.selectStation(token: "created")
        try await test.wait("existing created station playback", until: { management.state.currentTrack != nil })
        let createdRecency = management.state.stations.first(where: { $0.id == "created" })?.lastPlayedAt
        let existingPlaybackID = management.state.playbackID
        _ = try await management.createStation(musicToken: "same-seed")
        try test.check(management.state.stations.filter { $0.id == "created" }.count == 1
            && management.state.stations.first(where: { $0.id == "created" })?.lastPlayedAt == createdRecency
            && management.state.playbackID == existingPlaybackID, "An existing station returned by creation keeps its recency and playback without duplicating the row")
        // The next login represents a different account without these stations.
        managementAPI.stationList.removeAll { $0.id == "created" || $0.id == "song-created" }
        managementAPI.delayMutation = true
        let delayedCreate = Task { try await management.createStation(musicToken: "late-seed") }
        try await test.wait("late station creation", until: { managementAPI.pendingMutation != nil })
        let reply = managementAPI.pendingMutation!; managementAPI.pendingMutation = nil
        management.signOut()
        management.signIn(email: "other", password: "fixture")
        try await test.wait("new management account", until: { management.state.connected })
        reply.resume()
        do { _ = try await delayedCreate.value; try test.check(false, "Expected stale creation cancellation") } catch is CancellationError {}
        try test.check(!management.state.stations.contains(where: { $0.id == "created" }), "A creation reply from a previous account cannot change the current account")
        managementAPI.stationList.append(PandoraStation(stationToken: "mix", stationName: "Shuffle", isQuickMix: true, allowsRename: false))
        management.refreshStations()
        try await test.wait("QuickMix station list", until: { !management.state.isRefreshingStations })
        let deletesBeforeQuickMix = managementAPI.deletedStations.count
        do { try await management.deleteStation(token: "mix"); try test.check(false, "Reject removing QuickMix") } catch PandoraError.invalidInput {}
        do { try await management.renameStation(token: "mix", name: "Rename"); try test.check(false, "Reject renaming QuickMix") } catch PandoraError.invalidInput {}
        try test.check(managementAPI.deletedStations.count == deletesBeforeQuickMix && management.state.stations.contains(where: { $0.id == "mix" }), "Shuffle/QuickMix cannot be removed or renamed")
        managementAPI.delayMutation = false; managementAPI.mutationFailure = PandoraError.api(1001)
        do { try await management.renameStation(token: "one", name: "Expired"); try test.check(false, "Expected expired login") } catch PandoraError.api(1001) {}
        try test.check(!management.state.connected && management.state.stations.isEmpty, "Station actions handle login expiry consistently with playback")
        let editorAPI = RadioTestAPI()
        editorAPI.stationList += [PandoraStation(stationToken: "restricted", stationName: "Restricted", allowsAddMusic: false),
                                 PandoraStation(stationToken: "mix", stationName: "Shuffle", isQuickMix: true)]
        let editing = RadioSession(pandora: editorAPI)
        editing.signIn(email: "fixture", password: "fixture")
        try await test.wait("full editor login", until: { editing.state.connected })
        editing.selectStation(token: "one")
        try await test.wait("full editor playing", until: { editing.state.currentTrack != nil })
        let editingPlaybackID = editing.state.playbackID
        let stationInfo = try await editing.stationDetails(token: "two")
        try test.check(stationInfo.station.id == "two" && editorAPI.detailsRequests == ["two"], "Editor loads the selected station independently of the playing station")
        let seed = try await editing.addStationSeed(token: "two", musicToken: "selected-seed")
        try await editing.removeStationSeed(token: "two", id: seed.id)
        try await editing.removeStationFeedback(token: "two", id: "feedback-id")
        try test.check(editorAPI.addedSeeds.first?.0 == "two" && editorAPI.addedSeeds.first?.1 == "selected-seed"
            && editorAPI.removedSeeds == ["added-seed"] && editorAPI.removedFeedback == ["feedback-id"], "Editor actions send the selected seed and feedback identities")
        try test.check(editing.state.playbackID == editingPlaybackID && editing.state.stationToken == "one", "Reading details, adding/removing seeds, and clearing ratings preserve playback")
        do { _ = try await editing.addStationSeed(token: "restricted", musicToken: "seed"); try test.check(false, "Reject restricted variety") } catch PandoraError.invalidInput {}
        do { try await editing.removeStationSeed(token: "restricted", id: "seed"); try test.check(false, "Reject restricted seed removal") } catch PandoraError.invalidInput {}
        do { try await editing.removeStationFeedback(token: "mix", id: "feedback"); try test.check(false, "Reject QuickMix editing") } catch PandoraError.invalidInput {}
        try test.check(editorAPI.addedSeeds.count == 1 && editorAPI.removedSeeds.count == 1 && editorAPI.removedFeedback.count == 1, "Restricted variety and QuickMix edits never send a mutation")
        editorAPI.detailsFailure = PandoraError.transport
        do { _ = try await editing.stationDetails(token: "two"); try test.check(false, "Expected editor load error") } catch PandoraError.transport {}
        editorAPI.mutationFailure = PandoraError.transport
        do { try await editing.removeStationFeedback(token: "two", id: "failed"); try test.check(false, "Expected editor mutation failure") } catch PandoraError.transport {}
        try test.check(editing.state.connected && editing.state.playbackID == editingPlaybackID, "Editor load/write errors do not interrupt playback or expire a valid login")
        editorAPI.detailsFailure = nil; editorAPI.mutationFailure = nil
        editorAPI.editorDetails = PandoraStationDetails(station: editorAPI.stationList[0])
        do { _ = try await editing.stationDetails(token: "two"); try test.check(false, "Reject wrong station details") } catch PandoraError.malformed {}
        editorAPI.delayMutation = true
        let lateSeed = Task { try await editing.addStationSeed(token: "two", musicToken: "late") }
        try await test.wait("delayed editor mutation", until: { editorAPI.pendingMutation != nil })
        let seedReply = editorAPI.pendingMutation!; editorAPI.pendingMutation = nil
        editing.signOut()
        editing.signIn(email: "other", password: "fixture")
        try await test.wait("editor account switch", until: { editing.state.connected })
        seedReply.resume()
        do { _ = try await lateSeed.value; try test.check(false, "Expected stale seed cancellation") } catch is CancellationError {}
        try test.check(editing.state.currentTrack == nil && editing.state.stationToken == nil, "An editor write from the old account cannot update the new session")
        let historyStore = MemoryPlaybackHistoryStore()
        let savedAPI = RadioTestAPI()
        let saved = RadioSession(pandora: savedAPI, historyNow: { Date(timeIntervalSince1970: 1700000000) }, historyStore: historyStore)
        saved.signIn(email: "history-account", password: "fixture")
        try await test.wait("saved history login", until: { saved.state.connected })
        saved.selectStation(token: "one")
        try await test.wait("saved history song", until: { saved.state.currentTrack != nil })
        saved.recordPlaybackStarted()
        let previous = saved.state.playbackHistory[0]
        saved.selectStation(token: "two")
        try await test.wait("saved history other station", until: { saved.state.currentTrack?.token == "two-1" })
        saved.recordPlaybackStarted()
        let activeBeforeHistoryRating = saved.state.playbackID
        try await saved.rateHistoryEntry(id: previous.id, positive: true)
        try test.check(savedAPI.ratings.last?.0 == "one-1" && savedAPI.ratings.last?.1 == "one"
            && saved.state.playbackID == activeBeforeHistoryRating && !saved.state.liked,
            "History feedback targets the song's original station and leaves the current song and its like state alone")
        try test.check(historyStore.accounts["history-account"]?.first?.rating == .up, "A successful history rating is saved immediately")
        savedAPI.ratingFailure = PandoraError.transport
        do { try await saved.rateHistoryEntry(id: previous.id, positive: false); try test.check(false, "Expected past rating failure") } catch PandoraError.transport {}
        try test.check(saved.state.playbackHistory[0].rating == .up && saved.state.ratingHistoryID == nil
            && saved.state.playbackID == activeBeforeHistoryRating, "Failed historical feedback leaves the saved rating and music unchanged and clears its spinner")
        savedAPI.ratingFailure = nil
        saved.signOut()
        try test.check(saved.state.playbackHistory.isEmpty && historyStore.accounts["history-account"]?.count == 2, "Sign-out hides history but retains its saved account archive")
        let restoredAPI = RadioTestAPI()
        let restored = RadioSession(pandora: restoredAPI, historyStore: historyStore)
        restored.signIn(email: "history-account", password: "fixture")
        try await test.wait("restored history login", until: { restored.state.connected })
        var previouslyRated = previous; previouslyRated.rating = .up
        previouslyRated.updatedAt = Date(timeIntervalSince1970: 1700000000)
        previouslyRated.track.feedbackID = "feedback:one:one-1:true"
        try test.check(restored.state.playbackHistory.count == 2 && restored.state.playbackHistory[0] == previouslyRated
            && restored.state.currentTrack == nil && restoredAPI.playlistCalls.isEmpty, "A fresh session restores metadata, dates, original station, and rating without restarting old music")
        try await restored.rateHistoryEntry(id: previous.id, positive: false)
        try test.check(restoredAPI.ratings.last?.1 == "one" && restored.state.playbackHistory[0].rating == .down && restored.state.currentTrack == nil,
            "A restored song can be rated before choosing a current station, without starting playback")
        restored.selectStation(token: "two")
        try await test.wait("history current track", until: { restored.state.currentTrack != nil })
        restored.recordPlaybackStarted()
        let currentEntryID = restored.state.playbackID!
        try await restored.rateHistoryEntry(id: currentEntryID, positive: false)
        try await test.wait("history current dislike skips", until: { restored.state.playbackID != currentEntryID })
        try test.check(restored.state.playbackHistory.last?.rating == .down && restored.state.currentTrack?.token == "two-1" && restoredAPI.playlistCalls.count == 2, "Disliking the current history entry skips and requests fresh recommendations")
        restoredAPI.delayRating = true
        let delayedRating = Task { try await restored.rateHistoryEntry(id: previous.id, positive: true) }
        try await test.wait("history rating in flight", until: { restoredAPI.pendingRating != nil })
        restored.selectStation(token: "one")
        try await test.wait("station switch during history feedback", until: { restored.state.currentTrack?.token == "one-1" })
        let switchedPlaybackID = restored.state.playbackID
        restoredAPI.pendingRating!.resume(); restoredAPI.pendingRating = nil
        try await delayedRating.value
        try test.check(restored.state.playbackID == switchedPlaybackID && !restored.state.liked && restored.state.playbackHistory[0].rating == .up,
            "Completing old feedback after a station switch cannot skip or change the new current occurrence")
        let expiredRating = Task { try await restored.rateHistoryEntry(id: previous.id, positive: false) }
        try await test.wait("history feedback account race", until: { restoredAPI.pendingRating != nil })
        let feedbackReply = restoredAPI.pendingRating!; restoredAPI.pendingRating = nil
        restored.signOut(); restored.signIn(email: "different-history-account", password: "fixture")
        try await test.wait("separate history account", until: { restored.state.connected })
        feedbackReply.resume()
        do { try await expiredRating.value; try test.check(false, "Expected stale history feedback cancellation") } catch is CancellationError {}
        try test.check(restored.state.playbackHistory.isEmpty && restored.state.ratingHistoryID == nil
            && historyStore.accounts["history-account"]?.first?.rating == .up, "History and pending feedback cannot cross accounts")
        historyStore.failsSaving = true
        restored.selectStation(token: "two")
        try await test.wait("history save failure playback", until: { restored.state.currentTrack != nil })
        restored.recordPlaybackStarted()
        try test.check(restored.state.connected && restored.state.currentTrack != nil && restored.state.playbackHistory.count == 1 && restored.state.historyStorageError != nil,
            "A storage failure keeps music and in-memory history working and exposes a nonfatal status")
        historyStore.failsSaving = false
        restored.next(); restored.recordPlaybackStarted()
        try test.check(restored.state.historyStorageError == nil && historyStore.accounts["different-history-account"]?.count == 2, "A later successful history save clears the storage warning")
        let missingStationAPI = RadioTestAPI()
        missingStationAPI.stationList.removeFirst()
        let missingStationSession = RadioSession(pandora: missingStationAPI, historyStore: historyStore)
        missingStationSession.signIn(email: "history-account", password: "fixture")
        try await test.wait("history without original station", until: { missingStationSession.state.connected })
        do { try await missingStationSession.rateHistoryEntry(id: previous.id, positive: true); try test.check(false, "Expected unavailable historical station") } catch PandoraError.invalidInput {}
        try test.check(missingStationSession.state.playbackHistory.count > 0 && missingStationAPI.ratings.isEmpty, "Deleted stations leave readable history while feedback is unavailable")
        let boundedStore = MemoryPlaybackHistoryStore()
        boundedStore.accounts["bounded"] = (0..<510).map { _ in RadioSession.PlaybackEntry(id: UUID(), track: missingStationAPI.tracks("one")[0], station: "First", stationToken: "one") }
        let bounded = RadioSession(pandora: RadioTestAPI(), historyStore: boundedStore)
        bounded.signIn(email: "bounded", password: "fixture")
        try await test.wait("bounded history load", until: { bounded.state.connected })
        let oldest = bounded.state.playbackHistory.first!.id
        bounded.selectStation(token: "one")
        try await test.wait("bounded history track", until: { bounded.state.currentTrack != nil })
        bounded.recordPlaybackStarted()
        try test.check(bounded.state.playbackHistory.count == RadioSession.historyLimit && bounded.state.playbackHistory.first?.id != oldest
            && boundedStore.accounts["bounded"]?.count == RadioSession.historyLimit, "History retains the latest 500 occurrences across loads and new playback")
        boundedStore.failsLoading = true
        let corruptHistory = RadioSession(pandora: RadioTestAPI(), historyStore: boundedStore)
        corruptHistory.signIn(email: "bounded", password: "fixture")
        try await test.wait("unreadable history login", until: { corruptHistory.state.connected })
        try test.check(corruptHistory.state.playbackHistory.isEmpty && corruptHistory.state.historyStorageError != nil,
            "Unreadable history does not block login and reports a nonfatal loading status")
        let shuffleAPI = RadioTestAPI()
        shuffleAPI.stationList.append(PandoraStation(stationToken: "mix", stationName: "Shuffle", isQuickMix: true))
        shuffleAPI.trackOriginStationToken = "one"
        let shuffle = RadioSession(pandora: shuffleAPI)
        shuffle.signIn(email: "fixture", password: "fixture")
        try await test.wait("Shuffle history login", until: { shuffle.state.connected })
        shuffle.selectStation(token: "mix")
        try await test.wait("Shuffle song", until: { shuffle.state.currentTrack != nil })
        shuffle.recordPlaybackStarted()
        let shuffleEntry = shuffle.state.playbackHistory[0]
        try test.check(shuffleEntry.stationToken == "one" && shuffleEntry.station == "First", "Shuffle history records the song's original station, rather than the mix container")
        try await shuffle.rateHistoryEntry(id: shuffleEntry.id, positive: true)
        try test.check(shuffleAPI.ratings.last?.1 == "one", "History feedback from Shuffle targets the original station")
        var resumeClock = Date(timeIntervalSince1970: 1_800_000_000)
        let resumeStore = MemoryPlaybackStateStore()
        let initialResumeAPI = RadioTestAPI()
        let initialResume = RadioSession(pandora: initialResumeAPI, historyNow: { resumeClock }, playbackStore: resumeStore)
        initialResume.signIn(email: "resume", password: "fixture")
        try await test.wait("resume fixture login", until: { initialResume.state.connected })
        initialResume.selectStation(token: "one")
        try await test.wait("resume fixture song", until: { initialResume.state.currentTrack != nil })
        initialResume.updatePlaybackProgress(position: 45, duration: 180, playing: false)
        let originalCheckpoint = resumeStore.accounts["resume"]!
        let pausedWrites = resumeStore.writes
        initialResume.updatePlaybackProgress(position: 45, duration: 180, playing: false)
        initialResume.updatePlaybackProgress(position: 45, duration: 180, playing: false)
        try test.check(resumeStore.writes == pausedWrites, "Repeated paused-clock notifications do not keep rewriting the checkpoint")
        let writes = resumeStore.writes
        initialResume.updatePlaybackProgress(position: 46, duration: 180, playing: true)
        try test.check(resumeStore.writes == writes, "Playing progress throttles checkpoint disk writes")
        resumeClock = resumeClock.addingTimeInterval(6)
        initialResume.updatePlaybackProgress(position: 51, duration: 180, playing: true)
        try test.check(resumeStore.writes == writes + 1 && resumeStore.accounts["resume"]?.position == 51,
                       "Advancing playback periodically saves its latest clock")
        initialResume.updatePlaybackProgress(position: .nan, duration: 180, playing: false)
        try test.check(resumeStore.accounts["resume"]?.position == 51, "Nonfinite playback progress cannot corrupt a checkpoint")
        var pausedCheckpoint = originalCheckpoint
        pausedCheckpoint.shouldAutoplay = false
        resumeStore.accounts["resume"] = pausedCheckpoint
        let pausedAPI = RadioTestAPI()
        let pausedSession = RadioSession(pandora: pausedAPI, historyNow: { resumeClock }, playbackStore: resumeStore)
        var pausedPlays = 0
        pausedSession.onEvent = { event in if case .play = event { pausedPlays += 1 } }
        pausedSession.signIn(email: "resume", password: "fixture")
        try await test.wait("paused checkpoint login", until: { pausedSession.state.connected })
        pausedSession.restoreLastStation()
        try test.check(pausedSession.state.resumePosition == 45 && pausedPlays == 0 && pausedAPI.playlistCalls.isEmpty,
                       "A paused checkpoint restores its song without emitting a play event")
        pausedSession.resumePlayback()
        try test.check(pausedPlays == 1 && resumeStore.accounts["resume"]?.shouldAutoplay == true,
                       "Explicit Play emits the cached track and remembers playing intent")
        resumeStore.accounts["resume"] = pausedCheckpoint
        let expiredPausedAPI = RadioTestAPI()
        let expiredPaused = RadioSession(pandora: expiredPausedAPI, historyNow: { resumeClock.addingTimeInterval(901) }, playbackStore: resumeStore)
        expiredPaused.signIn(email: "resume", password: "fixture")
        try await test.wait("expired paused login", until: { expiredPaused.state.connected })
        expiredPaused.restoreLastStation()
        try test.check(expiredPaused.state.stationToken == "one" && expiredPaused.state.currentTrack == nil
                       && !expiredPaused.state.isLoading && expiredPausedAPI.playlistCalls.isEmpty,
                       "An expired paused checkpoint holds its station without fetching or playing a fresh song")
        expiredPaused.resumePlayback()
        try await test.wait("explicit expired paused play", until: { expiredPaused.state.currentTrack != nil })
        try test.check(expiredPausedAPI.playlistCalls == ["one"], "Play after an expired paused restore fetches a fresh playlist")
        // Old archives lack intent; keep their pre-existing autoplay behavior.
        var legacyObject = try JSONSerialization.jsonObject(with: JSONEncoder().encode(originalCheckpoint)) as! [String: Any]
        legacyObject.removeValue(forKey: "shouldAutoplay")
        let legacyCheckpoint = try JSONDecoder().decode(RadioSession.PlaybackResumeState.self, from: JSONSerialization.data(withJSONObject: legacyObject))
        try test.check(legacyCheckpoint.shouldAutoplay == nil, "Old checkpoints without playback intent still decode")
        var playingCheckpoint = originalCheckpoint
        playingCheckpoint.position = 51
        playingCheckpoint.shouldAutoplay = nil
        resumeStore.accounts["resume"] = playingCheckpoint
        let freshAPI = RadioTestAPI()
        let freshResume = RadioSession(pandora: freshAPI, historyNow: { resumeClock }, playbackStore: resumeStore)
        freshResume.signIn(email: "resume", password: "fixture")
        try await test.wait("fresh checkpoint login", until: { freshResume.state.connected })
        freshResume.restoreLastStation()
        try test.check(freshResume.state.currentTrack?.token == "one-1" && freshResume.state.resumePosition == 51
                       && freshAPI.playlistCalls.isEmpty, "A recent checkpoint restores the same song and elapsed position")
        freshResume.next()
        try test.check(freshResume.state.currentTrack?.token == "one-2" && freshResume.state.resumePosition == nil,
                       "Restored queue playback clears the seek offset for the next song")
        resumeStore.accounts["resume"] = originalCheckpoint
        resumeClock = resumeClock.addingTimeInterval(901)
        let staleAPI = RadioTestAPI()
        let staleResume = RadioSession(pandora: staleAPI, historyNow: { resumeClock }, playbackStore: resumeStore)
        staleResume.signIn(email: "resume", password: "fixture")
        try await test.wait("stale checkpoint login", until: { staleResume.state.connected })
        staleResume.restoreLastStation()
        try await test.wait("stale checkpoint refresh", until: { staleResume.state.currentTrack != nil })
        try test.check(staleAPI.playlistCalls == ["one"] && staleResume.state.resumePosition == nil,
                       "An expired playlist resumes the station with fresh music instead of stale URLs")
        var completedCheckpoint = originalCheckpoint
        completedCheckpoint.fetchedAt = resumeClock
        completedCheckpoint.position = 180
        resumeStore.accounts["resume"] = completedCheckpoint
        let completedAPI = RadioTestAPI()
        let completedResume = RadioSession(pandora: completedAPI, historyNow: { resumeClock }, playbackStore: resumeStore)
        completedResume.signIn(email: "resume", password: "fixture")
        try await test.wait("completed checkpoint login", until: { completedResume.state.connected })
        completedResume.restoreLastStation()
        try await test.wait("completed checkpoint refresh", until: { completedResume.state.currentTrack != nil })
        try test.check(completedAPI.playlistCalls == ["one"], "An already completed saved song is not replayed")
        var invalidCheckpoint = originalCheckpoint
        invalidCheckpoint.fetchedAt = resumeClock
        invalidCheckpoint.track = PandoraTrack(token: "bad", title: "Bad", artist: "Artist", album: "Album", url: URL(fileURLWithPath: "/tmp/not-a-pandora-stream"))
        resumeStore.accounts["resume"] = invalidCheckpoint
        let invalidAPI = RadioTestAPI()
        let invalidResume = RadioSession(pandora: invalidAPI, historyNow: { resumeClock }, playbackStore: resumeStore)
        invalidResume.signIn(email: "resume", password: "fixture")
        try await test.wait("invalid checkpoint login", until: { invalidResume.state.connected })
        invalidResume.restoreLastStation()
        try await test.wait("invalid checkpoint refresh", until: { invalidResume.state.currentTrack != nil })
        try test.check(invalidAPI.playlistCalls == ["one"] && invalidResume.state.currentTrack?.token != "bad",
                       "An invalid cached audio URL is replaced by a fresh Pandora playlist")
        resumeStore.accounts["resume"] = originalCheckpoint
        let deletedAPI = RadioTestAPI()
        deletedAPI.stationList.removeAll { $0.id == "one" }
        let deletedResume = RadioSession(pandora: deletedAPI, playbackStore: resumeStore)
        deletedResume.signIn(email: "resume", password: "fixture")
        try await test.wait("deleted checkpoint station", until: { deletedResume.state.connected })
        deletedResume.restoreLastStation()
        try test.check(deletedResume.state.currentTrack == nil && deletedAPI.playlistCalls.isEmpty,
                       "A saved station removed from Pandora cannot trigger playback")
        resumeStore.accounts["resume"] = originalCheckpoint
        let otherChoiceAPI = RadioTestAPI()
        let otherChoice = RadioSession(pandora: otherChoiceAPI, playbackStore: resumeStore)
        otherChoice.signIn(email: "resume", password: "fixture")
        try await test.wait("manual override login", until: { otherChoice.state.connected })
        otherChoice.selectStation(token: "two")
        otherChoice.restoreLastStation()
        try await test.wait("manual override playback", until: { otherChoice.state.currentTrack != nil })
        try test.check(otherChoice.state.stationToken == "two" && otherChoiceAPI.playlistCalls == ["two"],
                       "A manual station choice takes precedence over pending autoplay")
        let unavailableStore = MemoryPlaybackStateStore()
        unavailableStore.failure = CocoaError(.fileReadCorruptFile)
        let unavailableResume = RadioSession(pandora: RadioTestAPI(), playbackStore: unavailableStore)
        unavailableResume.signIn(email: "fixture", password: "fixture")
        try await test.wait("corrupt playback login", until: { unavailableResume.state.connected })
        try test.check(unavailableResume.state.playbackStorageError != nil, "Unreadable resume state does not prevent authentication")
        unavailableResume.selectStation(token: "one")
        try await test.wait("unwritable playback", until: { unavailableResume.state.currentTrack != nil })
        try test.check(unavailableResume.state.connected && unavailableResume.state.playbackStorageError != nil,
                       "Checkpoint storage failure does not block station playback")
        let skipAPI = RadioTestAPI()
        let skipStore = MemoryPlaybackStateStore()
        let skipSession = RadioSession(pandora: skipAPI, playbackStore: skipStore)
        skipSession.signIn(email: "fixture", password: "fixture")
        try await test.wait("skip checkpoint login", until: { skipSession.state.connected })
        skipSession.selectStation(token: "one")
        try await test.wait("skip checkpoint song", until: { skipSession.state.currentTrack != nil })
        skipSession.next() // consume the remaining queued song
        skipAPI.playlistFailure = PandoraError.transport
        skipSession.next() // a failed request must not checkpoint the skipped song
        try await test.wait("skip checkpoint failure", until: { !skipSession.state.isLoading })
        skipSession.savePlaybackState()
        try test.check(skipStore.accounts["fixture"]?.track == nil, "A failed Skip cannot restore the song the user just skipped")
        // Rating toggles must remove server feedback, persist neutral state, and never undo by disliking.
        let toggleAPI = RadioTestAPI()
        let toggleHistory = MemoryPlaybackHistoryStore()
        let toggleResume = MemoryPlaybackStateStore()
        let toggle = RadioSession(pandora: toggleAPI, historyStore: toggleHistory, playbackStore: toggleResume)
        toggle.signIn(email: "toggles", password: "fixture")
        try await test.wait("toggle login", until: { toggle.state.connected })
        toggle.selectStation(token: "one")
        try await test.wait("toggle track", until: { toggle.state.currentTrack != nil })
        toggle.recordPlaybackStarted()
        let firstToggleID = toggle.state.playbackID!
        toggle.rateCurrentTrack(positive: true)
        try await test.wait("like before toggle", until: { !toggle.state.isRating })
        try test.check(toggle.state.currentTrack?.rating == 1 && toggle.state.currentTrack?.feedbackID == "feedback:one:one-1:true",
                       "Successful feedback retains its server receipt and updates current track metadata")
        toggle.rateCurrentTrack(positive: true)
        try await test.wait("undo current like", until: { !toggle.state.isRating })
        try test.check(toggleAPI.ratings.count == 1 && toggleAPI.removedFeedback == ["feedback:one:one-1:true"]
                       && toggleAPI.detailsRequests.isEmpty && !toggle.state.liked && toggle.state.currentTrack?.rating == 0
                       && toggle.state.playbackID == firstToggleID,
                       "Clicking the selected like deletes its exact feedback, clears the highlight, and leaves playback alone")
        try test.check(toggleHistory.accounts["toggles"]?.first?.rating == RadioSession.SongRating.none
                       && toggleResume.accounts["toggles"]?.track?.rating == 0
                       && toggleResume.accounts["toggles"]?.track?.feedbackID == nil,
                       "Undo persists neutral history and resume metadata without retaining a stale feedback receipt")
        toggle.rateCurrentTrack(positive: true)
        try await test.wait("like after undo", until: { !toggle.state.isRating })
        toggleAPI.mutationFailure = PandoraError.transport
        toggle.rateCurrentTrack(positive: true)
        try await test.wait("failed undo", until: { !toggle.state.isRating })
        try test.check(toggle.state.liked && toggle.state.currentTrack?.rating == 1
                       && toggle.state.playbackHistory.first?.rating == .up,
                       "A failed feedback delete preserves the selected thumb and saved rating")
        toggleAPI.mutationFailure = nil; toggleAPI.delayMutation = true
        let beforePendingUndo = toggleAPI.removedFeedback.count
        toggle.rateCurrentTrack(positive: true)
        try await test.wait("pending undo", until: { toggleAPI.pendingMutation != nil })
        toggle.rateCurrentTrack(positive: true)
        try test.check(toggleAPI.removedFeedback.count == beforePendingUndo + 1, "Repeated clicks while deleting feedback do not send duplicate writes")
        toggleAPI.pendingMutation!.resume(); toggleAPI.pendingMutation = nil; toggleAPI.delayMutation = false
        try await test.wait("complete undo", until: { !toggle.state.isRating })
        toggle.rateCurrentTrack(positive: false)
        try await test.wait("dislike still skips", until: { toggle.state.playbackID != firstToggleID && !toggle.state.isLoading })
        let followingID = toggle.state.playbackID
        let writesBeforeHistoryUndo = toggleAPI.ratings.count
        try await toggle.rateHistoryEntry(id: firstToggleID, positive: false)
        try test.check(toggle.state.playbackHistory.first?.rating == RadioSession.SongRating.none && toggle.state.playbackID == followingID
                       && toggleAPI.ratings.count == writesBeforeHistoryUndo
                       && toggleAPI.removedFeedback.last == "feedback:one:one-1:false",
                       "Undoing a skipped song's dislike removes the negative feedback without skipping or rerating the new song")

        // Playlist ratings and legacy archives have no receipt: resolve a unique artist/title match.
        let legacyToggleAPI = RadioTestAPI()
        legacyToggleAPI.trackRating = 1
        let legacyToggle = RadioSession(pandora: legacyToggleAPI)
        legacyToggle.signIn(email: "legacy-toggle", password: "fixture")
        try await test.wait("legacy toggle login", until: { legacyToggle.state.connected })
        legacyToggle.selectStation(token: "one")
        try await test.wait("legacy rated track", until: { legacyToggle.state.currentTrack != nil })
        legacyToggleAPI.editorDetails = PandoraStationDetails(station: legacyToggleAPI.stationList[0], thumbsUp: [
            .init(feedbackId: "other-artist", artistName: "Another Artist", songName: "Song 1"),
            .init(feedbackId: "matching-song", artistName: "Artist", songName: "Song 1")])
        legacyToggle.rateCurrentTrack(positive: true)
        try await test.wait("legacy undo", until: { !legacyToggle.state.isRating })
        try test.check(legacyToggleAPI.removedFeedback == ["matching-song"] && legacyToggleAPI.ratings.isEmpty
                       && legacyToggle.state.currentTrack?.rating == 0,
                       "A playlist-provided thumb is resolved using both artist and title, never title alone")
        legacyToggle.next()
        legacyToggleAPI.editorDetails = PandoraStationDetails(station: legacyToggleAPI.stationList[0], thumbsUp: [
            .init(feedbackId: "ambiguous-1", artistName: "Artist", songName: "Song 2"),
            .init(feedbackId: "ambiguous-2", artistName: "Artist", songName: "Song 2")])
        legacyToggle.rateCurrentTrack(positive: true)
        try await test.wait("ambiguous undo", until: { !legacyToggle.state.isRating })
        try test.check(legacyToggleAPI.removedFeedback == ["matching-song"] && legacyToggle.state.liked,
                       "Ambiguous server feedback is never guessed or deleted")
        legacyToggleAPI.delayDetails = true
        legacyToggle.rateCurrentTrack(positive: true)
        try await test.wait("lookup account race", until: { legacyToggleAPI.pendingDetails != nil })
        let detailsReply = legacyToggleAPI.pendingDetails!; legacyToggleAPI.pendingDetails = nil
        legacyToggleAPI.delayDetails = false
        legacyToggle.signOut(); legacyToggle.signIn(email: "new-toggle-account", password: "fixture")
        try await test.wait("new toggle account", until: { legacyToggle.state.connected })
        detailsReply.resume(returning: PandoraStationDetails(station: legacyToggleAPI.stationList[0], thumbsUp: [
            .init(feedbackId: "old-account-feedback", artistName: "Artist", songName: "Song 2")]))
        try await Task.sleep(for: .milliseconds(20))
        try test.check(legacyToggleAPI.removedFeedback == ["matching-song"] && legacyToggle.state.currentTrack == nil,
                       "Feedback lookup cannot trigger a deletion after changing accounts")
        print("Passed \(test.count) radio service checks (Foundation-only; no network, audio, windows, or Keychain)")
    }
}
