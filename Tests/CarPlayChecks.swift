import Security
import Foundation
import MediaPlayer
import UIKit
import CarPlay

@MainActor private final class CarPlayTestAudio: AudioPlayback {
    var volume = 0.5
    var canResume = false
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    var starts = 0
    func start(_ url: URL) { starts += 1; canResume = true; onProgress?(1, 180, true) }
    func start(_ url: URL, at position: Double) { start(url) }
    func play() { onProgress?(12, 180, true) }
    func pause() { onProgress?(12, 180, false) }
    func clear() { canResume = false; onProgress?(0, 0, false) }
}


@MainActor private final class StationArtworkFixture {
    var requests: [(url: URL, reply: CheckedContinuation<UIImage?, Never>?)] = []
    func load(_ url: URL) async -> UIImage? {
        await withCheckedContinuation { requests.append((url, $0)) }
    }
    // Deliberately ignores cancellation to exercise the loader's stale-result guards.
    func finish(_ index: Int, image: UIImage?) {
        let reply = requests[index].reply
        requests[index].reply = nil
        reply?.resume(returning: image)
    }
    func finishAll() { for index in requests.indices { finish(index, image: nil) } }
}

@main struct CarPlayChecks {
    @MainActor static func main() async throws {
        let test = RadioAssertions()
        try await checkStationArtwork(test)
        let paletteFormat = UIGraphicsImageRendererFormat()
        paletteFormat.scale = 1; paletteFormat.opaque = false
        let paletteRenderer = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32), format: paletteFormat)
        let redCover = paletteRenderer.image { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        let redPalette = MercuryArtworkPalette.samples(from: redCover.cgImage!)
        try test.check(redPalette.count == 4 && redPalette.allSatisfy { $0.x > 0.95 && $0.y < 0.06 && $0.z < 0.06 },
                       "Album ambient colors come from the actual artwork pixels")
        let transparentCover = paletteRenderer.image { context in
            context.cgContext.clear(CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        try test.check(MercuryArtworkPalette.samples(from: transparentCover.cgImage!) == MercuryArtworkPalette.fallback,
                       "Transparent artwork uses a finite neutral palette")
        let translucentCover = paletteRenderer.image { context in
            UIColor.red.withAlphaComponent(0.5).setFill(); context.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        try test.check(MercuryArtworkPalette.samples(from: translucentCover.cgImage!).allSatisfy { $0.x > 0.95 },
                       "Premultiplied alpha does not darken translucent cover colors")
        let quadrantCover = paletteRenderer.image { context in
            for (index, color) in [UIColor.red, .green, .blue, .yellow].enumerated() {
                color.setFill()
                context.fill(CGRect(x: (index % 2) * 16, y: (index / 2) * 16, width: 16, height: 16))
            }
        }
        let quadrantPalette = MercuryArtworkPalette.samples(from: quadrantCover.cgImage!)
        try test.check(quadrantPalette.contains { $0.x > 0.9 && $0.y < 0.1 }
                       && quadrantPalette.contains { $0.y > 0.9 && $0.x < 0.1 }
                       && quadrantPalette.contains { $0.z > 0.9 && $0.x < 0.1 },
                       "Different cover regions contribute distinct ambient colors")

        let lifecycle = CarPlayNavigationLifecycle()
        try test.check(lifecycle.beginOperation() == nil, "Disconnected car cannot navigate")
        let coldRoot = lifecycle.connect()
        try test.check(!lifecycle.ready && lifecycle.beginOperation() == nil,
                       "Cold launch cannot push or pop while its first root is still presenting")
        try test.check(lifecycle.rootCompleted(coldRoot, success: true) && lifecycle.canNavigate,
                       "Successful root presentation enables navigation")
        try test.check(!lifecycle.rootCompleted(coldRoot, success: false) && lifecycle.ready,
                       "A duplicate root callback cannot invalidate an installed root")
        let firstOperation = lifecycle.beginOperation()!
        try test.check(lifecycle.beginOperation() == nil, "A second transition cannot overlap an unfinished transition")
        try test.check(lifecycle.operationCompleted(firstOperation) && lifecycle.canNavigate,
                       "A finished transition releases navigation for the next action")
        try test.check(!lifecycle.operationCompleted(firstOperation), "Duplicate transition callbacks are ignored")
        let failedRoot = lifecycle.connect()
        try test.check(lifecycle.rootCompleted(failedRoot, success: false) && lifecycle.beginOperation() == nil,
                       "A rejected root does not allow later navigation or trigger retries")
        let staleRoot = lifecycle.connect()
        let replacementRoot = lifecycle.connect()
        try test.check(!lifecycle.rootCompleted(staleRoot, success: true) && !lifecycle.ready,
                       "A previous scene's root reply cannot enable a replacement connection")
        lifecycle.rootCompleted(replacementRoot, success: true)
        let staleOperation = lifecycle.beginOperation()!
        lifecycle.disconnect()
        let nextRoot = lifecycle.connect()
        lifecycle.rootCompleted(nextRoot, success: true)
        let currentOperation = lifecycle.beginOperation()!
        try test.check(!lifecycle.operationCompleted(staleOperation) && lifecycle.beginOperation() == nil,
                       "A disconnected display's callback cannot unlock a new display's active transition")
        lifecycle.operationCompleted(currentOperation)
        lifecycle.disconnect()
        try test.check(!lifecycle.ready && lifecycle.beginOperation() == nil,
                       "Disconnect resets root readiness and pending navigation")

        var selectedSort: StationOrder?
        let sortList = MercuryCarPlaySceneDelegate.makeStationSortList(selected: .newest) { selectedSort = $0 }
        let sortRows = sortList.sections.flatMap { $0.items }.compactMap { $0 as? CPListItem }
        try test.check(sortRows.map(\.text) == StationOrder.allCases.map { Optional($0.title) },
                       "CarPlay sort list exposes every sort mode in order")
        try test.check(sortRows.filter { $0.detailText == "Selected" }.count == 1 &&
                       sortRows[2].detailText == "Selected", "Sort list identifies the current order")
        var sortCompleted = false
        sortRows.last?.handler?(sortRows.last!) { sortCompleted = true }
        try test.check(sortCompleted && selectedSort == .recentlyPlayed,
                       "The last sort option is selectable and completes its CarPlay selection")

        let lockedStartup = IOSStartupLogin()
        var protectedReads = 0
        var protectedSignIns = 0
        let protectedLogin = PandoraCredentials.Login(email: "fixture@example.invalid", password: "fixture")
        lockedStartup.attemptIfNeeded(connected: false, isLoggingIn: false,
                                     readLogin: { throw NSError(domain: "MercuryRadio.Keychain", code: Int(errSecInteractionNotAllowed)) }) { _ in protectedSignIns += 1 }
        try test.check(!lockedStartup.attempted && protectedReads == 0 && protectedSignIns == 0,
                       "An inaccessible Keychain does not consume startup sign-in before unlock")
        for _ in 0..<2 {
            lockedStartup.attemptIfNeeded(connected: false, isLoggingIn: false,
                                         readLogin: { protectedReads += 1; return protectedLogin }) { _ in protectedSignIns += 1 }
        }
        try test.check(lockedStartup.attempted && protectedReads == 1 && protectedSignIns == 1,
                       "Unlock allows one saved-login attempt shared by car and phone startup")

        let lockedReadable = IOSStartupLogin()
        var lockedSignIns = 0
        lockedReadable.attemptIfNeeded(connected: false, isLoggingIn: false,
                                      readLogin: { protectedLogin }) { _ in lockedSignIns += 1 }
        try test.check(lockedReadable.attempted && lockedSignIns == 1,
                       "An accessible saved login signs in without waiting for a protected-data notification")

        try test.check(MercuryCarPlaySceneDelegate.instancesRespond(to: NSSelectorFromString("templateApplicationScene:didConnectInterfaceController:")), "CarPlay connect callback is exposed to the Objective-C scene runtime")
        try test.check(MercuryCarPlaySceneDelegate.instancesRespond(to: NSSelectorFromString("templateApplicationScene:didDisconnectInterfaceController:")), "CarPlay disconnect callback is exposed to the Objective-C scene runtime")
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { context in
            UIColor.blue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        let artwork = IOSMediaControls.makeArtwork(image)
        // Reproduce MediaPlayer's background artwork request, which previously
        // crashed with a Swift executor assertion as soon as playback began.
        let artworkSize = await Task.detached {
            IOSMediaControls.makeArtwork(image).image(at: CGSize(width: 16, height: 16))?.size
        }.value
        try test.check(artworkSize == image.size, "Lock-screen artwork can be requested off the main actor")
        let api = RadioTestAPI()
        api.trackArtworkURL = nil // This check must never fetch artwork or contact a server.
        let session = RadioSession(pandora: api)
        let audio = CarPlayTestAudio()
        let suite = "Mercury.CarPlayChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(false, forKey: "autoplayLastStation")
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(0.0, forKey: "pandoraVolume") // prior in-app mute must not silence native system volume
        let player = PlayerModel(session: session, audio: audio, defaults: defaults)
        try test.check(player.volume == 1 && audio.volume == 1,
                       "iPhone/iPad ignores an old per-player mute and leaves the hardware/system volume in control")
        player.setVolume(0)
        try test.check(player.volume == 1 && audio.volume == 1 && defaults.double(forKey: "pandoraVolume") == 0,
                       "iOS keeps player gain at unity without rewriting legacy volume preferences")
        let savedLogin = PandoraCredentials.Login(email: "fixture@example.invalid", password: "fixture")
        let startupLogin = IOSStartupLogin()
        var reads = 0
        var signIns = 0
        for _ in 0..<3 {
            startupLogin.attemptIfNeeded(connected: false, isLoggingIn: false, readLogin: {
                reads += 1; return savedLogin
            }) { login in
                if login.email == savedLogin.email && login.password == savedLogin.password { signIns += 1 }
            }
        }
        try test.check(reads == 1 && signIns == 1, "Phone startup uses a saved login once across repeated appearances")
        for (connected, loggingIn) in [(true, false), (false, true)] {
            let startup = IOSStartupLogin()
            var touchedKeychain = false
            startup.attemptIfNeeded(connected: connected, isLoggingIn: loggingIn,
                                   readLogin: { touchedKeychain = true; return savedLogin }) { _ in signIns += 1 }
            try test.check(!touchedKeychain && signIns == 1, "Startup does not replace an active account or an in-flight sign-in")
        }
        for missingLogin in [nil, PandoraCredentials.Login(email: "  ", password: "fixture"),
                             PandoraCredentials.Login(email: "fixture", password: "")] as [PandoraCredentials.Login?] {
            let startup = IOSStartupLogin()
            startup.attemptIfNeeded(connected: false, isLoggingIn: false, readLogin: { missingLogin }) { _ in signIns += 1 }
            // No automatic retry later, even if credentials become available.
            startup.attemptIfNeeded(connected: false, isLoggingIn: false, readLogin: { savedLogin }) { _ in signIns += 1 }
            try test.check(signIns == 1, "Missing or incomplete saved login leaves manual sign-in available without retry loops")
        }
        let controls = IOSMediaControls(player: player)
        let center = MPRemoteCommandCenter.shared()
        try test.check(!center.playCommand.isEnabled && !center.nextTrackCommand.isEnabled, "Signed-out controls are disabled")
        try test.check(MPNowPlayingInfoCenter.default().nowPlayingInfo == nil, "Signed-out metadata is empty")
        session.signIn(email: "fixture", password: "fixture")
        try await test.wait("fixture login", until: { player.connected })
        try test.check(audio.starts == 0, "Creating media controls does not start audio or log in")
        player.selectStation(token: "one")
        try await test.wait("published now-playing title", until: {
            MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyTitle] as? String == "Song 1"
        })
        let info = MPNowPlayingInfoCenter.default().nowPlayingInfo!
        try test.check(info[MPMediaItemPropertyArtwork] is MPMediaItemArtwork,
                       "Songs without artwork explicitly publish the Mercury placeholder")
        try test.check(info[MPMediaItemPropertyArtist] as? String == "Artist", "Metadata includes the current artist")
        try test.check(info[MPMediaItemPropertyAlbumTitle] as? String == "Album", "Metadata includes the current album")
        try test.check(info[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1, "Playing metadata advances")
        try test.check(info[MPMediaItemPropertyPlaybackDuration] as? Double == 180, "Duration is published")
        try test.check(center.playCommand.isEnabled && center.pauseCommand.isEnabled && center.nextTrackCommand.isEnabled, "Track enables transport controls")
        try test.check(!center.previousTrackCommand.isEnabled && !center.changePlaybackPositionCommand.isEnabled, "Unsupported replay/seeking remain disabled")
        player.pause()
        try await test.wait("paused metadata", until: {
            MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 0
        })
        try test.check(audio.starts == 1, "Publishing pause does not create another audio stream")
        player.play()
        try await test.wait("resumed metadata", until: {
            MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPNowPlayingInfoPropertyPlaybackRate] as? Double == 1
        })
        try test.check(audio.starts == 1, "Resume uses the same existing stream")
        player.rateCurrentTrack(positive: true)
        try await test.wait("liked media command", until: { center.likeCommand.isActive })
        try test.check(!center.dislikeCommand.isActive, "Like and dislike states agree")
        player.rateCurrentTrack(positive: true)
        try await test.wait("removed like", until: { !center.likeCommand.isActive && !player.isRating })
        // Simulate a system display holding the previous cover, then change to
        // another station whose current song has no artwork.
        var oldInfo = MPNowPlayingInfoCenter.default().nowPlayingInfo!
        oldInfo[MPMediaItemPropertyArtwork] = artwork
        MPNowPlayingInfoCenter.default().nowPlayingInfo = oldInfo
        let previousPlaybackID = player.currentPlaybackID
        player.selectStation(token: "two")
        try await test.wait("missing artwork replaces old cover", until: {
            guard player.currentPlaybackID != previousPlaybackID, player.stationToken == "two",
                  let currentArtwork = MPNowPlayingInfoCenter.default().nowPlayingInfo?[MPMediaItemPropertyArtwork] as? MPMediaItemArtwork else { return false }
            return currentArtwork !== artwork && currentArtwork.bounds.size == CGSize(width: 512, height: 512)
        })
        try test.check(player.artworkURL == nil, "A no-artwork station cannot inherit the previous song’s URL")
        let placeholderImage = IOSMediaControls.makePlaceholderImage()
        let placeholderSize = await Task.detached {
            IOSMediaControls.makeArtwork(placeholderImage).image(at: CGSize(width: 512, height: 512))?.size
        }.value
        try test.check(placeholderSize == CGSize(width: 512, height: 512), "Mercury placeholder supports MediaPlayer background image requests")
        let revision = player.connectionRevision
        session.signOut() // Authenticate fixtures through the service; never access Keychain.
        try await test.wait("cleared metadata", until: { MPNowPlayingInfoCenter.default().nowPlayingInfo == nil })
        try test.check(!center.playCommand.isEnabled && !center.likeCommand.isEnabled, "Sign-out disables transport and ratings")
        try test.check(player.connectionRevision != revision, "Account changes invalidate pending car selections")
        session.signIn(email: "second", password: "fixture")
        try await test.wait("second login", until: { player.connected })
        try test.check(MPNowPlayingInfoCenter.default().nowPlayingInfo == nil, "A new account cannot inherit old Now Playing metadata")
        withExtendedLifetime(controls) {}
        print("Passed \(test.count) iOS media/artwork/CarPlay foundation checks (fake audio; no login, network, Keychain, or CarPlay entitlement)")
    }
    @MainActor private static func checkStationArtwork(_ test: RadioAssertions) async throws {
        let fixture = StationArtworkFixture()
        let loader = CarPlayStationArtwork(loadImage: { await fixture.load($0) })
        defer { loader.reset(); fixture.finishAll() }
        func cover(_ size: CGFloat, color: UIColor = .blue) -> UIImage {
            UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { context in
                color.setFill(); context.fill(CGRect(x: 0, y: 0, width: size, height: size))
            }
        }
        let small = cover(32), large = cover(64, color: .green)
        // Compare normalized color pixels, not PNG scale/color-profile metadata.
        func pixels(_ image: UIImage?) -> Data? {
            guard let cgImage = image?.cgImage else { return nil }
            var data = [UInt8](repeating: 0, count: 8 * 8 * 4)
            let success = data.withUnsafeMutableBytes { bytes -> Bool in
                guard let context = CGContext(data: bytes.baseAddress, width: 8, height: 8,
                                              bitsPerComponent: 8, bytesPerRow: 32,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: 8, height: 8))
                return true
            }
            return success ? Data(data) : nil
        }
        func thumbnail(_ image: UIImage) -> Data? {
            pixels(CPListItem(text: "Expected artwork", detailText: nil, image: image).image)
        }
        let placeholderData = thumbnail(loader.placeholder)
        let smallData = thumbnail(small), largeData = thumbnail(large)
        func matches(_ item: CPListItem, _ data: Data?) -> Bool {
            data != nil && pixels(item.image) == data
        }
        let url = URL(string: "https://fixture.invalid/station.png")!
        let missing = CPListItem(text: "No art", detailText: nil)
        loader.update(rows: [(missing, nil)], accountRevision: 1)
        try test.check(matches(missing, placeholderData) && fixture.requests.isEmpty,
                       "A station without a cover immediately gets Mercury artwork without a request")
        let oldRow = CPListItem(text: "Original row", detailText: nil)
        loader.update(rows: [(oldRow, url)], accountRevision: 1)
        try await test.wait("first station artwork request", until: { fixture.requests.count == 1 })
        let row = CPListItem(text: "Sorted row", detailText: nil)
        let duplicate = CPListItem(text: "Shared cover", detailText: nil)
        loader.update(rows: [(row, url), (duplicate, url)], accountRevision: 1)
        try test.check(fixture.requests.count == 1, "Sorting and duplicate URLs share the in-flight request")
        fixture.finish(0, image: small)
        try await test.wait("current station rows get art", until: { matches(row, smallData) })
        try test.check(matches(duplicate, smallData), "One cover request updates every current matching row")
        try test.check(matches(oldRow, placeholderData), "A detached old row is not updated after a list rebuild")
        let cached = CPListItem(text: "Cached row", detailText: nil)
        loader.update(rows: [(cached, url)], accountRevision: 1)
        try test.check(matches(cached, smallData) && fixture.requests.count == 1,
                       "Rebuilding a list immediately uses its cached cover")

        let otherURL = URL(string: "https://fixture.invalid/account.png")!
        let priorAccount = CPListItem(text: "Prior account", detailText: nil)
        loader.update(rows: [(priorAccount, otherURL)], accountRevision: 1)
        try await test.wait("prior account artwork starts", until: { fixture.requests.count == 2 })
        let nextAccount = CPListItem(text: "Next account", detailText: nil)
        loader.update(rows: [(nextAccount, otherURL)], accountRevision: 2)
        try await test.wait("new account artwork starts", until: { fixture.requests.count == 3 })
        fixture.finish(1, image: small)
        await Task.yield()
        try test.check(matches(nextAccount, placeholderData),
                       "A canceled prior-account cover cannot populate the new account")
        fixture.finish(2, image: large)
        try await test.wait("new account receives own cover", until: { matches(nextAccount, largeData) })
        try test.check(matches(priorAccount, placeholderData), "Old account rows stay detached")

        let disconnectURL = URL(string: "https://fixture.invalid/disconnect.png")!
        let disconnected = CPListItem(text: "Disconnect", detailText: nil)
        loader.update(rows: [(disconnected, disconnectURL)], accountRevision: 2)
        try await test.wait("cover before disconnect", until: { fixture.requests.count == 4 })
        loader.reset(); fixture.finish(3, image: small)
        await Task.yield()
        try test.check(!loader.isLoading && matches(disconnected, placeholderData),
                       "Display disconnect cancels requests and discards late artwork")

        let failed = CPListItem(text: "Failed cover", detailText: nil)
        loader.update(rows: [(failed, url)], accountRevision: 2)
        try await test.wait("failed cover request", until: { fixture.requests.count == 5 })
        fixture.finish(4, image: nil)
        try await test.wait("failed cover settles", until: { !loader.isLoading })
        loader.update(rows: [(failed, url)], accountRevision: 2)
        try test.check(matches(failed, placeholderData) && fixture.requests.count == 5,
                       "Failed covers keep the placeholder without automatic retry loops")
        loader.retryFailedArtwork()
        try await test.wait("explicit refresh retries cover", until: { fixture.requests.count == 6 })
        fixture.finish(5, image: small)
        try await test.wait("retried cover appears", until: { matches(failed, smallData) })
        try test.check(matches(failed, smallData), "Refresh can recover a failed cover")

        func shapedCover(_ size: CGSize) -> UIImage {
            UIGraphicsImageRenderer(size: size).image { context in
                UIColor.red.setFill(); context.fill(CGRect(origin: .zero, size: size))
                let side = min(size.width, size.height)
                UIColor.green.setFill()
                context.fill(CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2,
                                    width: side, height: side))
            }
        }
        let shapeImages = [shapedCover(CGSize(width: 128, height: 128)),
                           shapedCover(CGSize(width: 192, height: 80)),
                           shapedCover(CGSize(width: 80, height: 192))]
        let shapeLoader = CarPlayStationArtwork(loadImage: { url in
            shapeImages[Int(url.lastPathComponent)!]
        })
        defer { shapeLoader.reset() }
        let shapeRows = (0..<3).map { index in
            (item: CPListItem(text: "Shape \(index)", detailText: nil),
             url: URL(string: "https://fixture.invalid/\(index)"))
        }
        shapeLoader.update(rows: shapeRows, accountRevision: 1)
        try await test.wait("all cover shapes load", until: { !shapeLoader.isLoading })
        let fullSize = CPListItem(text: "Full-height reference", detailText: nil,
                                  image: loader.placeholder).image?.size
        try test.check(shapeRows.allSatisfy { $0.item.image?.size == fullSize },
                       "Square, landscape, and portrait station art all keep the same full row-image height")
        let landscape = Array(pixels(shapeRows[1].item.image)!)
        let portrait = Array(pixels(shapeRows[2].item.image)!)
        func alpha(_ bytes: [UInt8], x: Int, y: Int) -> UInt8 { bytes[(y * 8 + x) * 4 + 3] }
        try test.check(alpha(landscape, x: 4, y: 0) == 0 && alpha(landscape, x: 4, y: 7) == 0,
                       "Landscape covers leave transparent space above and below the full image")
        try test.check(alpha(portrait, x: 0, y: 4) == 0 && alpha(portrait, x: 7, y: 4) == 0,
                       "Portrait covers leave transparent space beside the full image")
        try test.check(landscape[(4 * 8) * 4] > 150 && landscape[(4 * 8 + 7) * 4] > 150,
                       "Landscape covers preserve their red left and right edges instead of cropping")
        try test.check(portrait[(0 * 8 + 4) * 4] > 150 && portrait[(7 * 8 + 4) * 4] > 150,
                       "Portrait covers preserve their red top and bottom edges instead of cropping")

        let batchFixture = StationArtworkFixture()
        let batch = CarPlayStationArtwork(loadImage: { await batchFixture.load($0) })
        defer { batch.reset(); batchFixture.finishAll() }
        let many = (0..<6).map { index in
            (item: CPListItem(text: "Station \(index)", detailText: nil), url: URL(string: "https://fixture.invalid/\(index).png"))
        }
        batch.update(rows: many, accountRevision: 1)
        try await test.wait("bounded station downloads", until: { batchFixture.requests.count == 4 })
        try test.check(batchFixture.requests.count == 4, "At most four station-cover requests run together")
        batchFixture.finish(0, image: small)
        try await test.wait("next queued cover starts", until: { batchFixture.requests.count == 5 })
        try test.check(batchFixture.requests.filter { $0.reply != nil }.count == 4,
                       "Finishing one cover starts only one queued request")
    }

}
