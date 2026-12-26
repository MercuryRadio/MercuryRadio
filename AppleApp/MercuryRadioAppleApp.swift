import SwiftUI

@main
struct MercuryRadioAppleApp: App {
    #if os(iOS)
    @StateObject private var player = IOSPlaybackCoordinator.shared.player
    #else
    @StateObject private var player = PlayerModel()
    #endif
    var body: some Scene {
        WindowGroup {
            AppleRadioView().environmentObject(player)
        }
    }
}

struct AppleRadioView: View {
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var player: PlayerModel
    var body: some View {
        Group {
            if player.connected {
                #if os(tvOS)
                HStack(spacing: 64) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("Stations").font(.title)
                            ForEach(player.orderedStations) { station in
                                Button {
                                    player.selectStation(token: station.id)
                                } label: {
                                    Label(station.displayName, systemImage: player.stationToken == station.id ? "speaker.wave.2.fill" : "radio")
                                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            Button("Refresh Stations", action: player.refreshStations).disabled(player.isRefreshingStations)
                            Button("Sign Out", action: player.signOut)
                        }.padding()
                    }.frame(maxWidth: 520)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 36))
                    .focusSection()
                    AppleNowPlaying().frame(maxWidth: .infinity).focusSection()
                }.padding(48)
                .onPlayPauseCommand { if player.stationToken != nil { player.toggle() } }
                #elseif os(iOS)
                IOSPlayerNavigation()
                #else
                NavigationSplitView {
                    List {
                        ForEach(player.orderedStations) { station in
                            NavigationLink {
                                AppleNowPlaying().onAppear {
                                    if player.stationToken != station.id { player.selectStation(token: station.id) }
                                }
                            } label: {
                                Label(station.displayName, systemImage: player.stationToken == station.id ? "speaker.wave.2.fill" : "radio")
                            }
                        }
                    }
                    .navigationTitle("Stations")
                    .overlay { if player.visibleStations.isEmpty { ContentUnavailableView("No stations", systemImage: "radio", description: Text("Create a station on pandora.com, then refresh.")) } }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button("Sign Out", action: player.signOut) }
                        ToolbarItem(placement: .topBarTrailing) { Button("Refresh", systemImage: "arrow.clockwise", action: player.refreshStations).disabled(player.isRefreshingStations) }
                    }
                } detail: { AppleNowPlaying() }
                #endif
            } else { AppleSignIn() }
        }
        #if os(iOS)
        .task { IOSPlaybackCoordinator.shared.signInWithSavedLoginIfNeeded() }
        #endif
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { player.syncHistoryNow() }
            #if os(iOS)
            if phase != .active { player.checkpointPlayback() }
            #endif
        }
        .alert("Mercury Radio", isPresented: Binding(get: { player.error != nil }, set: { if !$0 { player.error = nil } })) {
            Button("OK") { player.error = nil }
        } message: { Text(player.error ?? "") }
    }
}

private struct AppleSignIn: View {
    @EnvironmentObject private var player: PlayerModel
    @State private var email = ""
    @State private var password = ""
    @State private var remember = false
    @State private var loaded = false
    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image("MercuryLogo")
                    .resizable().scaledToFit().frame(width: 96, height: 96)
                    .accessibilityHidden(true)
                Text("Mercury Radio").font(.largeTitle.bold())
                Text("Sign in to Pandora").font(.title2)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            TextField("Email", text: $email).textContentType(.username).disabled(player.isLoggingIn)
            #if os(iOS) || os(visionOS)
                .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            #endif
            SecureField("Password", text: $password).textContentType(.password).disabled(player.isLoggingIn)
            Toggle("Remember login in Keychain", isOn: $remember).disabled(player.isLoggingIn)
            if player.isLoggingIn {
                ProgressView("Signing in…")
                Button("Cancel", action: player.cancelLogin)
            } else {
                Button("Sign In") { player.signIn(email: email, password: password, remember: remember) }
                    .buttonStyle(.borderedProminent)
                    .disabled(email.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
            }
        }
        #if os(iOS) || os(visionOS)
        .textFieldStyle(.roundedBorder)
        #endif
        .padding(32).frame(maxWidth: 600)
        .onAppear {
            guard !loaded else { return }; loaded = true
            if let login = PandoraCredentials.read() { email = login.email; password = login.password; remember = true }
        }
        .onChange(of: player.connected) { if player.connected { password = "" } }
    }
}

#if os(tvOS) || os(visionOS)
private struct AppleNowPlaying: View {
    @EnvironmentObject private var player: PlayerModel
    @State private var palette = MercuryArtworkPalette.fallback.map { Color(red: $0.x, green: $0.y, blue: $0.z) }

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 20) {
                    AmbientArtwork(url: player.artworkURL, showsAmbient: false,
                                   onPaletteChange: { palette = $0 })
                        .aspectRatio(1, contentMode: .fit)
                        .frame(height: min(max(1, proxy.size.width - 48), max(160, proxy.size.height - playerChromeHeight)))
                        .clipShape(.rect(cornerRadius: 24))
                        .shadow(color: .black.opacity(0.28), radius: 18, y: 10)
                        .accessibilityHidden(true)
                    transport
                    metadata
                }
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
        }
        .background {
            AmbientLight(colors: palette).id(palette).transition(.opacity)
                .animation(.easeInOut(duration: 1), value: palette)
        }
        .clipShape(.rect(cornerRadius: 36))
        .environment(\.colorScheme, .dark)
    }

    private var playerChromeHeight: CGFloat {
        #if os(tvOS)
        428
        #else
        344
        #endif
    }

    private var transport: some View {
        VStack(spacing: 12) {
            HStack(spacing: 20) {
                Button(player.disliked ? "Remove thumbs down" : "Dislike", systemImage: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown", action: { player.rateCurrentTrack(positive: false) }).disabled(!player.canRate)
                Button(player.isPlaying || player.isLoading ? "Pause" : "Play", systemImage: player.isPlaying || player.isLoading ? "pause.fill" : "play.fill", action: player.toggle)
                    .disabled(player.stationToken == nil)
                    .buttonStyle(.borderedProminent)
                Button("Skip", systemImage: "forward.end.fill", action: player.next).disabled(player.isLoading || player.stationToken == nil)
                Button(player.liked ? "Remove thumbs up" : "Like", systemImage: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup", action: { player.rateCurrentTrack(positive: true) }).disabled(!player.canRate)
            }.labelStyle(.iconOnly).controlSize(.large)
            #if os(visionOS)
            Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...1) {
                Text("Volume")
            }.frame(maxWidth: 360)
            #endif
        }
    }

    private var metadata: some View {
        VStack(spacing: 8) {
            Text(player.title).font(.title2.bold()).lineLimit(2)
            Text([player.artist, player.album].filter { !$0.isEmpty }.joined(separator: " · "))
                .lineLimit(1)
            if !player.station.isEmpty {
                Label(player.station, systemImage: "radio").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if player.isLoading {
                ProgressView("Loading…")
            } else if player.duration > 0 {
                HStack {
                    Text(mercuryTime(player.elapsed))
                    ProgressView(value: min(max(0, player.elapsed), player.duration), total: player.duration)
                        .accessibilityLabel("Playback progress")
                    Text(mercuryTime(player.duration))
                }.font(.caption.monospacedDigit())
            }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: 800)
        #if os(visionOS)
        .glassBackgroundEffect(in: RoundedRectangle(cornerRadius: 24))
        #else
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
        #endif
    }
}
#endif

#if os(iOS)
// Each phone tab owns its navigation stack; the iPad keeps its movable panel.
private struct IOSPlayerNavigation: View {
    @EnvironmentObject private var player: PlayerModel
    @State private var phoneTab = IPhoneTab.player
    @State private var playerPath: [IPhonePlayerRoute] = []
    @ScaledMetric(relativeTo: .subheadline) private var landscapeTabFontSize: CGFloat = 15
    @AppStorage("iphoneLandscapeTabBarCorner") private var tabBarPosition = IPhoneTabBarPosition.right

    var body: some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            IPadPlayerNavigation()
        } else {
            phoneNavigation
        }
    }

    private var landscapeTabBarWidth: CGFloat {
        // Measure all labels rather than scaling a large empty container, which
        // would move UIKit's fitted floating capsule away from its chosen corner.
        let font = UIFont.systemFont(ofSize: landscapeTabFontSize, weight: .semibold)
        let labels = IPhoneTab.allCases.reduce(CGFloat.zero) { width, tab in
            width + (tab.title as NSString).size(withAttributes: [.font: font]).width
        }
        let symbols = max(22, landscapeTabFontSize * 1.3)
        return ceil(max(360, labels + CGFloat(IPhoneTab.allCases.count) * (symbols + 32) + 32))
    }

    private var phoneNavigation: some View {
        GeometryReader { geometry in
            let landscape = geometry.size.width > geometry.size.height
            let showingSettings = phoneTab == .player && !playerPath.isEmpty
            // Keep the same TabView and navigation stacks through rotation.
            // The landscape bar is a standalone native UIKit control, rather
            // than repositioning a framework-owned tab bar.
            TabView(selection: $phoneTab) {
                Tab("Player", systemImage: "play.circle", value: IPhoneTab.player) {
                    NavigationStack(path: $playerPath) {
                        IOSMainPlayer(usesSharedAmbient: true, cornerNavigationInset: landscape ? 88 : 0, onShowSettings: { playerPath.append(.settings) })
                            .background { phoneAmbientBackground }
                            .toolbarVisibility(landscape ? .hidden : .visible, for: .tabBar)
                            .navigationTitle("Main Player")
                            .navigationBarTitleDisplayMode(.inline)
                            .navigationDestination(for: IPhonePlayerRoute.self) { _ in
                                IOSSettingsView()
                                    .toolbarColorScheme(nil, for: .navigationBar)
                                    .toolbarBackgroundVisibility(.automatic, for: .navigationBar)
                                    .toolbarVisibility(.visible, for: .navigationBar)
                                    .toolbarVisibility(.hidden, for: .tabBar)
                            }
                    }
                }
                Tab("Stations", systemImage: "radio", value: IPhoneTab.stations) {
                    NavigationStack {
                        IOSStationsView(onStationSelected: {
                            playerPath.removeAll()
                            phoneTab = .player
                        })
                        .safeAreaPadding(.bottom, landscape ? 88 : 0)
                        .scrollContentBackground(.hidden)
                        .background { phoneAmbientBackground }
                        .toolbarVisibility(landscape ? .hidden : .visible, for: .tabBar)
                        .containerBackground(.clear, for: .navigation)
                        .toolbarBackground(.hidden, for: .navigationBar)
                    }
                }
                Tab("Song History", systemImage: "clock.arrow.circlepath", value: IPhoneTab.history) {
                    NavigationStack {
                        IOSSongHistoryView(hidesNativeTabBar: landscape)
                            .safeAreaPadding(.bottom, landscape ? 88 : 0)
                            .scrollContentBackground(.hidden)
                            .background { phoneAmbientBackground }
                            .toolbarVisibility(landscape ? .hidden : .visible, for: .tabBar)
                            .containerBackground(.clear, for: .navigation)
                            .toolbarBackground(.hidden, for: .navigationBar)
                    }
                }
            }
            .tabViewStyle(.tabBarOnly)
            .overlay(alignment: tabBarPosition.alignment) {
                if landscape && !showingSettings {
                    IPhoneLandscapeTabBar(selection: $phoneTab)
                        .frame(width: min(landscapeTabBarWidth, geometry.size.width - 24), height: 49)
                        .padding(.horizontal, 12).padding(.bottom, 8)
                }
            }
            .background { phoneAmbientBackground }
        }
        .ignoresSafeArea(.keyboard)
        .environment(\.colorScheme, .dark)
    }

    private var phoneAmbientBackground: some View {
        // Keep the backdrop inside each tab's navigation content. Native tab
        // containers may paint an opaque surface over a background outside them.
        AmbientArtwork(url: player.artworkURL, showsArtwork: false)
            .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }

}

private enum IPhoneTab: Int, Hashable, CaseIterable {
    case player, stations, history
    var title: String {
        switch self { case .player: "Player"; case .stations: "Stations"; case .history: "Song History" }
    }
    var symbol: String {
        switch self { case .player: "play.circle"; case .stations: "radio"; case .history: "clock.arrow.circlepath" }
    }
}

private enum IPhoneTabBarPosition: String, CaseIterable, Identifiable {
    case left, center, right
    var id: String { rawValue }
    var title: String {
        switch self { case .left: "Left"; case .center: "Center"; case .right: "Right" }
    }
    var alignment: Alignment {
        switch self { case .left: .bottomLeading; case .center: .bottom; case .right: .bottomTrailing }
    }
}

/// Apple supports UITabBar as a standalone control. We own this view's placement;
/// native items, selection drawing, touch handling, and accessibility remain UIKit's.
private struct IPhoneLandscapeTabBar: UIViewRepresentable {
    @Binding var selection: IPhoneTab

    func makeCoordinator() -> Coordinator { Coordinator(selection: $selection) }

    func makeUIView(context: Context) -> UITabBar {
        let bar = UITabBar()
        // This control exists only in phone landscape. Let UIKit select its
        // native inline icon/title layout without changing the screen's traits.
        bar.traitOverrides.verticalSizeClass = .compact
        bar.traitOverrides.horizontalSizeClass = .regular
        bar.items = IPhoneTab.allCases.map { tab in
            UITabBarItem(title: tab.title, image: UIImage(systemName: tab.symbol), tag: tab.rawValue)
        }
        bar.itemPositioning = .fill
        bar.delegate = context.coordinator
        return bar
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITabBar, context: Context) -> CGSize? {
        // Forward the full SwiftUI allocation instead of relying on the bar's
        // intrinsic item-group width, especially with larger system text.
        CGSize(width: proposal.width ?? 520, height: proposal.height ?? 49)
    }

    func updateUIView(_ bar: UITabBar, context: Context) {
        context.coordinator.selection = $selection
        if bar.selectedItem?.tag != selection.rawValue {
            bar.selectedItem = bar.items?.first { $0.tag == selection.rawValue }
        }
    }

    @MainActor final class Coordinator: NSObject, UITabBarDelegate {
        var selection: Binding<IPhoneTab>
        init(selection: Binding<IPhoneTab>) { self.selection = selection }
        func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
            guard let tab = IPhoneTab(rawValue: item.tag) else { return }
            selection.wrappedValue = tab
        }
    }
}

private enum IPhonePlayerRoute: Hashable { case settings }

private enum IPadDetailRoute: Hashable { case settings }

private enum IPadPanelSide: String, CaseIterable, Identifiable {
    case left, right
    var id: String { rawValue }
    var title: String { self == .left ? "Left" : "Right" }
}
private enum IPadPanelTab: String, CaseIterable, Identifiable {
    case stations, history
    var id: String { rawValue }
    var title: String { self == .stations ? "Stations" : "Song History" }
}

/// One movable browser panel; the player keeps the same navigation identity
/// when its side changes. Narrow iPad windows present the browser as a sheet.
private struct IPadPlayerNavigation: View {
    @EnvironmentObject private var player: PlayerModel
    @AppStorage("ipadPanelSide") private var panelSide = IPadPanelSide.left
    @State private var panelTab = IPadPanelTab.stations
    @State private var panelVisible = false
    @State private var detailPath: [IPadDetailRoute] = []
    @State private var playbackOverlaysVisible = true
    @State private var panelInteractionRevision = 0
    @State private var panelScrolling = false
    @State private var addingStation = false
    @GestureState private var panelTouching = false
    @State private var keyboardVisible = false
    @State private var ambientPalette = MercuryArtworkPalette.fallback.map { Color(red: $0.x, green: $0.y, blue: $0.z) }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // Preserve the user's sidebar choice while immersive playback temporarily
    // closes it. Showing the overlays restores that choice without a snapshot
    // that could be overwritten by repeated visibility callbacks.
    private var dockedPanelExpanded: Bool { panelVisible && playbackOverlaysVisible }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 700
            let panelWidth = min(340, max(280, geometry.size.width * 0.32))
            // The sidebar starts inside the safe area. The player measures
            // the same bottom clearance from the edge of its full canvas.
            let panelBottomPadding = max(0, IOSMainPlayer.minimumBottomPadding - geometry.safeAreaInsets.bottom)
            ZStack {
                AmbientLight(colors: ambientPalette)
                    .id(ambientPalette).transition(.opacity)
                    .ignoresSafeArea().allowsHitTesting(false)
                HStack(spacing: 0) {
                    if wide && panelSide == .left { dockedPanel(width: panelWidth, bottomPadding: panelBottomPadding) }
                    // The player draws into the vertical safe areas. Its artwork
                    // clips to that expanded canvas inside IOSMainPlayer.
                    mainPlayer.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    if wide && panelSide == .right { dockedPanel(width: panelWidth, bottomPadding: panelBottomPadding) }
                }
                .animation(reduceMotion ? .easeInOut(duration: 0.15) : .smooth(duration: 0.35), value: dockedPanelExpanded)
            }
            .sheet(isPresented: Binding(
                get: { !wide && panelVisible }, set: { panelVisible = $0 })) {
                browserPanel(compact: true).presentationDetents([.large])
            }
            .onChange(of: wide, initial: true) { _, wide in panelVisible = wide }
            .onChange(of: panelVisible) { panelInteractionRevision &+= 1 }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardVisible = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardVisible = false }
        }
    }

    /// Both automatic and explicit collapse animate a clipped viewport while
    /// retaining the browser's navigation, selection, and scroll position.
    private func dockedPanel(width: CGFloat, bottomPadding: CGFloat) -> some View {
        browserPanel(compact: false)
            .environment(\.colorScheme, .dark)
            .padding(.top, 12)
            .padding(.bottom, bottomPadding)
            .frame(width: width)
            .offset(x: dockedPanelExpanded ? 0 : (panelSide == .left ? -width : width))
            .frame(width: dockedPanelExpanded ? width : 0, alignment: panelSide == .left ? .leading : .trailing)
            .clipped()
            .frame(maxHeight: .infinity)
            .background {
                // Continue the player's shading behind the glass and through
                // the bottom safe area, where the sidebar itself ends.
                IOSPlayerShading()
                    .ignoresSafeArea(.container, edges: [.top, .bottom])
                    .opacity(playbackOverlaysVisible && detailPath.isEmpty ? 1 : 0)
            }
            .opacity(playbackOverlaysVisible ? 1 : 0)
            .allowsHitTesting(dockedPanelExpanded)
            .accessibilityHidden(!dockedPanelExpanded)
    }

    private var mainPlayer: some View {
        NavigationStack(path: $detailPath) {
            IOSMainPlayer(usesSharedAmbient: true,
                          onShowSettings: { detailPath.append(.settings) },
                          onTogglePanel: { panelVisible.toggle() },
                          panelSymbol: panelSide == .left ? "sidebar.left" : "sidebar.right",
                          panelExpanded: panelVisible,
                          onControlsVisibilityChange: { playbackOverlaysVisible = $0 },
                          onAmbientPaletteChange: { colors in
                              withAnimation(.easeInOut(duration: 2)) { ambientPalette = colors }
                          },
                          externalInteractionRevision: panelInteractionRevision,
                          keepsControlsVisible: panelVisible && (panelTouching || panelScrolling || keyboardVisible || addingStation))
                .navigationTitle("Main Player")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: IPadDetailRoute.self) { route in
                    switch route {
                    case .settings:
                        IOSSettingsView()
                            .toolbarColorScheme(nil, for: .navigationBar)
                            .toolbarBackgroundVisibility(.automatic, for: .navigationBar)
                            .toolbarVisibility(.visible, for: .navigationBar)
                    }
                }
        }
    }

    private func browserPanel(compact: Bool) -> some View {
        let listFadeHeight: CGFloat = 24
        return NavigationStack {
            VStack(spacing: 0) {
                Picker("Panel content", selection: $panelTab) {
                    ForEach(IPadPanelTab.allCases) { tab in Text(tab.title).tag(tab) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12).padding(.vertical, 8)
                Group {
                    if panelTab == .stations {
                        IOSStationsView(onStationSelected: {
                            detailPath.removeAll()
                            if compact { panelVisible = false }
                        }, usesInlineSearch: true, onScrollActivityChange: panelScrollChanged,
                           onAddingChange: { addingStation = $0 })
                    } else {
                        IOSSongHistoryView(onScrollActivityChange: panelScrollChanged)
                    }
                }
                .contentMargins(.vertical, compact ? nil : listFadeHeight, for: .scrollContent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mask {
                    VStack(spacing: 0) {
                        if !compact {
                            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                                .frame(height: listFadeHeight)
                        }
                        Rectangle().fill(.black)
                        if !compact {
                            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                                .frame(height: listFadeHeight)
                        }
                    }
                }
                .padding(.bottom, compact ? 0 : 16)
            }
            .scrollContentBackground(.hidden)
            .background(.clear)
            .containerBackground(.clear, for: .navigation)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                if compact {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { panelVisible = false }
                    }
                }
            }
        }
        .padding(.top, compact ? 0 : 8)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: compact ? 0 : 24))
        // Observe touches without replacing the List's scroll/swipe gestures.
        // GestureState resets on cancellation as well as normal touch-up.
        .simultaneousGesture(DragGesture(minimumDistance: 0)
            .updating($panelTouching) { _, touching, _ in touching = true }
            .onEnded { _ in panelInteractionRevision &+= 1 })
    }

    private func panelScrollChanged(_ active: Bool) {
        panelScrolling = active
        panelInteractionRevision &+= 1
    }
}

private struct IOSSettingsView: View {
    @EnvironmentObject private var player: PlayerModel
    @AppStorage("ipadPanelSide") private var panelSide = IPadPanelSide.left
    @AppStorage("iphoneLandscapeTabBarCorner") private var tabBarPosition = IPhoneTabBarPosition.right

    var body: some View {
        Form {
            if UIDevice.current.userInterfaceIdiom == .pad {
                Section("iPad Layout") {
                    Picker("Panel position", selection: $panelSide) {
                        ForEach(IPadPanelSide.allCases) { side in Text(side.title).tag(side) }
                    }.pickerStyle(.segmented)
                    Text("Choose which side shows the Stations and Song History panel.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if UIDevice.current.userInterfaceIdiom == .phone {
                Section("iPhone Layout") {
                    Picker("Landscape tab bar", selection: $tabBarPosition) {
                        ForEach(IPhoneTabBarPosition.allCases) { position in Text(position.title).tag(position) }
                    }.pickerStyle(.segmented)
                    Text("Choose the position of the horizontal tab bar in landscape.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Stations") {
                Toggle("Show QuickMix (Shuffle Stations)", isOn: Binding(
                    get: { player.showQuickMix }, set: player.setShowQuickMix))
                Text("Show Pandora’s mix of your stations in the station list. Hiding it won’t stop current playback.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if player.historySyncAvailable {
                Section("Listening Activity") {
                    Toggle("Sync listening activity with iCloud", isOn: Binding(
                        get: { player.historySyncEnabled }, set: player.setHistorySyncEnabled))
                    Text("Off by default. Enable on each device to share the last station, playing/paused intent, and up to 500 history entries, using the same iCloud and Pandora accounts.")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("Turning this off keeps your local history and leaves existing iCloud activity in place.")
                        .font(.caption).foregroundStyle(.secondary)
                    if player.historySyncEnabled {
                        Text(player.historySyncStatus).font(.caption).foregroundStyle(.secondary)
                        Button("Sync Now", action: player.syncHistoryNow)
                            .disabled(!player.connected || player.isSyncingHistory)
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shared artwork-first player for iPhone and iPad.
private struct IOSMainPlayer: View {
    static let minimumBottomPadding: CGFloat = 16

    @EnvironmentObject private var player: PlayerModel
    var usesSharedAmbient = false
    var cornerNavigationInset: CGFloat = 0
    var onShowSettings: () -> Void = {}
    var onTogglePanel: (() -> Void)? = nil
    var panelSymbol = "sidebar.left"
    var panelExpanded = false
    var onControlsVisibilityChange: (Bool) -> Void = { _ in }
    var onAmbientPaletteChange: ([Color]) -> Void = { _ in }
    var externalInteractionRevision = 0
    var keepsControlsVisible = false
    @State private var controlsVisible = true
    @State private var autoHideRevision = 0
    @State private var outputPickerPresented = false
    @State private var songInformation: SongInformationSelection?
    private struct SongInformationSelection: Identifiable { let id: UUID }
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    var body: some View { immersivePlayer }

    /// Artwork stays aspect-fit in the complete player canvas; ambient color fills
    /// the space where cover and window aspect ratios differ. Glass floats above
    /// the image instead of reducing the space available to the artwork.
    private var immersivePlayer: some View {
        GeometryReader { safeGeometry in
            GeometryReader { geometry in
                let compactHeight = geometry.size.height < 500
                let margin: CGFloat = geometry.size.width < 400 ? 12 : 24
                ZStack {
                    AmbientArtwork(url: player.artworkURL, showsAmbient: !usesSharedAmbient,
                                       showsPlaceholderBackground: UIDevice.current.userInterfaceIdiom != .pad,
                                       onPaletteChange: onAmbientPaletteChange, onArtworkTap: togglePlaybackControls)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Album artwork")
                        .accessibilityValue(controlsVisible ? "Playback controls visible" : "Playback controls hidden")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Double-tap to show or hide playback controls")
                        .accessibilityAction { togglePlaybackControls() }
                    // Gentle dimming behind floating controls keeps clear glass legible
                    // without modifying the source image or cropping its edges.
                    IOSPlayerShading()
                        .opacity(controlsVisible ? 1 : 0)
                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            immersiveHeader
                                .padding(.top, max(safeGeometry.safeAreaInsets.top, 8) + 8)
                            Spacer(minLength: 12)
                            VStack(spacing: compactHeight ? 10 : 18) {
                                immersivePlaybackControls.frame(maxWidth: 520)
                                VStack(alignment: .leading, spacing: compactHeight ? 8 : 12) {
                                    immersiveSongMetadata(compactHeight: compactHeight)
                                    VStack(spacing: 4) {
                                        ProgressView(value: player.isLoading ? 0 : min(max(0, player.elapsed), max(1, player.duration)), total: max(1, player.duration))
                                            .tint(.white).accessibilityLabel("Playback progress")
                                        HStack {
                                            HStack(spacing: 6) {
                                                Text(player.isLoading ? "Loading…" : mercuryTime(player.elapsed))
                                                if player.isLoading {
                                                    ProgressView().controlSize(.mini).scaleEffect(0.7)
                                                        .frame(width: 12, height: 12)
                                                        .accessibilityHidden(true)
                                                }
                                            }
                                            Spacer()
                                            Text(mercuryTime(player.duration))
                                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                }
                                .padding(compactHeight ? 14 : 20)
                                .frame(maxWidth: 620, alignment: .leading)
                                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
                            }
                            .padding(.bottom, max(safeGeometry.safeAreaInsets.bottom, Self.minimumBottomPadding) + cornerNavigationInset)
                        }.padding(.horizontal, margin)
                    }
                    .foregroundStyle(.white)
                    .environment(\.colorScheme, .dark)
                    .opacity(controlsVisible ? 1 : 0)
                    .allowsHitTesting(controlsVisible)
                    .accessibilityHidden(!controlsVisible)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            // Extend vertically behind system bars while preserving horizontal
            // safe areas for a native sidebar and the landscape camera cutout.
            .ignoresSafeArea(.container, edges: [.top, .bottom])
        }
        .containerBackground(.clear, for: .navigation)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        // The entire player header belongs to the same fading overlay as the
        // transport controls. Never change navigation-bar geometry
        // during a fade; other screens restore their native navigation bars.
        .toolbarVisibility(.hidden, for: .navigationBar)
        .sheet(item: $songInformation, onDismiss: { restartAutoHide() }) { selection in
            NavigationStack {
                IOSSongDetailView(entryID: selection.id, showsRatingControls: false)
                    .toolbarVisibility(.visible, for: .navigationBar)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { songInformation = nil }
                        }
                    }
            }
            .environmentObject(player)
            .preferredColorScheme(.dark)
        }
        .onChange(of: songInformation?.id) { restartAutoHide() }
        .onChange(of: player.connected) { _, connected in
            if !connected { songInformation = nil }
        }
        .onAppear {
            controlsVisible = true
            onControlsVisibilityChange(true)
            restartAutoHide()
        }
        .onDisappear { onControlsVisibilityChange(true) }
        .onChange(of: controlsVisible) { _, visible in onControlsVisibilityChange(visible) }
        .onChange(of: externalInteractionRevision) { restartAutoHide() }
        .onChange(of: keepsControlsVisible) { restartAutoHide() }
        .onChange(of: player.isPlaying) { restartAutoHide() }
        .onChange(of: player.isLoading) { restartAutoHide() }
        .onChange(of: scenePhase) { restartAutoHide() }
        .onChange(of: voiceOverEnabled) { restartAutoHide() }
        .task(id: autoHideRevision) { await autoHideControls() }
    }

    private func autoHideControls() async {
        guard controlsVisible, player.isPlaying, !player.isLoading else { return }
        guard !outputPickerPresented, songInformation == nil, !keepsControlsVisible else { return }
        guard !voiceOverEnabled, scenePhase == .active else { return }
        do { try await Task.sleep(for: .seconds(5)) }
        catch { return }
        guard !Task.isCancelled else { return }
        withAnimation(.easeInOut(duration: 0.25)) { controlsVisible = false }
    }

    private func immersiveSongMetadata(compactHeight: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(player.title).font(.title3.weight(.semibold))
                    .lineLimit(compactHeight ? 1 : 2, reservesSpace: true)
                Text(player.artist).font(.callout).foregroundStyle(.secondary)
                    .lineLimit(1, reservesSpace: true)
                if !compactHeight {
                    Text(player.album.isEmpty ? " " : player.album)
                        .font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1, reservesSpace: true)
                        .accessibilityHidden(player.album.isEmpty)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            songInformationButton
        }
    }

    private var songInformationButton: some View {
        Button {
            guard let id = player.currentPlaybackID else { return }
            restartAutoHide()
            songInformation = SongInformationSelection(id: id)
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 24))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Song information")
        .accessibilityHint("Show lyrics and artist information")
        .disabled(!player.connected || player.currentTrack == nil)
    }

    private var immersiveHeader: some View {
        VStack(spacing: 20) {
            HStack(spacing: 12) {
                if let onTogglePanel {
                    Button {
                        restartAutoHide()
                        onTogglePanel()
                    } label: { immersiveHeaderIcon(panelSymbol) }
                    .accessibilityLabel("Stations and Song History")
                    .accessibilityValue(panelExpanded ? "Shown" : "Hidden")
                }
                Spacer(minLength: 0)
                IOSAirPlayButton { presented in
                    outputPickerPresented = presented
                    restartAutoHide()
                }
                .frame(width: 44, height: 44)
                .glassEffect(.clear.interactive(), in: Circle())
                Menu {
                    Button("Settings") { restartAutoHide(); onShowSettings() }
                    Button("Sign Out", action: player.signOut)
                } label: { immersiveHeaderIcon("gearshape") }
                    .accessibilityLabel("Settings and account")
            }
            .frame(height: 44)
            .buttonStyle(.plain)

            Text(player.station.isEmpty ? "Mercury Radio" : player.station)
                .font(.headline)
                .multilineTextAlignment(.center)
                .lineLimit(2, reservesSpace: true)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Station: " + (player.station.isEmpty ? "None selected" : player.station))
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func immersiveHeaderIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 20))
            .frame(width: 44, height: 44)
            .glassEffect(.clear.interactive(), in: Circle())
    }

    private func togglePlaybackControls() {
        withAnimation(.easeInOut(duration: 0.25)) { controlsVisible.toggle() }
        restartAutoHide()
    }

    private func restartAutoHide() {
        autoHideRevision &+= 1
    }

    private func immersiveControlIcon(_ name: String, label: String, size: CGFloat) -> some View {
        playerIcon(name, label: label, edge: 60)
            .font(.system(size: size, weight: .semibold))
            .glassEffect(.clear.interactive(), in: Circle())
            .contentShape(Circle())
    }

    private var immersivePlaybackControls: some View {
        HStack(spacing: 0) {
            Button { restartAutoHide(); player.rateCurrentTrack(positive: false) } label: {
                immersiveControlIcon(player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown",
                                  label: player.disliked ? "Remove thumbs down" : "Dislike song", size: 28)
            }.disabled(!player.canRate)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                Button(action: { restartAutoHide(); player.toggle() }) {
                    immersiveControlIcon(player.isPlaying || player.isLoading ? "pause.fill" : "play.fill",
                                      label: player.isPlaying || player.isLoading ? "Pause" : "Play", size: 36)
                }.disabled(player.stationToken == nil)
                Button(action: { restartAutoHide(); player.next() }) {
                    immersiveControlIcon("forward.end.fill", label: "Skip song", size: 30)
                }.disabled(player.stationToken == nil || player.isLoading)
            }
            Spacer(minLength: 12)
            Button { restartAutoHide(); player.rateCurrentTrack(positive: true) } label: {
                immersiveControlIcon(player.liked ? "hand.thumbsup.fill" : "hand.thumbsup",
                                  label: player.liked ? "Remove thumbs up" : "Like song", size: 28)
            }.disabled(!player.canRate)
        }.buttonStyle(.plain)
    }

    private func playerIcon(_ name: String, label: String, edge: CGFloat = 44) -> some View {
        Image(systemName: name)
            .frame(width: edge, height: edge)
            .contentShape(Rectangle())
            .accessibilityLabel(label)
    }
}

private struct IOSPlayerShading: View {
    var body: some View {
        GeometryReader { geometry in
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                .frame(height: min(380, geometry.size.height * 0.65))
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#endif

/// Share a single AsyncImage between the visible cover and its ambient palette.
/// Reset the image loader on URL changes so a missing cover cannot show old art.
private struct AmbientArtwork: View {
    let url: URL?
    var showsAmbient = true
    var showsArtwork = true
    var showsPlaceholderBackground = true
    var onPaletteChange: ([Color]) -> Void = { _ in }
    var onArtworkTap: () -> Void = {}
    @State private var palette = MercuryArtworkPalette.fallback.map { Color(red: $0.x, green: $0.y, blue: $0.z) }

    var body: some View {
        ZStack {
            if showsAmbient {
                AmbientLight(colors: palette)
                    .id(palette).transition(.opacity)
            }
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(contentMode: .fit)
                            .opacity(showsArtwork ? 1 : 0)
                            .allowsHitTesting(showsArtwork)
                            .contentShape(Rectangle())
                            #if os(iOS)
                            .onTapGesture(perform: onArtworkTap)
                            #endif
                            .onAppear { updatePalette(from: image) }
                    } else {
                        MercuryArtworkPlaceholder(showsBackground: showsPlaceholderBackground)
                            .opacity(showsArtwork ? 1 : 0).allowsHitTesting(showsArtwork)
                            #if os(iOS)
                            .contentShape(Rectangle()).onTapGesture(perform: onArtworkTap)
                            #endif
                            .onChange(of: phase.error != nil, initial: true) { _, failed in
                                if failed { resetPalette() }
                            }
                    }
                }.id(url)
            } else {
                MercuryArtworkPlaceholder(showsBackground: showsPlaceholderBackground)
                    .opacity(showsArtwork ? 1 : 0).allowsHitTesting(showsArtwork)
                    #if os(iOS)
                    .contentShape(Rectangle()).onTapGesture(perform: onArtworkTap)
                    #endif
                    .onAppear { resetPalette() }
            }
        }
        .onChange(of: palette, initial: true) { _, colors in onPaletteChange(colors) }
    }
    private func updatePalette(from image: Image) {
        let renderer = ImageRenderer(content: image.resizable().aspectRatio(contentMode: .fit).frame(width: 32, height: 32))
        renderer.scale = 1
        guard let snapshot = renderer.cgImage else { resetPalette(); return }
        let colors = MercuryArtworkPalette.samples(from: snapshot).map { sample in
            let rgb = MercuryArtworkPalette.ambientSample(sample, dark: true)
            return Color(red: rgb.x, green: rgb.y, blue: rgb.z)
        }
        withAnimation(.easeInOut(duration: 2)) { palette = colors }
    }
    private func resetPalette() {
        withAnimation(.easeInOut(duration: 2)) {
            palette = MercuryArtworkPalette.fallback.map { Color(red: $0.x, green: $0.y, blue: $0.z) }
        }
    }
}

/// Broad, slowly drifting radial gradients fill the surrounding canvas. Animation
/// is isolated to this inexpensive layer; the cover and controls stay static.
private struct AmbientLight: View {
    let colors: [Color]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion || scenePhase != .active)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let bounds = Path(CGRect(origin: .zero, size: size))
                context.fill(bounds, with: .linearGradient(
                    Gradient(colors: colors.map { $0.opacity(0.32) }), startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)))
                context.blendMode = .screen
                // Slightly more distinct pools and 45–60 second drift cycles
                // make motion visible without flashing or moving the artwork.
                for index in colors.indices {
                    let phase = Double(index) * 1.7
                    let center = CGPoint(x: size.width * (0.5 + 0.46 * sin(time * 0.14 + phase)),
                                         y: size.height * (0.5 + 0.46 * cos(time * 0.11 + phase * 1.3)))
                    let radius = max(size.width, size.height) * (0.52 + 0.10 * sin(time * 0.065 + phase))
                    context.fill(bounds, with: .radialGradient(
                        Gradient(colors: [colors[index].opacity(0.48), colors[index].opacity(0)]),
                        center: center, startRadius: 0, endRadius: radius))
                }
            }.background(.black)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

#if os(iOS)
private struct IPhoneBrowserRowBackground: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            content.listRowBackground(Rectangle().fill(.ultraThinMaterial))
        } else {
            content
        }
    }
}

private struct IOSAddStationSheet: View {
    @EnvironmentObject private var player: PlayerModel
    @Environment(\.dismiss) private var dismiss
    let onCreated: (String) -> Void
    @State private var genres = false
    @State private var query = ""
    @State private var genreCache: [PandoraGenreCategory]?
    @State private var results: [PandoraStationSearchResult] = []
    @State private var selection: PandoraStationSearchResult?
    @State private var searching = false
    @State private var saving = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Picker("Create station from", selection: $genres) {
                    Text("Artists and Songs").tag(false)
                    Text("Genres").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: genres) {
                    query = ""
                    focused = !genres
                }
                TextField(genres ? "Filter genres" : "Search artists or songs", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .focused($focused).submitLabel(.search)
                if let error {
                    Text(error).font(.callout).foregroundStyle(.red)
                }
                List(results) { result in
                    Button {
                        selection = result
                        focused = false
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: genres ? "radio" : result.kind == .artist ? "person.fill" : "music.note")
                                .frame(width: 24).foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(result.name)
                                Text(result.artist ?? result.kind.rawValue).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if selection == result {
                                Image(systemName: "checkmark").foregroundStyle(.tint)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == result ? .isSelected : [])
                }
                .listStyle(.plain)
                .scrollDismissesKeyboard(.interactively)
                .overlay {
                    if searching {
                        ProgressView(genres ? "Loading genres…" : "Searching Pandora…")
                    } else if results.isEmpty && error == nil {
                        Text(genres ? "No matching genres." : term.isEmpty
                             ? "Search for an artist or song to start a station." : "No matching artists or songs.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
            }
            .padding(.horizontal)
            .disabled(saving)
            .navigationTitle("Add Station")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly).disabled(saving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView().accessibilityLabel("Adding station") }
                    else {
                        Button("Add Station", systemImage: "checkmark", action: create)
                            .labelStyle(.iconOnly)
                            .disabled(selection == nil || searching || !player.connected)
                    }
                }
            }
        }
        .interactiveDismissDisabled(saving)
        .onAppear { focused = true }
        .task(id: "\(player.connectionRevision):\(genres):\(term)") { await search() }
    }

    private func search() async {
        let searchTerm = term
        selection = nil
        results = []
        error = nil
        searching = false
        guard player.connected, genres || !searchTerm.isEmpty else { return }
        searching = true
        defer { if !Task.isCancelled { searching = false } }
        do {
            if genres {
                if genreCache == nil {
                    let categories = try await player.genreStations()
                    try Task.checkCancellation()
                    genreCache = categories
                }
                results = PandoraGenreCategory.search(genreCache ?? [], query: searchTerm)
            } else {
                try await Task.sleep(for: .milliseconds(300))
                let matches = try await player.searchStationSeeds(searchTerm)
                try Task.checkCancellation()
                results = matches
            }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func create() {
        guard let selection, !saving, !searching, player.connected else { return }
        let account = player.connectionRevision
        saving = true
        error = nil
        Task {
            defer { saving = false }
            do {
                let station = try await player.createStation(musicToken: selection.musicToken)
                guard player.connected, player.connectionRevision == account else { return }
                onCreated(station.id)
                dismiss()
            } catch {
                if player.connectionRevision == account { self.error = error.localizedDescription }
            }
        }
    }
}

private struct IOSStationsView: View {
    @EnvironmentObject private var player: PlayerModel
    @Environment(\.dismiss) private var dismiss
    var onStationSelected: (() -> Void)? = nil
    var usesInlineSearch = false
    var onScrollActivityChange: (Bool) -> Void = { _ in }
    @State private var inlineSearchVisible = false
    @FocusState private var inlineSearchFocused: Bool
    @State private var query = ""
    @State private var searchPresented = false
    var onAddingChange: (Bool) -> Void = { _ in }
    @State private var showsAddStation = false
    @State private var createdStation: String?
    @State private var stationToDelete: PandoraStation?
    @State private var addedStationToPlay: String?
    @State private var isSaving = false
    @State private var actionError: String?
    @State private var mutation: Task<Void, Never>?

    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var filteredStations: [PandoraStation] {
        player.orderedStations.filter { searchTerm.isEmpty || $0.displayName.localizedCaseInsensitiveContains(searchTerm) }
    }
    private var addedStationIsPlaying: Bool {
        guard let token = addedStationToPlay else { return false }
        return player.stationToken == token && player.currentTrack != nil && player.isPlaying && !player.isLoading
    }

    var body: some View {
        Group {
            if usesInlineSearch { stationList }
            else {
                stationList.searchable(text: $query, isPresented: $searchPresented,
                    placement: .navigationBarDrawer(displayMode: .automatic), prompt: Text("Find a station").foregroundColor(.white.opacity(0.78)))
            }
        }
    }

    private var stationList: some View {
        List {
            if usesInlineSearch && inlineSearchVisible {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find a station", text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($inlineSearchFocused)
                        .submitLabel(.search)
                        .accessibilityLabel("Find a station")
                    Button("Cancel") {
                        inlineSearchFocused = false
                        query = ""
                        searchPresented = false
                        withAnimation { inlineSearchVisible = false }
                    }
                }
                .padding(.vertical, 6)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            if usesInlineSearch && inlineSearchVisible && filteredStations.isEmpty {
                Text(searchTerm.isEmpty ? "Tap + to add a station." : "No matching stations.")
                    .foregroundStyle(.secondary)
            }
            ForEach(filteredStations) { station in
                Button {
                    if player.stationToken != station.id { player.selectStation(token: station.id) }
                    returnToPlayer()
                } label: {
                    HStack(spacing: 12) {
                        MercuryArtworkImage(url: station.artworkURL)
                            .frame(width: 52, height: 52)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .accessibilityHidden(true)
                        Text(station.displayName).frame(maxWidth: .infinity, alignment: .leading)
                        if player.stationToken == station.id {
                            Image(systemName: "speaker.wave.2.fill")
                                .foregroundStyle(.tint).accessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, 4).contentShape(Rectangle())
                }
                .foregroundStyle(.primary)
                .modifier(IPhoneBrowserRowBackground())
                .disabled(isSaving)
                .accessibilityValue(player.stationToken == station.id ? "Current station" : "")
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    if !station.isQuickMix {
                        Button("Remove", systemImage: "trash", role: .destructive) { stationToDelete = station }
                            .disabled(isSaving)
                    }
                }
                .contextMenu {
                    if !station.isQuickMix {
                        Button("Remove Station…", systemImage: "trash", role: .destructive) { stationToDelete = station }
                            .disabled(isSaving)
                    }
                }
            }
        }
        .onScrollPhaseChange { _, phase in onScrollActivityChange(phase != .idle) }
        .onDisappear { onScrollActivityChange(false) }
        .scrollBounceBehavior(.always)
        .navigationTitle("Stations")
        .navigationBarTitleDisplayMode(.inline)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top < -60
        } action: { _, pulledDown in
            guard usesInlineSearch, pulledDown, !inlineSearchVisible else { return }
            withAnimation { inlineSearchVisible = true }
        }
        .accessibilityAction(named: "Find a station") {
            if usesInlineSearch { inlineSearchVisible = true; inlineSearchFocused = true }
            else { searchPresented = true }
        }
        .overlay {
            if filteredStations.isEmpty && (!usesInlineSearch || !inlineSearchVisible) {
                ContentUnavailableView(searchTerm.isEmpty ? "No stations yet" : "No matching stations",
                    systemImage: "radio", description: Text(searchTerm.isEmpty
                        ? "Tap + to add a station." : "Try another name or clear your search."))
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: showsAddStation) { _, visible in onAddingChange(visible) }
        .sheet(isPresented: $showsAddStation, onDismiss: {
            guard let token = createdStation, player.connected else { return }
            createdStation = nil
            query = ""
            searchPresented = false
            inlineSearchVisible = false
            addedStationToPlay = token
            player.selectStation(token: token)
        }) {
            IOSAddStationSheet { createdStation = $0 }
        }
        .safeAreaInset(edge: .bottom) {
            if isSaving { ProgressView("Updating stations…").padding().frame(maxWidth: .infinity).background(.bar) }
        }
        .alert("Remove station?", isPresented: Binding(
            get: { stationToDelete != nil }, set: { if !$0 { stationToDelete = nil } }),
               presenting: stationToDelete) { station in
            Button("Remove \(station.displayName)", role: .destructive) { removeStation(station) }
            Button("Cancel", role: .cancel) {}
        } message: { station in
            Text("This removes \(station.displayName) from your Pandora account on all devices."
                 + (player.stationToken == station.id ? " Playback of this station will stop." : ""))
        }
        .alert("Couldn’t update stations", isPresented: Binding(
            get: { actionError != nil }, set: { if !$0 { actionError = nil } })) {
            Button("OK") { actionError = nil }
        } message: { Text(actionError ?? "") }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Add Station", systemImage: "plus") {
                    inlineSearchFocused = false
                    showsAddStation = true
                }
                .disabled(isSaving || !player.connected)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort Stations", selection: Binding(get: { player.stationOrder }, set: player.setStationOrder)) {
                        ForEach(StationOrder.allCases) { order in Text(order.title).tag(order) }
                    }
                } label: { Label("Sort Stations", systemImage: "arrow.up.arrow.down") }
                    .accessibilityValue(player.stationOrder.title).disabled(isSaving)
                Button("Refresh", systemImage: "arrow.clockwise", action: player.refreshStations)
                    .disabled(player.isRefreshingStations || isSaving)
            }
        }
        .onChange(of: addedStationIsPlaying) { _, playing in
            if playing { addedStationToPlay = nil; returnToPlayer() }
        }
        .onDisappear { addedStationToPlay = nil; mutation?.cancel() }
    }

    private func returnToPlayer() {
        if let onStationSelected { onStationSelected() }
        else { dismiss() }
    }
    private func removeStation(_ station: PandoraStation) {
        updateStations { try await player.deleteStation(token: station.id) }
    }
    private func updateStations(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !isSaving, player.connected else { return }
        isSaving = true
        let account = player.connectionRevision
        mutation = Task { @MainActor in
            defer { isSaving = false }
            do { try await operation() }
            catch {
                guard !Task.isCancelled, player.connectionRevision == account else { return }
                actionError = error.localizedDescription
            }
        }
    }
}

private struct IOSSongHistoryView: View {
    @EnvironmentObject private var player: PlayerModel
    var onScrollActivityChange: (Bool) -> Void = { _ in }
    var hidesNativeTabBar = false

    var body: some View {
        List(Array(player.songInfoEntries.reversed())) { entry in
            NavigationLink {
                IOSSongDetailView(entryID: entry.id, onScrollActivityChange: onScrollActivityChange, hidesNativeTabBar: hidesNativeTabBar)
            } label: {
                HStack(spacing: 12) {
                    IOSSongArtwork(url: entry.track.artworkURL, edge: 52)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.track.title).font(.headline)
                        Text(entry.track.artist).font(.subheadline).foregroundStyle(.secondary)
                        Text(entry.station).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if entry.id == player.currentPlaybackID {
                        Image(systemName: "speaker.wave.2.fill").foregroundStyle(.tint)
                            .accessibilityLabel("Current song")
                    }
                    if entry.rating != .none {
                        Image(systemName: entry.rating == .up ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                            .accessibilityLabel(entry.rating == .up ? "Thumbs up" : "Thumbs down")
                    }
                }.padding(.vertical, 4)
            }
            .modifier(IPhoneBrowserRowBackground())
        }
        .onScrollPhaseChange { _, phase in onScrollActivityChange(phase != .idle) }
        .onDisappear { onScrollActivityChange(false) }
        .navigationTitle("Song History")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if player.songInfoEntries.isEmpty {
                ContentUnavailableView("No songs yet", systemImage: "music.note.list", description: Text("Songs appear here as they start playing."))
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let error = player.historyStorageError {
                Text(error).font(.caption).foregroundStyle(.secondary).padding().background(.bar)
            }
        }
    }
}

private struct IOSSongDetailView: View {
    @EnvironmentObject private var player: PlayerModel
    let entryID: UUID
    var onScrollActivityChange: (Bool) -> Void = { _ in }
    var hidesNativeTabBar = false
    var showsRatingControls = true
    @State private var info: PandoraSongInfo?
    @State private var isLoading = false
    @State private var failed = false
    @State private var retry = 0
    @State private var ratingError: String?
    private var entry: RadioSession.PlaybackEntry? { player.songInfoEntries.first { $0.id == entryID } }

    var body: some View {
        ScrollView {
            if let entry {
                VStack(alignment: .leading, spacing: 20) {
                    IOSSongArtwork(url: info?.albumArtworkURL ?? entry.track.artworkURL, edge: 240)
                        .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(entry.track.title).font(.title2.bold())
                        Text(entry.track.artist).font(.headline).foregroundStyle(.secondary)
                        if !entry.track.album.isEmpty { Text(entry.track.album).foregroundStyle(.secondary) }
                        Text("Station: \(entry.station)").font(.callout).foregroundStyle(.secondary)
                        Text(entry.playedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption).foregroundStyle(.secondary)
                    }.textSelection(.enabled)
                    if showsRatingControls {
                        HStack(spacing: 24) {
                            Button(entry.rating == .down ? "Remove thumbs down" : "Dislike", systemImage: entry.rating == .down ? "hand.thumbsdown.fill" : "hand.thumbsdown") {
                                rate(positive: false)
                            }
                            Button(entry.rating == .up ? "Remove thumbs up" : "Like", systemImage: entry.rating == .up ? "hand.thumbsup.fill" : "hand.thumbsup") {
                                rate(positive: true)
                            }
                            if player.ratingHistoryID == entryID { ProgressView() }
                        }.labelStyle(.iconOnly).buttonStyle(.bordered).controlSize(.large)
                            .disabled(!player.canRateHistoryEntry(entry))
                    }
                    if isLoading { ProgressView("Loading song details…") }
                    if failed || info?.hadLoadingFailure == true {
                        Text("Some song details couldn’t be loaded.").foregroundStyle(.secondary)
                        Button("Try Again") { retry += 1 }
                    }
                    if !isLoading {
                        Divider()
                        DisclosureGroup("Lyrics") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(info?.lyrics ?? "Lyrics aren’t available for this song.")
                                if let credit = info?.lyricsCredit { Text(credit).font(.caption).foregroundStyle(.secondary) }
                            }.textSelection(.enabled).padding(.top, 8)
                        }
                        Divider()
                        DisclosureGroup("About \(entry.track.artist)") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(info?.biography ?? "Artist information isn’t available.")
                                if let credit = info?.biographyCredit { Text(credit).font(.caption).foregroundStyle(.secondary) }
                            }.textSelection(.enabled).padding(.top, 8)
                        }
                    }
                }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ContentUnavailableView("Song unavailable", systemImage: "music.note", description: Text("This song is no longer in your history."))
            }
        }
        .onScrollPhaseChange { _, phase in onScrollActivityChange(phase != .idle) }
        .onDisappear { onScrollActivityChange(false) }
        .toolbarVisibility(hidesNativeTabBar ? .hidden : .automatic, for: .tabBar)
        .safeAreaPadding(.bottom, hidesNativeTabBar ? 88 : 0)
        .navigationTitle("Song Info")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: retry) {
            guard let entry, player.connected else { return }
            info = nil; failed = false; isLoading = true
            do {
                let result = try await player.songInfo(for: entry.track)
                try Task.checkCancellation()
                info = result; isLoading = false
            } catch is CancellationError {
                // The next task owns the loading state.
            } catch {
                guard !Task.isCancelled else { return }
                failed = true; isLoading = false
            }
        }
        .alert("Couldn’t rate song", isPresented: Binding(get: { ratingError != nil }, set: { if !$0 { ratingError = nil } })) {
            Button("OK") { ratingError = nil }
        } message: { Text(ratingError ?? "") }
    }

    private func rate(positive: Bool) {
        Task {
            do { try await player.rateHistoryEntry(id: entryID, positive: positive) }
            catch is CancellationError {} catch {
                if player.connected { ratingError = error.localizedDescription }
            }
        }
    }
}

private struct IOSSongArtwork: View {
    let url: URL?
    let edge: CGFloat
    var body: some View {
        MercuryArtworkImage(url: url).frame(width: edge, height: edge).clipShape(RoundedRectangle(cornerRadius: edge > 100 ? 16 : 6))
            .accessibilityHidden(true)
    }
}

#endif
