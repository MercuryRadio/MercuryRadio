import CarPlay
import Combine
import MediaPlayer
import ImageIO
import SwiftUI
import UIKit
import OSLog
import Security

/// One process-wide player: phone windows and CarPlay never create competing streams.
@MainActor
final class IOSPlaybackCoordinator {
    static let shared = IOSPlaybackCoordinator()
    let player: PlayerModel
    private let mediaControls: IOSMediaControls
    private let startupLogin = IOSStartupLogin()
    private var unlockObserver: NSObjectProtocol?

    private init() {
        let player = PlayerModel()
        self.player = player
        mediaControls = IOSMediaControls(player: player)
    }
    func signInWithSavedLoginIfNeeded() {
        guard !startupLogin.attempted else { return }
        // The general protected-data flag is false while locked, even when our
        // AfterFirstUnlock Keychain item is readable. Ask Keychain directly.
        if unlockObserver == nil {
            unlockObserver = NotificationCenter.default.addObserver(
                forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.signInWithSavedLoginIfNeeded() }
            }
        }
        startupLogin.attemptIfNeeded(connected: player.connected, isLoggingIn: player.isLoggingIn) { login in
            player.signIn(email: login.email, password: login.password, remember: true)
        }
        if startupLogin.attempted, let unlockObserver {
            NotificationCenter.default.removeObserver(unlockObserver)
            self.unlockObserver = nil
        }
    }
}

/// One attempt per process, shared by phone windows. Returning to sign-in after
/// failure, cancellation, or explicit sign-out must not start another request.
@MainActor final class IOSStartupLogin {
    private(set) var attempted = false
    func attemptIfNeeded(connected: Bool, isLoggingIn: Bool,
                         readLogin: @MainActor () throws -> PandoraCredentials.Login? = PandoraCredentials.readForStartup,
                         signIn: @MainActor (PandoraCredentials.Login) -> Void) {
        guard !attempted else { return }
        guard !connected, !isLoggingIn else { attempted = true; return }
        let savedLogin: PandoraCredentials.Login?
        do { savedLogin = try readLogin() }
        catch {
            // Before first unlock (or for a legacy WhenUnlocked item), retry
            // once protected data is available. Do not mistake this for sign-out.
            let error = error as NSError
            if error.domain == "MercuryRadio.Keychain",
               error.code == Int(errSecInteractionNotAllowed) || error.code == Int(errSecNotAvailable) { return }
            attempted = true
            return
        }
        attempted = true
        guard let login = savedLogin,
              !login.email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !login.password.isEmpty else { return }
        signIn(login)
    }
}

/// Lock-screen, steering-wheel, and CarPlay Now Playing commands use the phone player.
@MainActor
final class IOSMediaControls {
    private let player: PlayerModel
    private var observation: AnyCancellable?
    private var targets: [(MPRemoteCommand, Any)] = []
    private var artworkTask: Task<Void, Never>?
    private var artworkURL: URL?
    private var artwork: MPMediaItemArtwork?
    private var artworkPlaybackID: UUID?
    private let placeholderArtwork = IOSMediaControls.makePlaceholderArtwork()

    init(player: PlayerModel) {
        self.player = player
        let commands = MPRemoteCommandCenter.shared()
        register(commands.playCommand) { if $0.connected { $0.play() } }
        register(commands.pauseCommand) { if $0.connected { $0.pause() } }
        register(commands.togglePlayPauseCommand) { if $0.connected { $0.toggle() } }
        register(commands.nextTrackCommand) { if $0.connected && !$0.isLoading { $0.next() } }
        register(commands.likeCommand) { if $0.canRate { $0.rateCurrentTrack(positive: true) } }
        register(commands.dislikeCommand) { if $0.canRate { $0.rateCurrentTrack(positive: false) } }
        commands.previousTrackCommand.isEnabled = false
        commands.changePlaybackPositionCommand.isEnabled = false
        observation = player.objectWillChange.debounce(for: .milliseconds(40), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in Task { @MainActor in self?.update() } }
        update()
    }

    isolated deinit {
        observation?.cancel()
        artworkTask?.cancel()
        for (command, target) in targets { command.removeTarget(target) }
    }

    private func register(_ command: MPRemoteCommand, action: @escaping @MainActor @Sendable (PlayerModel) -> Void) {
        let token = command.addTarget { [weak player] _ in
            Task { @MainActor in if let player { action(player) } }
            return .success
        }
        targets.append((command, token))
    }

    // MediaPlayer invokes this handler on its own access queue. Creating it outside
    // MainActor prevents Swift 6 from attaching a main-thread executor assertion.
    nonisolated static func makeArtwork(_ image: UIImage) -> MPMediaItemArtwork {
        MPMediaItemArtwork(boundsSize: image.size) { _ in image }
    }

    /// System Now Playing retains artwork on some displays when the key is
    /// omitted. Always publish a concrete Mercury silhouette until art arrives.
    static func makePlaceholderArtwork() -> MPMediaItemArtwork {
        makeArtwork(makePlaceholderImage())
    }

    static func makePlaceholderImage() -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let size = CGSize(width: 512, height: 512)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(white: 0.88, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.translateBy(x: 25.6, y: 25.6)
            context.cgContext.scaleBy(x: 0.45, y: 0.45)
            context.cgContext.setFillColor(UIColor(white: 0.5, alpha: 1).cgColor)
            context.cgContext.addPath(MercuryArtwork.mark.cgPath)
            context.cgContext.fillPath()
        }
        return image
    }

    private func update() {
        let commands = MPRemoteCommandCenter.shared()
        let active = player.connected && player.currentTrack != nil
        commands.playCommand.isEnabled = active && !player.isLoading
        commands.pauseCommand.isEnabled = active || player.isLoading
        commands.togglePlayPauseCommand.isEnabled = active || player.isLoading
        commands.nextTrackCommand.isEnabled = active && !player.isLoading
        commands.likeCommand.isEnabled = player.canRate
        commands.dislikeCommand.isEnabled = player.canRate
        commands.likeCommand.isActive = player.liked
        commands.dislikeCommand.isActive = player.disliked
        guard active else {
            artworkTask?.cancel(); artworkTask = nil; artworkURL = nil; artwork = nil; artworkPlaybackID = nil
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        if artworkURL != player.artworkURL || artworkPlaybackID != player.currentPlaybackID {
            artworkURL = player.artworkURL
            artworkPlaybackID = player.currentPlaybackID
            artworkTask?.cancel(); artwork = nil
            if let url = artworkURL {
                let playbackID = artworkPlaybackID
                artworkTask = Task { [weak self] in
                    guard let (data, response) = try? await URLSession.shared.data(from: url),
                          !Task.isCancelled, let self, self.artworkURL == url, self.artworkPlaybackID == playbackID,
                          (response as? HTTPURLResponse)?.statusCode == 200,
                          data.count < 5_000_000, let image = UIImage(data: data) else { return }
                    self.artwork = Self.makeArtwork(image)
                    self.update()
                }
            }
        }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: player.title,
            MPMediaItemPropertyArtist: player.artist,
            MPMediaItemPropertyAlbumTitle: player.album,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: player.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: player.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyIsLiveStream: false
        ]
        if player.duration > 0 { info[MPMediaItemPropertyPlaybackDuration] = player.duration }
        info[MPMediaItemPropertyArtwork] = artwork ?? placeholderArtwork
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }
}

/// Loads small station covers without blocking the CarPlay list. Requests are
/// shared by URL, bounded to four at a time, and invalidated on account changes.
@MainActor
final class CarPlayStationArtwork {
    typealias LoadImage = @Sendable (URL) async -> UIImage?
    private struct Request {
        let id: UUID
        let task: Task<Void, Never>
    }
    private let loadImage: LoadImage
    let placeholder: UIImage
    private let cache = NSCache<NSURL, UIImage>()
    private var rows: [URL: [CPListItem]] = [:]
    private var orderedURLs: [URL] = []
    private var loadedRows: Set<URL> = []
    var isLoading: Bool { !requests.isEmpty }
    private var requests: [URL: Request] = [:]
    private var failed: Set<URL> = []
    private var accountRevision: Int?
    private var scope = UUID()

    init(loadImage: @escaping LoadImage = CarPlayStationArtwork.fetchImage) {
        self.loadImage = loadImage
        placeholder = IOSMediaControls.makePlaceholderImage()
        cache.countLimit = 100
        cache.totalCostLimit = 20 * 1_024 * 1_024
    }

    isolated deinit {
        for request in requests.values { request.task.cancel() }
    }

    func update(rows newRows: [(item: CPListItem, url: URL?)], accountRevision: Int) {
        if self.accountRevision != accountRevision {
            reset()
            self.accountRevision = accountRevision
        }
        // Visible rows retain their images even if the bounded cache evicts one.
        let previousImages = rows.compactMapValues { items in items.first?.image }
        let previousLoaded = loadedRows
        rows.removeAll(); orderedURLs.removeAll(); loadedRows.removeAll()
        for (item, url) in newRows {
            let image = url.flatMap { cache.object(forKey: $0 as NSURL) ?? (previousLoaded.contains($0) ? previousImages[$0] : nil) }
            item.setImage(image ?? placeholder)
            if let url, image != nil { loadedRows.insert(url) }
            guard let url else { continue }
            if rows[url] == nil { orderedURLs.append(url) }
            rows[url, default: []].append(item)
        }
        for url in Array(requests.keys) where rows[url] == nil {
            requests.removeValue(forKey: url)?.task.cancel()
        }
        startRequests()
    }

    func retryFailedArtwork() {
        failed.removeAll()
        startRequests()
    }

    func reset() {
        scope = UUID()
        for request in requests.values { request.task.cancel() }
        requests.removeAll(); rows.removeAll(); orderedURLs.removeAll(); loadedRows.removeAll()
        failed.removeAll(); cache.removeAllObjects(); accountRevision = nil
    }

    private func startRequests() {
        for url in orderedURLs {
            guard requests.count < 4 else { break }
            guard requests[url] == nil, !failed.contains(url), !loadedRows.contains(url), cache.object(forKey: url as NSURL) == nil else { continue }
            let id = UUID(), scope = self.scope, loadImage = self.loadImage
            let task = Task { [weak self] in
                let downloaded = await loadImage(url)
                let image: UIImage?
                if let downloaded { image = await Self.squareThumbnail(downloaded) }
                else { image = nil }
                guard !Task.isCancelled, let self, self.scope == scope, self.requests[url]?.id == id else { return }
                self.requests.removeValue(forKey: url)
                if let image {
                    let cost = (image.cgImage?.bytesPerRow ?? 0) * (image.cgImage?.height ?? 0)
                    self.cache.setObject(image, forKey: url as NSURL, cost: cost)
                    self.loadedRows.insert(url)
                    for item in self.rows[url] ?? [] { item.setImage(image) }
                } else { self.failed.insert(url) }
                self.startRequests()
            }
            requests[url] = Request(id: id, task: task)
        }
    }

    /// Fit the complete image into a transparent square so CarPlay keeps rows full-height.
    @concurrent
    nonisolated private static func squareThumbnail(_ image: UIImage) async -> UIImage? {
        let source = image.size
        guard source.width.isFinite, source.height.isFinite, source.width > 0, source.height > 0 else { return nil }
        let side: CGFloat = 256
        let scale = min(side / source.width, side / source.height)
        let size = CGSize(width: source.width * scale, height: source.height * scale)
        let frame = CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2,
                           width: size.width, height: size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: frame)
        }
    }

    @concurrent
    nonisolated private static func fetchImage(_ url: URL) async -> UIImage? {
        guard url.scheme?.lowercased() == "https",
              let (data, response) = try? await URLSession.shared.data(from: url),
              !Task.isCancelled,
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 5_000_000,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 256,
                kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: thumbnail)
    }
}

/// Connection-scoped readiness and operation tickets prevent navigation before
/// root presentation, overlapping transitions, and callbacks from a dead scene.
@MainActor final class CarPlayNavigationLifecycle {
    private var connection: UUID?
    private var rootPending = false
    private var operation: UUID?
    private(set) var ready = false
    var canNavigate: Bool { ready && operation == nil }
    func connect() -> UUID {
        let ticket = UUID()
        connection = ticket; rootPending = true; operation = nil; ready = false
        return ticket
    }
    @discardableResult func rootCompleted(_ ticket: UUID, success: Bool) -> Bool {
        guard connection == ticket, rootPending else { return false }
        rootPending = false; ready = success
        return true
    }
    func beginOperation() -> UUID? {
        guard canNavigate else { return nil }
        let ticket = UUID(); operation = ticket; return ticket
    }
    @discardableResult func operationCompleted(_ ticket: UUID) -> Bool {
        guard operation == ticket else { return false }
        operation = nil; return true
    }
    func disconnect() { connection = nil; rootPending = false; operation = nil; ready = false }
}

/// The OS creates this scene only for an app with the approved audio entitlement.
@MainActor
final class MercuryCarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var controller: CPInterfaceController?
    private let navigation = CarPlayNavigationLifecycle()
    private let logger = Logger(subsystem: "app.mercuryradio.MercuryRadio", category: "CarPlay")
    private let stationArtwork = CarPlayStationArtwork()
    private let stationsTemplate = CPListTemplate(title: "Stations", sections: [])
    private var observation: AnyCancellable?
    private var stationState: StationState?
    private weak var stationSortList: CPListTemplate?
    private var pendingStation: String?
    private var pendingConnectionRevision: Int?
    private var pendingPlaybackRevision: Int?
    private var ratingState: [Bool]?
    private var player: PlayerModel { IOSPlaybackCoordinator.shared.player }

    private struct StationState: Equatable {
        var accountRevision: Int
        var connected: Bool
        var loggingIn: Bool
        var refreshing: Bool
        var selected: String?
        var stations: [String]
        var error: String?
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didConnect interfaceController: CPInterfaceController) {
        observation?.cancel()
        controller = interfaceController
        let rootTicket = navigation.connect()
        let nowPlaying = CPNowPlayingTemplate.shared
        nowPlaying.isUpNextButtonEnabled = false
        nowPlaying.isAlbumArtistButtonEnabled = false
        stationsTemplate.tabTitle = "Stations"
        stationsTemplate.tabImage = UIImage(systemName: "radio")
        let refresh = CPBarButton(title: "Refresh") { [weak self] _ in
            guard let self, self.player.connected, !self.player.isRefreshingStations else { return }
            self.player.error = nil
            self.stationArtwork.retryFailedArtwork()
            self.player.refreshStations()
        }
        let sort = CPBarButton(title: "Sort") { [weak self] _ in self?.showStationSort() }
        stationsTemplate.trailingNavigationBarButtons = [sort, refresh]
        stationsTemplate.leadingNavigationBarButtons = []
        observation = player.objectWillChange.debounce(for: .milliseconds(80), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in Task { @MainActor in self?.update() } }
        stationState = nil; ratingState = nil
        // Seed the root before presenting it. No push/pop is allowed until its
        // completion reports success, including the initially signed-out path.
        update()
        interfaceController.setRootTemplate(stationsTemplate, animated: false) { [weak self, weak interfaceController] success, error in
            Task { @MainActor in
                guard let self, let interfaceController, self.controller === interfaceController,
                      self.navigation.rootCompleted(rootTicket, success: success) else { return }
                if !success { self.logNavigationFailure("present root", error: error) }
                self.update()
                if success { IOSPlaybackCoordinator.shared.signInWithSavedLoginIfNeeded() }
            }
        }
    }

    func templateApplicationScene(_ templateApplicationScene: CPTemplateApplicationScene,
                                  didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        observation?.cancel(); observation = nil
        navigation.disconnect()
        controller = nil; stationState = nil; ratingState = nil; stationSortList = nil
        stationArtwork.reset()
        stationsTemplate.updateSections([])
        stationsTemplate.leadingNavigationBarButtons = []
        stationsTemplate.trailingNavigationBarButtons = []
        pendingStation = nil; pendingConnectionRevision = nil
        // Disconnecting a display must not create, terminate, or replace the phone player.
    }

    private func showStationSort() {
        guard let controller, navigation.canNavigate, player.connected,
              controller.presentedTemplate == nil, controller.topTemplate === stationsTemplate else { return }
        let accountRevision = player.connectionRevision
        let list = Self.makeStationSortList(selected: player.stationOrder) { [weak self, weak controller] order in
            guard let self, let controller, self.controller === controller,
                  self.navigation.canNavigate, self.player.connected,
                  self.player.connectionRevision == accountRevision,
                  let list = self.stationSortList, controller.topTemplate === list else { return }
            self.player.setStationOrder(order)
            self.performNavigation("close station sort") { completion in
                controller.popTemplate(animated: true, completion: completion)
            }
        }
        stationSortList = list
        performNavigation("show station sort") { completion in
            controller.pushTemplate(list, animated: true, completion: completion)
        }
    }

    /// List templates provide scrolling on small car displays. Action sheets
    /// can leave later options inaccessible even when all actions are supplied.
    static func makeStationSortList(selected: StationOrder,
                                    select: @escaping @MainActor (StationOrder) -> Void) -> CPListTemplate {
        let items = StationOrder.allCases.map { order in
            let item = CPListItem(text: order.title, detailText: order == selected ? "Selected" : nil)
            item.handler = { _, completion in
                completion()
                select(order)
            }
            return item
        }
        return CPListTemplate(title: "Sort Stations", sections: [CPListSection(items: items)])
    }

    @discardableResult
    private func performNavigation(_ name: String, _ request: (@escaping (Bool, Error?) -> Void) -> Void) -> Bool {
        guard let controller, let ticket = navigation.beginOperation() else { return false }
        request { [weak self, weak controller] success, error in
            Task { @MainActor in
                guard let self, let controller, self.controller === controller,
                      self.navigation.operationCompleted(ticket) else { return }
                guard success else { self.logNavigationFailure(name, error: error); return }
                self.update()
            }
        }
        return true
    }
    private func logNavigationFailure(_ operation: String, error: Error?) {
        let error = error as NSError?
        logger.error("CarPlay \(operation, privacy: .public) failed: \(error?.domain ?? "unknown", privacy: .public) (\(error?.code ?? -1))")
    }

    private func update() {
        guard let controller else { return }
        let state = StationState(accountRevision: player.connectionRevision, connected: player.connected, loggingIn: player.isLoggingIn, refreshing: player.isRefreshingStations,
                                 selected: player.stationToken,
                                 stations: player.orderedStations.flatMap { [$0.id, $0.displayName, $0.artworkURL?.absoluteString ?? ""] }, error: player.error)
        if stationState != state {
            stationState = state
            var items: [CPListItem] = []
            var artworkRows: [(item: CPListItem, url: URL?)] = []
            if !player.connected {
                let item = CPListItem(text: player.isLoggingIn ? "Signing in…" : "Sign in on your iPhone",
                                      detailText: player.isLoggingIn ? "Connecting to Pandora." : "Unlock your iPhone or sign in to Mercury Radio before driving.")
                item.isEnabled = false
                items = [item]
            } else if player.visibleStations.isEmpty {
                let item = CPListItem(text: player.isRefreshingStations ? "Loading stations…" : "No stations available",
                                      detailText: "Manage stations on your iPhone, then refresh.")
                item.isEnabled = false
                items = [item]
            } else {
                let accountRevision = player.connectionRevision
                items = player.orderedStations.map { station in
                    let item = CPListItem(text: station.displayName,
                                          detailText: station.id == player.stationToken ? "Selected station" : nil,
                                          image: stationArtwork.placeholder)
                    artworkRows.append((item, station.artworkURL))
                    item.handler = { [weak self] _, completion in
                        guard let self, self.navigation.canNavigate, self.player.connected,
                              self.player.connectionRevision == accountRevision,
                              self.player.visibleStations.contains(where: { $0.id == station.id }) else { completion(); return }
                        self.player.error = nil
                        self.pendingStation = station.id
                        self.pendingConnectionRevision = self.player.connectionRevision
                        if self.player.stationToken == station.id, self.player.currentTrack != nil {
                            if !self.player.isPlaying { self.player.play() }
                        } else { self.player.selectStation(token: station.id) }
                        self.pendingPlaybackRevision = self.player.playbackActionRevision
                        completion()
                        self.update()
                    }
                    return item
                }
            }
            if player.connected, let error = player.error {
                let item = CPListItem(text: "Playback unavailable", detailText: error)
                item.isEnabled = false
                items.insert(item, at: 0)
            }
            stationArtwork.update(rows: artworkRows, accountRevision: player.connectionRevision)
            stationsTemplate.updateSections([CPListSection(items: items)])
        }
        stationsTemplate.trailingNavigationBarButtons.forEach {
            $0.isEnabled = navigation.ready && player.connected && !player.isRefreshingStations
        }
        if !player.connected {
            pendingStation = nil; pendingConnectionRevision = nil; pendingPlaybackRevision = nil
            if navigation.canNavigate {
                if controller.presentedTemplate != nil {
                    stationSortList = nil
                    performNavigation("dismiss signed-out modal") { controller.dismissTemplate(animated: false, completion: $0) }
                } else if controller.templates.count > 1 {
                    performNavigation("return to signed-out root") { controller.popToRootTemplate(animated: false, completion: $0) }
                }
            }
        }
        let ratings = [player.canRate, player.liked, player.disliked]
        if ratingState != ratings {
            ratingState = ratings
            let like = CPNowPlayingImageButton(image: UIImage(systemName: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup")!) { [weak self] _ in
                guard let self, self.player.canRate else { return }
                self.player.rateCurrentTrack(positive: true)
            }
            let dislike = CPNowPlayingImageButton(image: UIImage(systemName: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown")!) { [weak self] _ in
                guard let self, self.player.canRate else { return }
                self.player.rateCurrentTrack(positive: false)
            }
            like.isEnabled = player.canRate; dislike.isEnabled = player.canRate
            like.isSelected = player.liked; dislike.isSelected = player.disliked
            CPNowPlayingTemplate.shared.updateNowPlayingButtons([dislike, like])
        }
        if let pendingStation {
            guard pendingConnectionRevision == player.connectionRevision, pendingPlaybackRevision == player.playbackActionRevision else {
                self.pendingStation = nil; pendingConnectionRevision = nil; return
            }
            if player.error != nil || (!player.isLoading && player.stationToken != pendingStation) {
                self.pendingStation = nil; pendingConnectionRevision = nil
            } else if player.stationToken == pendingStation, player.isPlaying, player.currentTrack != nil, navigation.canNavigate {
                self.pendingStation = nil; pendingConnectionRevision = nil
                if controller.topTemplate !== CPNowPlayingTemplate.shared {
                    performNavigation("show playing station") { completion in
                        controller.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: completion)
                    }
                }
            }
        }
    }
}
