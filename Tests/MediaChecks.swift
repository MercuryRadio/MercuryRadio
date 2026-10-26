import AppKit
import Foundation
import CoreAudio

/// Muted probe through the production audio adapter, independent of Pandora login.
@main
struct MediaChecks {
    /// Read-only snapshot: this probe never adjusts system volume, mute, or device selection.
    private static func hardwareAudioState() -> [String: UInt32] {
        var values: [String: UInt32] = [:]
        for (name, selector, scope) in [("output", kAudioHardwarePropertyDefaultOutputDevice, kAudioDevicePropertyScopeOutput),
                                         ("input", kAudioHardwarePropertyDefaultInputDevice, kAudioDevicePropertyScopeInput)] {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var device = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
            guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device) == noErr else { continue }
            values[name + ".device"] = device
            for channel in [UInt32(0), 1, 2] {
                for property in [kAudioDevicePropertyVolumeScalar, kAudioDevicePropertyMute] {
                    var address = AudioObjectPropertyAddress(mSelector: property, mScope: scope, mElement: channel)
                    guard AudioObjectHasProperty(device, &address) else { continue }
                    var value = UInt32(0), size = UInt32(MemoryLayout<UInt32>.size)
                    if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr {
                        values["\(name).\(channel).\(property)"] = value
                    }
                }
            }
        }
        return values
    }
    @MainActor static func main() async {
        let arguments = CommandLine.arguments
        let fixturePort = arguments.count == 4 && ["--proxy-fixture-port", "--socks-fixture-port"].contains(arguments[2]) ? Int(arguments[3]) : nil
        guard arguments.count == 2 || fixturePort != nil, let url = URL(string: arguments[1]),
              ["https", "file"].contains(url.scheme ?? "") ||
                (fixturePort != nil && url.scheme == "http" && url.host == "mercury-fixture.invalid") else {
            print("Usage: check-media.sh https://host/audio.mp3"); exit(1)
        }
        NSApplication.shared.setActivationPolicy(.prohibited)
        let suite = "Mercury.MediaChecks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        if let fixturePort {
            guard (1...65535).contains(fixturePort) else { exit(1) }
            defaults.set(arguments[2] == "--socks-fixture-port" ? "socks" : "http", forKey: "proxyMode")
            defaults.set("127.0.0.1", forKey: "proxyHost")
            defaults.set(fixturePort, forKey: "proxyPort")
            defaults.set(true, forKey: "proxyAudio")
        }
        let audio = AVPlayerPlayback(defaults: defaults)
        audio.volume = 0
        var elapsed = 0.0
        var duration = 0.0
        var failure: String?
        audio.onProgress = { elapsed = $0; duration = $1; _ = $2 }
        audio.onFailure = { failure = $0 }
        audio.start(url)
        defer { audio.clear() }
        do {
            for _ in 0..<100 {
                try await Task.sleep(for: .milliseconds(200))
                if let failure {
                    print("Native audio adapter failed: \(failure)")
                    exit(1)
                }
                if elapsed > 0.25 && duration > 0 {
                    audio.pause()
                    guard audio.canResume else {
                        print("Native audio adapter could not resume a paused item"); exit(1)
                    }
                    audio.play()
                    let pausedAt = elapsed
                    for _ in 0..<20 {
                        try await Task.sleep(for: .milliseconds(100))
                        if elapsed > pausedAt { break }
                    }
                    guard elapsed > pausedAt else {
                        print("Native audio adapter did not advance after resume"); exit(1)
                    }
                    let resumeAt = min(5, duration / 2)
                    audio.clear()
                    guard elapsed == 0, duration == 0, !audio.canResume else {
                        print("Native audio adapter did not clear playback state"); exit(1)
                    }
                    audio.start(url, at: resumeAt)
                    audio.pause() // pausing during initial buffering must win
                    try await Task.sleep(for: .milliseconds(700))
                    var playedWhilePaused = false
                    audio.onProgress = { elapsed = $0; duration = $1; if $2 { playedWhilePaused = true } }
                    try await Task.sleep(for: .milliseconds(500))
                    guard !playedWhilePaused else { print("Seek completion ignored Pause"); exit(1) }
                    audio.play()
                    for _ in 0..<15 {
                        try await Task.sleep(for: .milliseconds(100))
                        if elapsed > resumeAt + 0.1 { break }
                    }
                    guard failure == nil, elapsed > resumeAt + 0.1 else { print("Native audio adapter did not seek to the saved position"); exit(1) }
                    let peer = AVPlayerPlayback(defaults: defaults)
                    peer.volume = 0
                    var peerElapsed = 0.0
                    var peerFailure: String?
                    peer.onProgress = { peerElapsed = $0; _ = $1; _ = $2 }
                    peer.onFailure = { peerFailure = $0 }
                    peer.start(url)
                    defer { peer.shutdown() }
                    for _ in 0..<40 {
                        try await Task.sleep(for: .milliseconds(100))
                        if peerElapsed > 0.1 || peerFailure != nil { break }
                    }
                    guard peerElapsed > 0.1, peerFailure == nil else { print("Independent player failed to start"); exit(1) }
                    let hardwareBefore = hardwareAudioState()
                    // A second player must keep advancing through ordinary Pause too.
                    // This checks its clock and readable device state, not audible Discord output.
                    let peerBeforePause = peerElapsed
                    audio.pause()
                    for _ in 0..<25 {
                        try await Task.sleep(for: .milliseconds(100))
                        if peerElapsed > peerBeforePause + 0.1 { break }
                    }
                    guard audio.canResume, peerElapsed > peerBeforePause + 0.1, peerFailure == nil,
                          hardwareAudioState() == hardwareBefore else {
                        print("Pause changed audio device state or interrupted independent playback"); exit(1)
                    }
                    print("Pause passed: independent muted playback continues, device/volume/mute state unchanged")
                    let peerBefore = peerElapsed
                    audio.shutdown()
                    audio.shutdown() // repeated shutdown must be safe
                    for _ in 0..<25 {
                        try await Task.sleep(for: .milliseconds(100))
                        if peerElapsed > peerBefore + 0.1 { break }
                    }
                    guard !audio.canResume, peerElapsed > peerBefore + 0.1, peerFailure == nil,
                          hardwareAudioState() == hardwareBefore else {
                        print("Shutdown changed audio device state or interrupted independent playback"); exit(1)
                    }
                    print("Shutdown passed: own item released, independent muted playback continues, device/volume/mute state unchanged")
                    print("Native audio adapter passed: playback clock, pause/resume, saved-position seek, pause during preparation, and clear (muted)")
                    return
                }
            }
            print("Native audio adapter check timed out"); exit(1)
        } catch { print("Native audio adapter check cancelled"); exit(1) }
    }
}
