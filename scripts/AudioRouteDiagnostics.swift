import Foundation
import CoreAudio

// CoreAudio property reads only; never opens an input/output stream.
func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, _ element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
}
func read<T: BitwiseCopyable>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal, element: AudioObjectPropertyElement = kAudioObjectPropertyElementMain) -> T? {
    var a = address(selector, scope, element), v = initial, size = UInt32(MemoryLayout<T>.size)
    guard AudioObjectHasProperty(object, &a), AudioObjectGetPropertyData(object, &a, 0, nil, &size, &v) == noErr else { return nil }
    return v
}
func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
    var a = address(selector), value: Unmanaged<CFString>?, size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(object, &a, 0, nil, &size, &value) == noErr, let value else { return nil }
    return value.takeRetainedValue() as String
}
func ids(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> [AudioObjectID] {
    var a = address(selector, scope), size = UInt32(0)
    guard AudioObjectGetPropertyDataSize(object, &a, 0, nil, &size) == noErr, size > 0 else { return [] }
    var values = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    let status = values.withUnsafeMutableBytes { AudioObjectGetPropertyData(object, &a, 0, nil, &size, $0.baseAddress!) }
    return status == noErr ? values : []
}
func device(_ id: AudioObjectID) -> [String: Any] {
    var d: [String: Any] = ["id": id, "name": string(id, kAudioObjectPropertyName) ?? "unknown"]
    d["sampleRate"] = read(id, kAudioDevicePropertyNominalSampleRate, Double(0))
    d["running"] = read(id, kAudioDevicePropertyDeviceIsRunningSomewhere, UInt32(0))
    d["alive"] = read(id, kAudioDevicePropertyDeviceIsAlive, UInt32(0))
    d["hogPID"] = read(id, kAudioDevicePropertyHogMode, Int32(0))
    for channel in UInt32(0)...2 {
        d["outputVolume.\(channel)"] = read(id, kAudioDevicePropertyVolumeScalar, Float(0), scope: kAudioDevicePropertyScopeOutput, element: channel)
        d["outputMute.\(channel)"] = read(id, kAudioDevicePropertyMute, UInt32(0), scope: kAudioDevicePropertyScopeOutput, element: channel)
    }
    return d
}
// The probe reads routing metadata only. It does not capture samples or change settings.
let duration = CommandLine.arguments.count == 1 ? 120 : (Double(CommandLine.arguments[1]) ?? .nan)
guard CommandLine.arguments.count <= 2, duration.isFinite, (1...600).contains(duration) else {
    fputs("Duration must be between 1 and 600 seconds.\n", stderr)
    exit(1)
}
let system = AudioObjectID(kAudioObjectSystemObject)
let deadline = Date().addingTimeInterval(duration)
var previous = ""
repeat {
    var snapshot: [String: Any] = [:]
    let output = read(system, kAudioHardwarePropertyDefaultOutputDevice, UInt32(0)) ?? 0
    let input = read(system, kAudioHardwarePropertyDefaultInputDevice, UInt32(0)) ?? 0
    snapshot["defaultOutput"] = output
    snapshot["defaultInput"] = input
    snapshot["devices"] = ids(system, kAudioHardwarePropertyDevices).sorted().map(device)
    snapshot["audioProcesses"] = ids(system, kAudioHardwarePropertyProcessObjectList).sorted().compactMap { id -> [String: Any]? in
        let bundle = string(id, kAudioProcessPropertyBundleID) ?? "unknown"
        guard bundle.lowercased().contains("discord") || bundle.lowercased().contains("mercury") else { return nil }
        return ["bundle": bundle, "pid": read(id, kAudioProcessPropertyPID, Int32(0)) ?? -1,
                "runningInput": read(id, kAudioProcessPropertyIsRunningInput, UInt32(0)) ?? 0,
                "runningOutput": read(id, kAudioProcessPropertyIsRunningOutput, UInt32(0)) ?? 0,
                "inputDevices": ids(id, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput),
                "outputDevices": ids(id, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeOutput)]
    }
    let data = try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys])
    let serialized = String(decoding: data, as: UTF8.self)
    if serialized != previous {
        snapshot["timestamp"] = ISO8601DateFormatter().string(from: Date())
        let record = try JSONSerialization.data(withJSONObject: snapshot, options: [.sortedKeys])
        print(String(decoding: record, as: UTF8.self))
        fflush(stdout)
        if previous.isEmpty { fputs("Audio routing capture started (metadata only).\n", stderr) }
        previous = serialized
    }
    if duration > 0 { Thread.sleep(forTimeInterval: 0.5) }
} while Date() < deadline
