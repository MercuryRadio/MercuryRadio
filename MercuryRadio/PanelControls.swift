import SwiftUI

/// Native traffic-light drawing with a regular green button: Mercury compacts
/// windows instead of offering AppKit's zoom/tiling/Sidecar hover menu.
struct PanelWindowButtons: NSViewRepresentable {
    @EnvironmentObject private var panels: PandoraPanels
    let panel: PandoraPanels.Panel
    func makeNSView(context: Context) -> PanelTrafficLightsView {
        PanelTrafficLightsView(panels: panels, panel: panel)
    }
    func updateNSView(_ view: PanelTrafficLightsView, context: Context) {
        view.update(compact: panels.compact.contains(panel))
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: PanelTrafficLightsView, context: Context) -> CGSize? {
        CGSize(width: 56, height: 24)
    }
}

final class PanelTrafficLightsView: NSView {
    private weak var panels: PandoraPanels?
    private let panel: PandoraPanels.Panel
    private let green: NSButton
    init(panels: PandoraPanels, panel: PandoraPanels.Panel) {
        self.panels = panels
        self.panel = panel
        let red = NSWindow.standardWindowButton(.closeButton, for: .titled)!
        let yellow = NSWindow.standardWindowButton(.miniaturizeButton, for: .titled)!
        green = PanelCompactButton()
        super.init(frame: CGRect(x: 0, y: 0, width: 56, height: 24))
        for (index, button) in [red, yellow, green].enumerated() {
            button.frame.origin = CGPoint(x: CGFloat(index) * 20, y: (24 - button.frame.height) / 2)
            button.target = self
            button.isEnabled = true
            addSubview(button)
        }
        red.action = #selector(closePanel)
        yellow.action = #selector(minimizePanel)
        green.action = #selector(toggleCompact)
        red.setAccessibilityLabel("Close window")
        red.toolTip = "Close window"
        yellow.setAccessibilityLabel("Minimize to Dock")
        yellow.toolTip = "Minimize to Dock"
        update(compact: panels.compact.contains(panel))
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override var intrinsicContentSize: NSSize { NSSize(width: 56, height: 24) }
    func update(compact: Bool) {
        green.setAccessibilityLabel(compact ? "Expand window" : "Compact window")
        green.toolTip = compact ? "Expand window" : "Compact window"
    }
    @objc private func closePanel() { panels?.close(panel) }
    @objc private func minimizePanel() { panels?.minimize(panel) }
    @objc private func toggleCompact() { panels?.toggleCompact(panel) }
}

/// A regular button with traffic-light drawing. A copied system zoom cell
/// expects private methods on AppKit's own button subclass and can crash when
/// the window is presented. Keep input and accessibility on a public NSButton.
final class PanelCompactButton: NSButton {
    private var hovering = false
    private var hoverTracking: NSTrackingArea?
    init() {
        let nativeFrame = NSWindow.standardWindowButton(.zoomButton, for: .titled)!.frame
        super.init(frame: nativeFrame)
        setButtonType(.momentaryPushIn)
        isBordered = false
        title = ""
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func updateTrackingAreas() {
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        hoverTracking = area
        super.updateTrackingAreas()
    }
    override func mouseEntered(with event: NSEvent) { hovering = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovering = false; needsDisplay = true }
    override func draw(_ dirtyRect: NSRect) {
        let diameter = min(bounds.width, bounds.height) - 2
        let circle = NSBezierPath(ovalIn: NSRect(x: bounds.midX - diameter / 2,
                                                y: bounds.midY - diameter / 2,
                                                width: diameter, height: diameter))
        let color = isEnabled ? NSColor.systemGreen : NSColor.disabledControlTextColor
        (isHighlighted ? color.blended(withFraction: 0.2, of: .black)! : color).setFill()
        circle.fill()
        NSColor.black.withAlphaComponent(0.12).setStroke()
        circle.lineWidth = 0.5
        circle.stroke()
        if isEnabled && (hovering || isHighlighted) {
            let glyph = NSBezierPath()
            glyph.move(to: CGPoint(x: bounds.midX - 3, y: bounds.midY))
            glyph.line(to: CGPoint(x: bounds.midX + 3, y: bounds.midY))
            glyph.move(to: CGPoint(x: bounds.midX, y: bounds.midY - 3))
            glyph.line(to: CGPoint(x: bounds.midX, y: bounds.midY + 3))
            NSColor.black.withAlphaComponent(0.65).setStroke()
            glyph.lineWidth = 1
            glyph.stroke()
        }
    }
}

/// Equal side insets center the title on the window, independently of its controls.
struct ExpandedPanelTitle: View {
    let title: String
    var showsLogo = false
    var body: some View {
        HStack(spacing: 6) {
            if showsLogo { MercuryMark().frame(width: 16, height: 16) }
            Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 74)
        .allowsHitTesting(false)
    }
}

/// Keep the same trailing options entry point in expanded and compact windows.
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
                        Button(panels.isVisible(.songInfo) ? "Hide Song Info" : "Show Song Info", systemImage: "clock.arrow.circlepath") {
                            panels.toggleVisibility(.songInfo)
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

/// Sits behind SwiftUI content so controls retain their own hit targets.
struct PanelBackgroundDrag: View {
    @ObservedObject var panels: PandoraPanels
    let panel: PandoraPanels.Panel
    var compactOnDoubleClick = false
    @State private var dragging = false
    var body: some View {
        let respondsToDoubleClick = compactOnDoubleClick || panels.compact.contains(panel)
        Color.clear.contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3).onChanged { value in
                let point = NSEvent.mouseLocation
                if !dragging {
                    dragging = true
                    let start = CGPoint(x: point.x - value.translation.width, y: point.y + value.translation.height)
                    panels.beginDrag(panel, point: start, independent: NSEvent.modifierFlags.contains(.option))
                }
                panels.updateDrag(point: point, snapping: !NSEvent.modifierFlags.contains(.option))
            }.onEnded { _ in
                panels.updateDrag(point: NSEvent.mouseLocation, snapping: !NSEvent.modifierFlags.contains(.option))
                panels.endDrag(); dragging = false
            })
            .onTapGesture(count: 2) { if respondsToDoubleClick { panels.toggleCompact(panel) } }
            .accessibilityHidden(true)
    }
}

struct CompactPlayerView: View {
    @EnvironmentObject private var player: PlayerModel
    var body: some View {
        HStack(spacing: 5) {
            PanelWindowButtons(panel: .player).fixedSize().padding(.trailing, 6)
            Button(action: player.toggle) { Image(systemName: player.isPlaying || player.isLoading ? "pause.fill" : "play.fill") }
                .buttonStyle(MercuryPlaybackButtonStyle(size: 18)).disabled(!player.connected || player.stationToken == nil).accessibilityLabel("Play / pause")
            Button(action: player.next) { Image(systemName: "forward.end.fill") }
                .buttonStyle(MercuryPlaybackButtonStyle(size: 18)).disabled(!player.connected || player.stationToken == nil || player.isLoading).accessibilityLabel("Skip song")
            Button { player.rateCurrentTrack(positive: true) } label: { Image(systemName: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup") }
                .buttonStyle(MercuryPlaybackButtonStyle(size: 18)).disabled(!player.canRate).accessibilityLabel(player.liked ? "Remove thumbs up" : "Like song").padding(.leading, 4)
            Button { player.rateCurrentTrack(positive: false) } label: { Image(systemName: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown") }
                .buttonStyle(MercuryPlaybackButtonStyle(size: 18)).disabled(!player.canRate).accessibilityLabel(player.disliked ? "Remove thumbs down" : "Dislike song")
            Text("\(mercuryTime(player.elapsed))/\(mercuryTime(player.duration))")
                .font(.system(size: 10, design: .monospaced)).fixedSize().padding(.horizontal, 4)
                .accessibilityLabel("Playback time")
                .accessibilityValue("\(mercuryTime(player.elapsed)) of \(mercuryTime(player.duration))")
            MercuryVolumeSlider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), compact: true)
                .frame(height: 14).frame(minWidth: 24, maxWidth: 45).accessibilityLabel("Volume")
            Spacer(minLength: 0)
            PanelOptionsMenu(panel: .player)
        }.buttonStyle(.plain).font(.system(size: 11)).padding(.horizontal, 10).frame(height: 36)
    }
}

struct TrackTicker: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var textWidth: CGFloat = 0
    @State private var start = Date()
    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || textWidth <= geometry.size.width)) { context in
                let travel = max(0, context.date.timeIntervalSince(start) - 2) * 28
                let offset = textWidth > geometry.size.width && !reduceMotion ? travel.truncatingRemainder(dividingBy: max(1, textWidth + 32)) : 0
                HStack(spacing: 32) {
                    Text(text).fixedSize()
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                    if textWidth > geometry.size.width && !reduceMotion { Text(text).fixedSize() }
                }.offset(x: -offset).frame(maxHeight: .infinity)
            }
        }.clipped().accessibilityElement(children: .ignore).accessibilityLabel(text)
            .onChange(of: text) { start = Date() }
    }
}
