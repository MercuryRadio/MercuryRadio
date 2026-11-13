import Foundation

@MainActor private final class DelayedActivation {
    var replies: [CheckedContinuation<Bool, Never>] = []
    func activate() async -> Bool {
        await withCheckedContinuation { replies.append($0) }
    }
}

/// No AVPlayer instance, audio device, simulator, network, or login is needed.
@main struct AudioActivationChecks {
    @MainActor static func main() async throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw NSError(domain: "AudioActivationChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
            checks += 1
        }
        func wait(_ condition: () -> Bool) async throws {
            for _ in 0..<1000 {
                if condition() { return }
                try await Task.sleep(for: .milliseconds(1))
            }
            try check(false, "Timed out waiting for activation")
        }
        let delayed = DelayedActivation()
        let activation = PlaybackActivation(operation: { await delayed.activate() })
        var starts: [String] = []
        var failures = 0
        activation.request { starts.append("first") } onFailure: { failures += 1 }
        try await wait { delayed.replies.count == 1 }
        try check(starts.isEmpty, "Playback waits for activation to finish")
        delayed.replies.removeFirst().resume(returning: true)
        try await wait { starts == ["first"] }
        try check(failures == 0, "Successful activation starts playback without an error")

        activation.request { starts.append("paused") } onFailure: { failures += 1 }
        try await wait { delayed.replies.count == 1 }
        activation.cancel() // Pause, clear, and shutdown all use this path.
        delayed.replies.removeFirst().resume(returning: true)
        try await Task.sleep(for: .milliseconds(10))
        try check(starts == ["first"], "A late activation cannot restart canceled playback")

        activation.request { starts.append("old station") } onFailure: { failures += 1 }
        try await wait { delayed.replies.count == 1 }
        activation.request { starts.append("new station") } onFailure: { failures += 1 }
        try await wait { delayed.replies.count == 2 }
        delayed.replies.removeFirst().resume(returning: false)
        try await Task.sleep(for: .milliseconds(10))
        try check(failures == 0 && starts == ["first"], "An old station's failure cannot affect its replacement")
        delayed.replies.removeFirst().resume(returning: true)
        try await wait { starts.count == 2 }
        try check(starts == ["first", "new station"], "Only the latest station starts after activation")

        activation.request { starts.append("failed") } onFailure: { failures += 1 }
        try await wait { delayed.replies.count == 1 }
        delayed.replies.removeFirst().resume(returning: false)
        try await wait { failures == 1 }
        try check(starts.count == 2, "Activation failure never starts playback")

        activation.request { starts.append("never queued") } onFailure: { failures += 1 }
        activation.cancel()
        try await Task.sleep(for: .milliseconds(10))
        try check(delayed.replies.isEmpty, "Cancel before execution avoids activating the session")
        let mac = PlaybackActivation()
        mac.request { starts.append("Mac") } onFailure: { failures += 1 }
        try check(starts.last == "Mac" && failures == 1, "Mac playback remains synchronous and skips AVAudioSession")
        print("Passed \(checks) audio activation checks (delayed fake session; no audio or network)")
    }
}
