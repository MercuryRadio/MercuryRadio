import AppKit
import Combine
import SwiftUI
#if canImport(Sparkle)
import Sparkle
#endif

/// Sparkle verifies signed updates. An unconfigured development build never
/// contacts a placeholder feed or offers an unverified replacement application.
@MainActor final class MercuryUpdater: ObservableObject {
    static let shared = MercuryUpdater()
    @Published private(set) var configured = false
    @Published private(set) var status = "Updates will be enabled when a signed release feed is configured."
    #if canImport(Sparkle)
    private var controller: SPUStandardUpdaterController?
    #endif
    static func configurationIsValid(feed: String?, publicKey: String?) -> Bool {
        guard let feed, let url = URL(string: feed), url.scheme == "https", let host = url.host,
              !host.hasSuffix(".invalid"), host != "example.com", url.user == nil, url.password == nil,
              let publicKey, let key = Data(base64Encoded: publicKey), key.count == 32 else { return false }
        return true
    }
    func start() {
        guard !configured, Self.configurationIsValid(
            feed: Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
            publicKey: Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String) else { return }
        #if canImport(Sparkle)
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        configured = true; status = "Updates are verified using Mercury Radio's release signing key."
        #endif
    }
    func check() {
        #if canImport(Sparkle)
        controller?.checkForUpdates(nil)
        #endif
    }
    var automaticallyChecks: Bool {
        get {
            #if canImport(Sparkle)
            controller?.updater.automaticallyChecksForUpdates ?? false
            #else
            false
            #endif
        }
        set {
            #if canImport(Sparkle)
            controller?.updater.automaticallyChecksForUpdates = newValue
            objectWillChange.send()
            #endif
        }
    }
    var automaticallyDownloads: Bool {
        get {
            #if canImport(Sparkle)
            controller?.updater.automaticallyDownloadsUpdates ?? false
            #else
            false
            #endif
        }
        set {
            #if canImport(Sparkle)
            controller?.updater.automaticallyDownloadsUpdates = newValue
            objectWillChange.send()
            #endif
        }
    }
}
struct AdvancedFeatureSettings: View {
    @ObservedObject private var updater = MercuryUpdater.shared
    @AppStorage("proxyMode") private var mode = "system"
    @AppStorage("proxyHost") private var host = ""
    @State private var portText = ""
    @AppStorage("proxyAudio") private var audio = false
    var body: some View {
        Form {
            Section("Network Proxy") {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.title3).foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Restart required after proxy changes").font(.callout.weight(.semibold))
                        Text("Quit and reopen Mercury Radio to apply changes. Trying to sign in again won’t apply the new proxy settings.")
                            .font(.callout).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                .background(.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(.orange.opacity(0.35)) }
                Picker("Connection", selection: $mode) {
                    Text("System Settings").tag("system")
                    Text("HTTP / HTTPS Proxy").tag("http")
                    Text("SOCKS Proxy").tag("socks")
                }
                if mode != "system" {
                    TextField("Host", text: $host, prompt: Text("127.0.0.1"))
                        .multilineTextAlignment(.trailing).accessibilityLabel("Proxy host")
                    TextField("Port", text: $portText, prompt: Text("8080"))
                        .multilineTextAlignment(.trailing).accessibilityLabel("Proxy port")
                    Toggle("Also proxy audio streams", isOn: $audio)
                    if !PandoraProxySettings.read().valid {
                        Text("Enter a hostname and a port from 1 to 65535.").foregroundStyle(.red).font(.caption)
                    }
                }
                Text("System proxy settings are used by default. App overrides do not support proxy authentication.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Software Updates") {
                Text(updater.status).font(.caption).foregroundStyle(.secondary)
                Toggle("Automatically check for updates", isOn: Binding(get: { updater.automaticallyChecks }, set: { updater.automaticallyChecks = $0 }))
                    .disabled(!updater.configured)
                Toggle("Automatically download updates", isOn: Binding(get: { updater.automaticallyDownloads }, set: { updater.automaticallyDownloads = $0 }))
                    .disabled(!updater.configured)
                Button("Check for Updates…", action: updater.check).disabled(!updater.configured)
            }
        }.formStyle(.grouped)
            .onAppear { portText = (UserDefaults.standard.object(forKey: "proxyPort") as? Int).map(String.init) ?? "" }
            .onChange(of: portText) { _, _ in savePort() }
            .onChange(of: mode) { _, _ in resetEmptyProxyFields() }
            .onDisappear { resetEmptyProxyFields() }
    }
    private func savePort() {
        let value = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { UserDefaults.standard.removeObject(forKey: "proxyPort") }
        else { UserDefaults.standard.set(Int(value) ?? 0, forKey: "proxyPort") }
    }
    private func resetEmptyProxyFields() {
        if host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { host = "" }
        if portText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { portText = "" }
        savePort()
    }
}
