import AVFoundation
import Foundation

@main
struct StreamRecoveryChecks {
    @MainActor static func main() async throws {
        var count = 0
        func check(_ condition: Bool, _ message: String) throws {
            guard condition else { throw NSError(domain: "StreamRecoveryChecks", code: 1, userInfo: [NSLocalizedDescriptionKey: message]) }
            count += 1
        }
        func wait(_ condition: () -> Bool) async throws {
            for _ in 0..<200 {
                if condition() { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            throw NSError(domain: "StreamRecoveryChecks", code: 2)
        }
        let policy = StreamRecovery(delays: [.milliseconds(10), .milliseconds(10), .milliseconds(10)])
        var retries = 0, failures = 0
        policy.schedule { retries += 1 } exhausted: { failures += 1 }
        policy.schedule { retries += 100 } exhausted: { failures += 100 }
        try await wait { retries == 1 }
        try check(retries == 1 && failures == 0, "Duplicate status and notification failures coalesce into one retry")
        for expected in 2...3 {
            policy.schedule { retries += 1 } exhausted: { failures += 1 }
            try await wait { retries == expected }
        }
        policy.schedule { retries += 1 } exhausted: { failures += 1 }
        policy.schedule { retries += 1 } exhausted: { failures += 1 }
        try check(retries == 3 && failures == 1, "Three retries exhaust once without an endless reconnect loop")
        policy.cancel()
        policy.schedule { retries += 1 } exhausted: { failures += 1 }
        policy.cancel()
        try await Task.sleep(for: .milliseconds(40))
        try check(retries == 3 && !policy.hasAttempts, "Pause/clear cancellation prevents a sleeping retry from restarting audio")
        policy.schedule { retries += 10 } exhausted: { failures += 1 }
        policy.cancel()
        policy.schedule { retries += 1 } exhausted: { failures += 1 }
        try await wait { retries == 4 }
        try check(retries == 4, "A replaced track's old retry cannot affect the next track")
        var date = Date(timeIntervalSince1970: 100)
        let timed = StreamRecovery(delays: [.milliseconds(10)], timeout: 60, now: { date })
        timed.schedule { retries += 100 } exhausted: { failures += 1 }
        date.addTimeInterval(61)
        try await wait { failures == 2 }
        try check(retries == 4 && timed.hasExpired, "A retry that outlives its total recovery budget cannot start playback")
        timed.cancel()
        try check(!timed.hasExpired && !timed.hasAttempts, "Successful stable playback can reset the recovery budget")
        for code in [NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost, NSURLErrorNotConnectedToInternet, NSURLErrorCannotConnectToHost] {
            try check(StreamRecovery.isTransient(NSError(domain: NSURLErrorDomain, code: code)), "Transient connectivity errors can retry")
        }
        let wrapped = NSError(domain: AVFoundationErrorDomain, code: AVError.unknown.rawValue,
                              userInfo: [NSUnderlyingErrorKey: NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)])
        try check(StreamRecovery.isTransient(wrapped), "Underlying dropped connections are recognized through AVFoundation wrappers")
        for code in [NSURLErrorServerCertificateUntrusted, NSURLErrorUnsupportedURL, NSURLErrorUserAuthenticationRequired, NSURLErrorBadServerResponse] {
            try check(!StreamRecovery.isTransient(NSError(domain: NSURLErrorDomain, code: code)), "Permanent security/format/auth failures do not retry")
        }
        try check(StreamRecovery.isTransient(nil), "Buffering stalls without an NSError receive bounded recovery")
        print("Passed \(count) stream recovery checks (no network, login, or audio hardware)")
    }
}
