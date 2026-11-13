import AVFoundation
import Foundation

/// Apple audio implementation; owns AVPlayer and every item/time observer.
@MainActor
final class AVPlayerPlayback: AudioPlayback {
    private let player = AVPlayer()
    private let defaults: UserDefaults
    private let activation: PlaybackActivation
    private var proxyLoader: AudioProxyLoader?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var shouldPlay = false
    private var isPreparing = false
    private var seekStarted = false
    private var itemObservation: NSKeyValueObservation?
    var onProgress: ((Double, Double, Bool) -> Void)?
    var onEnd: (() -> Void)?
    var onFailure: ((String) -> Void)?
    var volume = 0.5 { didSet { player.volume = Float(volume) } }
    var canResume: Bool { player.currentItem.map { $0.status != .failed } ?? false }
    private var elapsed: Double { player.currentTime().seconds.isFinite ? max(0, player.currentTime().seconds) : 0 }
    private var duration: Double {
        let value = player.currentItem?.duration.seconds ?? 0
        return value.isFinite ? max(0, value) : 0
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if os(iOS) || os(tvOS) || os(visionOS)
        activation = PlaybackActivation(operation: { await PlaybackAudioSession.activate() })
        #else
        activation = PlaybackActivation()
        #endif
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.5, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if !self.isPreparing { self.onProgress?(self.elapsed, self.duration, self.player.rate > 0) }
            }
        }
    }

    isolated deinit {
        activation.cancel()
        proxyLoader?.cancel()
        if let timeObserver { player.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
    }

    private func requestPlayback() {
        guard shouldPlay, !isPreparing, let item = player.currentItem else { return }
        activation.request { [weak self, weak item] in
            guard let self, let item, self.player.currentItem === item,
                  self.shouldPlay, !self.isPreparing, item.status != .failed else { return }
            self.player.play()
        } onFailure: { [weak self, weak item] in
            guard let self, let item, self.player.currentItem === item, self.shouldPlay else { return }
            self.shouldPlay = false
            self.onFailure?("Could not activate audio playback. Please try again.")
        }
    }
    func play() {
        shouldPlay = true
        requestPlayback()
    }
    func pause() {
        activation.cancel()
        shouldPlay = false; player.pause()
        if !isPreparing { onProgress?(elapsed, duration, false) }
    }
    func clear() {
        activation.cancel()
        shouldPlay = false; isPreparing = false; seekStarted = false
        player.pause()
        player.replaceCurrentItem(with: nil)
        itemObservation = nil
        proxyLoader?.cancel(); proxyLoader = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        endObserver = nil; failureObserver = nil
        onProgress?(0, 0, false)
    }
    /// Release this player's audio resources before the process exits. Never change device volume.
    func shutdown() {
        clear()
        if let timeObserver { player.removeTimeObserver(timeObserver); self.timeObserver = nil }
        onProgress = nil; onEnd = nil; onFailure = nil
        #if os(iOS) || os(tvOS) || os(visionOS)
        PlaybackAudioSession.deactivate()
        #endif
    }
    func start(_ url: URL) { start(url, at: 0) }
    func start(_ url: URL, at position: Double) {
        clear()
        let item: AVPlayerItem
        let proxy = PandoraProxySettings.read(defaults)
        if defaults.bool(forKey: "proxyAudio"), proxy.mode != .system {
            guard proxy.valid else { onFailure?("The audio proxy host or port is invalid."); return }
            let loader = AudioProxyLoader(url: url, proxy: proxy)
            proxyLoader = loader
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)!
            components.scheme = "mercury-stream"
            let asset = AVURLAsset(url: components.url!)
            asset.resourceLoader.setDelegate(loader, queue: .main)
            item = AVPlayerItem(asset: asset)
        } else { item = AVPlayerItem(url: url) }
        shouldPlay = true
        isPreparing = position.isFinite && position > 0
        player.replaceCurrentItem(with: item)
        itemObservation = item.observe(\.status, options: [.new, .initial]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self, self.player.currentItem === item else { return }
                if item.status == .failed {
                    self.shouldPlay = false; self.isPreparing = false
                    self.player.pause()
                    self.onFailure?("The Pandora audio stream could not be played. Press Play to retry or Skip for another track.")
                } else if item.status == .readyToPlay, self.isPreparing, !self.seekStarted {
                    self.seekStarted = true
                    self.player.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
                        Task { @MainActor in
                            guard let self, self.player.currentItem === item else { return }
                            self.isPreparing = false
                            if finished {
                                if self.shouldPlay { self.requestPlayback() }
                            } else {
                                self.onFailure?("The saved playback position could not be restored.")
                            }
                        }
                    }
                }
            }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.player.currentItem === item else { return }
                self.onEnd?()
            }
        }
        failureObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.player.currentItem === item else { return }
                self.player.pause()
                if !self.isPreparing { self.onProgress?(self.elapsed, self.duration, false) }
                self.onFailure?("The Pandora stream was interrupted. Press Play to retry or Skip for another track.")
            }
        }
        player.volume = Float(volume)
        if !isPreparing { requestPlayback() }
    }
}

/// Guards asynchronous audio activation independently of AVPlayer. Canceling a
/// request invalidates even a completion from an API that ignores cancellation.
@MainActor
final class PlaybackActivation {
    private let operation: (@Sendable () async -> Bool)?
    private var task: Task<Void, Never>?
    private var generation = 0

    init(operation: (@Sendable () async -> Bool)? = nil) { self.operation = operation }
    isolated deinit { task?.cancel() }

    func cancel() {
        generation += 1
        task?.cancel(); task = nil
    }

    func request(onReady: @escaping @MainActor () -> Void,
                 onFailure: @escaping @MainActor () -> Void) {
        cancel()
        guard let operation else { onReady(); return } // Mac has no AVAudioSession.
        let attempt = generation
        task = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            let success = await operation()
            guard !Task.isCancelled, let self, self.generation == attempt else { return }
            self.task = nil
            if success { onReady() } else { onFailure() }
        }
    }
}

#if os(iOS) || os(tvOS) || os(visionOS)
/// The serial queue also orders shutdown behind any pending activation. Both
/// category changes and activation can block, so neither runs on the UI thread.
/// This path supports iOS/tvOS/visionOS 26 as well as newer systems.
private nonisolated enum PlaybackAudioSession {
    private static let queue = DispatchQueue(label: "app.mercuryradio.audio-session", qos: .userInitiated)

    static func activate() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                do {
                    let session = AVAudioSession.sharedInstance()
                    if session.category != .playback || session.mode != .default {
                        try session.setCategory(.playback, mode: .default)
                    }
                    try session.setActive(true)
                    continuation.resume(returning: true)
                } catch { continuation.resume(returning: false) }
            }
        }
    }

    static func deactivate() {
        queue.async {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
}
#endif

/// Byte-range accounting for servers that ignore Range and return a full body.
/// Chunks are forwarded as they arrive; no whole-song buffer or disk cache.
nonisolated struct AudioProxyDelivery {
    var skip: Int64
    var remaining: Int64?
    mutating func consume(_ data: Data) -> Data {
        let dropped = min(data.count, Int(clamping: skip))
        skip -= Int64(dropped)
        let available = data.count - dropped
        let count = remaining.map { min(available, Int(clamping: $0)) } ?? available
        if let remaining { self.remaining = max(0, remaining - Int64(count)) }
        return data.subdata(in: dropped..<(dropped + count))
    }
    var complete: Bool { remaining == 0 }
}

/// Public AVAssetResourceLoader/URLSession bridge for optional audio proxying.
/// Both delegates run on the main queue so AVFoundation requests stay actor-owned.
@MainActor private final class AudioProxyLoader: NSObject, @preconcurrency AVAssetResourceLoaderDelegate,
    @preconcurrency URLSessionDataDelegate {
    private let source: URL
    private let configuration: URLSessionConfiguration
    private lazy var session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
    private struct Pending {
        let loading: AVAssetResourceLoadingRequest
        let start: Int64
        var delivery: AudioProxyDelivery
        let task: URLSessionDataTask
    }
    private var pending: [Int: Pending] = [:]
    init(url: URL, proxy: PandoraProxySettings) {
        source = url; configuration = proxy.configuration()
        // Streaming may legitimately run for the duration of a long song.
        configuration.timeoutIntervalForResource = 60 * 60
        super.init()
    }
    func cancel() {
        for value in pending.values {
            if !value.loading.isCancelled { value.loading.finishLoading(with: URLError(.cancelled)) }
            value.task.cancel()
        }
        pending.removeAll(); session.invalidateAndCancel()
    }
    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource loading: AVAssetResourceLoadingRequest) -> Bool {
        let data = loading.dataRequest
        let requested = max(0, data?.requestedOffset ?? 0)
        let start = max(requested, data?.currentOffset ?? requested)
        let all = data?.requestsAllDataToEndOfResource == true
        let length = max(0, Int64(data?.requestedLength ?? 2) - (start - requested))
        if !all && length == 0 { loading.finishLoading(); return true }
        let (end, overflow) = start.addingReportingOverflow(max(1, length) - 1)
        var request = URLRequest(url: source)
        request.setValue(all ? "bytes=\(start)-" : "bytes=\(start)-\(overflow ? Int64.max : end)", forHTTPHeaderField: "Range")
        let task = session.dataTask(with: request)
        pending[task.taskIdentifier] = Pending(loading: loading, start: start,
            delivery: AudioProxyDelivery(skip: 0, remaining: all ? nil : length), task: task)
        task.resume()
        return true
    }
    func resourceLoader(_ resourceLoader: AVAssetResourceLoader, didCancel loadingRequest: AVAssetResourceLoadingRequest) {
        guard let value = pending.first(where: { $0.value.loading === loadingRequest }) else { return }
        pending.removeValue(forKey: value.key)?.task.cancel()
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard var value = pending[dataTask.taskIdentifier], !value.loading.isCancelled,
              let response = response as? HTTPURLResponse, [200, 206].contains(response.statusCode) else {
            fail(dataTask); completionHandler(.cancel); return
        }
        if response.statusCode == 206 {
            guard response.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes \(value.start)-") == true else {
                fail(dataTask); completionHandler(.cancel); return
            }
        } else { value.delivery.skip = value.start }
        if let info = value.loading.contentInformationRequest {
            let type = (response.mimeType ?? "audio/mpeg").lowercased()
            info.contentType = type.contains("wav") ? "com.microsoft.waveform-audio" :
                (type.contains("aac") ? "public.aac-audio" :
                 (type.contains("mp4") || type.contains("m4a") ? "public.mpeg-4-audio" : "public.mp3"))
            let total = response.value(forHTTPHeaderField: "Content-Range")?.split(separator: "/").last.flatMap { Int64($0) }
            info.contentLength = max(0, total ?? response.expectedContentLength)
            info.isByteRangeAccessSupported = response.statusCode == 206
        }
        pending[dataTask.taskIdentifier] = value
        completionHandler(.allow)
    }
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard var value = pending[dataTask.taskIdentifier], !value.loading.isCancelled else { return }
        let chunk = value.delivery.consume(data)
        if !chunk.isEmpty { value.loading.dataRequest?.respond(with: chunk) }
        if value.delivery.complete {
            pending.removeValue(forKey: dataTask.taskIdentifier)
            value.loading.finishLoading(); dataTask.cancel()
        } else { pending[dataTask.taskIdentifier] = value }
    }
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let value = pending.removeValue(forKey: task.taskIdentifier), !value.loading.isCancelled else { return }
        if error != nil { value.loading.finishLoading(with: PandoraError.transport) }
        else { value.loading.finishLoading() }
    }
    private func fail(_ task: URLSessionTask) {
        guard let value = pending.removeValue(forKey: task.taskIdentifier), !value.loading.isCancelled else { return }
        value.loading.finishLoading(with: PandoraError.transport)
    }
}
