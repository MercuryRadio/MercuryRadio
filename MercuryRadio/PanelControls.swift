import SwiftUI

/// Shared player options in the main window and mini-player.
struct PanelOptionsMenu: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @Environment(\.openSettings) private var openSettings
    let panel: PandoraPanels.Panel
    var body: some View {
        if panel == .stations {
            StationPanelMenuButton(kind: .options)
        } else {
            Menu {
                Toggle("Always on Top", isOn: $panels.alwaysOnTop)
                if panel == .player {
                    Divider()
                    if player.connected {
                        Button(panels.isVisible(.stations) ? "Hide Stations" : "Show Stations", systemImage: "list.bullet") {
                            panels.toggleVisibility(.stations)
                        }
                        Button(panels.isVisible(.songInfo) ? "Hide History" : "Show History", systemImage: "clock.arrow.circlepath") {
                            panels.toggleVisibility(.songInfo)
                        }
                        Button(panels.compact.contains(.player) ? "Open Main Window" : "Switch to Mini Player",
                               systemImage: panels.compact.contains(.player) ? "pip.exit" : "pip.enter") {
                            panels.toggleCompact(.player)
                        }
                        Divider()
                        Button("Tired of This Song", systemImage: "zzz", action: player.tiredOfSong)
                            .disabled(!player.canRate)
                        if let track = player.currentTrack {
                            Divider()
                            PandoraLinkMenu(song: PandoraHistorySong(track))
                        }
                        Divider()
                    }
                    Button("Settings…", systemImage: "gearshape") { openSettings() }
                    if player.connected {
                        Divider()
                        Button("Sign Out", systemImage: "person.crop.circle.badge.xmark", action: player.signOut)
                    }
                }
            } label: { Image(systemName: "ellipsis").frame(width: 22, height: 24) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .help(panel == .player ? "More options" : (panel == .stations ? "Station options" : "Song Info options"))
                .accessibilityLabel(panel == .player ? "More options" : (panel == .stations ? "Station options" : "Song Info options"))
        }
    }
}

/// Native menus are built once per click and kept intact while AppKit tracks
/// the pointer, regardless of SwiftUI playback or station-list updates.
struct StationPanelMenuButton: NSViewRepresentable {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    let kind: NativeStationMenuButton.Kind
    func makeNSView(context: Context) -> NativeStationMenuButton {
        NativeStationMenuButton(player: player, panels: panels, kind: kind)
    }
    func updateNSView(_ view: NativeStationMenuButton, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NativeStationMenuButton, context: Context) -> CGSize? {
        nsView.intrinsicContentSize
    }
}

final class NativeStationMenuButton: NSButton {
    enum Kind { case options, sort }
    private let player: PlayerModel
    private weak var panels: PandoraPanels?
    private let kind: Kind
    private let defaults: UserDefaults
    init(player: PlayerModel, panels: PandoraPanels, kind: Kind, defaults: UserDefaults = .standard) {
        self.player = player
        self.panels = panels
        self.kind = kind
        self.defaults = defaults
        super.init(frame: .zero)
        image = NSImage(systemSymbolName: kind == .options ? "ellipsis" : "arrow.up.arrow.down", accessibilityDescription: nil)
        imagePosition = .imageOnly
        isBordered = false
        setButtonType(.momentaryPushIn)
        contentTintColor = .secondaryLabelColor
        toolTip = kind == .options ? "Station options" : "Sort stations"
        setAccessibilityLabel(toolTip)
        target = self
        action = #selector(showMenu)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var intrinsicContentSize: NSSize {
        kind == .options ? NSSize(width: 22, height: 24) : NSSize(width: 20, height: 18)
    }
    @objc private func showMenu() {
        let menu = makeMenu()
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.minY), in: self)
    }
    func makeMenu() -> NSMenu {
        let menu = NSMenu(title: kind == .options ? "Station options" : "Sort stations")
        menu.autoenablesItems = false
        if kind == .options {
            let top = NSMenuItem(title: "Always on Top", action: #selector(toggleAlwaysOnTop), keyEquivalent: "")
            top.target = self
            top.state = panels?.alwaysOnTop == true ? .on : .off
            menu.addItem(top)
            menu.addItem(.separator())
            let sort = NSMenuItem(title: "Sort stations", action: nil, keyEquivalent: "")
            sort.submenu = makeSortMenu()
            menu.addItem(sort)
            menu.addItem(.separator())
            let refresh = NSMenuItem(title: "Refresh Stations", action: #selector(refreshStations), keyEquivalent: "")
            refresh.target = self
            refresh.isEnabled = player.connected && !player.isRefreshingStations
            menu.addItem(refresh)
        } else {
            for item in makeSortMenu().items {
                item.menu?.removeItem(item)
                menu.addItem(item)
            }
        }
        return menu
    }
    private func makeSortMenu() -> NSMenu {
        let menu = NSMenu(title: "Sort stations")
        menu.autoenablesItems = false
        let order = StationOrder(rawValue: defaults.string(forKey: "stationOrder") ?? "") ?? .recentlyPlayed
        for choice in StationOrder.allCases {
            let item = NSMenuItem(title: choice.title, action: #selector(selectSort(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = choice.rawValue
            item.state = choice == order ? .on : .off
            menu.addItem(item)
        }
        return menu
    }
    @objc private func toggleAlwaysOnTop() { panels?.alwaysOnTop.toggle() }
    @objc private func refreshStations() { player.refreshStations() }
    @objc private func selectSort(_ item: NSMenuItem) {
        guard let raw = item.representedObject as? String, let order = StationOrder(rawValue: raw) else { return }
        defaults.set(order.rawValue, forKey: "stationOrder")
    }
}
