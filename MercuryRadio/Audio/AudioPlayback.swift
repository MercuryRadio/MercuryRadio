import Foundation

/// Platform audio adapter. Service events select tracks; this interface plays them.
@MainActor
protocol AudioPlayback: AnyObject {
    var volume: Double { get set }
    var canResume: Bool { get }
    var onProgress: ((Double, Double, Bool) -> Void)? { get set }
    var onEnd: (() -> Void)? { get set }
    var onFailure: ((String) -> Void)? { get set }
    func start(_ url: URL)
    func start(_ url: URL, at position: Double)
    func play()
    func pause()
    func clear()
    func shutdown()
}

// Fixture adapters can release their current item without platform-specific session handling.
extension AudioPlayback {
    func shutdown() { clear() }
}
