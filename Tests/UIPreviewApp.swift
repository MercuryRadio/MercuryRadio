import AppKit
import SwiftUI

/// A separate development app, using fictional station/song data and a transport
/// that cannot send requests. No Keychain access or authenticated session.
nonisolated private struct OfflineTransport: PandoraTransport {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) { throw PandoraError.transport }
}
@main struct UIPreviewApp: App {
    @NSApplicationDelegateAdaptor(PreviewDelegate.self) var delegate
    var body: some Scene {
        Settings {
            if let panels = delegate.panels {
                AppearanceSettingsView().environmentObject(panels).environmentObject(panels.player)
                    .environmentObject(delegate.presence)
            }
        }
            .commands {
                CommandMenu("Preview") {
                    Button("Show Player") { delegate.panels?.showPlayer() }.keyboardShortcut("1")
                    Button("Show Stations") { delegate.panels?.showStations() }.keyboardShortcut("2")
                }
            }
    }
}
final class PreviewDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    @Published var panels: PandoraPanels?
    private let scrollbarStyling = MercuryScrollbarStyling()
    let presence = AppPresence(defaults: UserDefaults(suiteName: "Mercury.OfflinePreview")!, applyMode: { _ in })
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        scrollbarStyling.start()
        let player = PlayerModel(pandora: PandoraClient(transport: OfflineTransport()))
        let panels = PandoraPanels(player: player, defaults: UserDefaults(suiteName: "Mercury.OfflinePreview")!)
        self.panels = panels
        panels.loginDraftLoaded = true
        player.title = "The Quiet Between"
        player.artist = "Mercury Sessions"
        player.elapsed = 78; player.duration = 224
        player.stations = ["Ambient Focus", "Evening Acoustic", "Indie Discoveries", "Late Night Jazz", "Piano & Peace", "Sunday Morning", "Synthwave", "Warm Electronic"].enumerated().map {
            PandoraStation(stationToken: "fixture-\($0.offset)", stationName: $0.element, addedAt: Date(timeIntervalSince1970: Double($0.offset) * 86_400))
        }
        panels.launch()
        player.connected = true
        panels.mainWindow?.setFrame(CGRect(x: 100, y: 180, width: 340, height: 460), display: true)
    }
}
