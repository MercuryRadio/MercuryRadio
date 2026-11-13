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
                            ForEach(player.visibleStations) { station in
                                Button(station.displayName) { player.selectStation(token: station.id) }
                            }
                            Button("Refresh Stations", action: player.refreshStations).disabled(player.isRefreshingStations)
                            Button("Sign Out", action: player.signOut)
                        }.padding()
                    }.frame(maxWidth: 520).focusSection()
                    AppleNowPlaying().frame(maxWidth: .infinity).focusSection()
                }.padding(60).onPlayPauseCommand(perform: player.toggle)
                #elseif os(iOS)
                IOSPlayerNavigation()
                #else
                NavigationSplitView {
                    List {
                        ForEach(player.visibleStations) { station in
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
        .onChange(of: scenePhase) { _, phase in if phase == .active { player.syncHistoryNow() } }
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

private struct AppleNowPlaying: View {
    @EnvironmentObject private var player: PlayerModel
    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                MercuryArtworkImage(url: player.artworkURL, contentMode: .fit)
                    .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 360, maxHeight: 360).clipShape(RoundedRectangle(cornerRadius: 20))
                Text(player.title).font(.title.bold()).multilineTextAlignment(.center)
                Text(player.artist).font(.title2).foregroundStyle(.secondary)
                if !player.station.isEmpty { Text(player.station).foregroundStyle(.secondary) }
                if player.isLoading { ProgressView("Loading…") }
                HStack(spacing: 32) {
                    Button(player.disliked ? "Remove thumbs down" : "Dislike", systemImage: player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown", action: { player.rateCurrentTrack(positive: false) }).disabled(!player.canRate)
                    Button(player.isPlaying || player.isLoading ? "Pause" : "Play", systemImage: player.isPlaying || player.isLoading ? "pause.fill" : "play.fill", action: player.toggle)
                        .buttonStyle(.borderedProminent)
                    Button("Skip", systemImage: "forward.end.fill", action: player.next).disabled(player.isLoading || player.stationToken == nil)
                    Button(player.liked ? "Remove thumbs up" : "Like", systemImage: player.liked ? "hand.thumbsup.fill" : "hand.thumbsup", action: { player.rateCurrentTrack(positive: true) }).disabled(!player.canRate)
                }.labelStyle(.iconOnly).controlSize(.large)
                #if os(iOS) || os(visionOS)
                Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...1) {
                    Text("Volume")
                }.frame(maxWidth: 360)
                #endif
            }.padding(32).frame(maxWidth: .infinity)
        }
    }
}

#if os(iOS)
// The player owns the navigation stack, so Back and swipe-back always lead home.
private struct IOSPlayerNavigation: View {
    @EnvironmentObject private var player: PlayerModel

    var body: some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            IPadPlayerNavigation()
        } else {
            phoneNavigation
        }
    }
    private var phoneNavigation: some View {
        NavigationStack {
            IOSMainPlayer()
                .navigationTitle("Main Player")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            NavigationLink("Settings") { IOSSettingsView() }
                            Button("Sign Out", action: player.signOut)
                        } label: {
                            Label("Settings and account", systemImage: "gearshape")
                        }
                    }
                }
        }
    }
}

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

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 700
            let panelWidth = min(340, max(280, geometry.size.width * 0.32))
            HStack(spacing: 0) {
                if wide && panelVisible && panelSide == .left {
                    browserPanel(compact: false).frame(width: panelWidth)
                    Divider()
                }
                mainPlayer
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if wide && panelVisible && panelSide == .right {
                    Divider()
                    browserPanel(compact: false).frame(width: panelWidth)
                }
            }
            .sheet(isPresented: Binding(
                get: { !wide && panelVisible }, set: { panelVisible = $0 })) {
                browserPanel(compact: true).presentationDetents([.large])
            }
            .onChange(of: wide, initial: true) { _, wide in panelVisible = wide }
        }
    }

    private var mainPlayer: some View {
        NavigationStack(path: $detailPath) {
            IOSMainPlayer(showsStationsButton: false, showsHistoryButton: false, usesTabletControls: true,
                          maximumWidth: 560, maximumArtworkEdge: 420)
                .navigationTitle("Main Player")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: IPadDetailRoute.self) { route in
                    switch route {
                    case .settings:
                        IOSSettingsView()
                            .toolbarColorScheme(nil, for: .navigationBar)
                            .toolbarBackgroundVisibility(.automatic, for: .navigationBar)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Stations and Song History", systemImage: panelSide == .left ? "sidebar.left" : "sidebar.right") {
                            panelVisible.toggle()
                        }.accessibilityValue(panelVisible ? "Shown" : "Hidden")
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            NavigationLink("Settings", value: IPadDetailRoute.settings)
                            Button("Sign Out", action: player.signOut)
                        } label: { Label("Settings and account", systemImage: "gearshape") }
                    }
                }
        }
    }

    private func browserPanel(compact: Bool) -> some View {
        let panelBackground = Color(uiColor: .systemGroupedBackground)
        return NavigationStack {
            Group {
                if panelTab == .stations {
                    IOSStationsView(onStationSelected: {
                        detailPath.removeAll()
                        if compact { panelVisible = false }
                    }, usesInlineSearch: true)
                } else {
                    IOSSongHistoryView()
                }
            }
            .scrollContentBackground(.hidden)
            .background(panelBackground)
            .toolbarBackground(panelBackground, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker("Panel content", selection: $panelTab) {
                    ForEach(IPadPanelTab.allCases) { tab in Text(tab.title).tag(tab) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(panelBackground)
            }
            .toolbar {
                if compact {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { panelVisible = false }
                    }
                }
            }
        }
    }
}

private struct IOSSettingsView: View {
    @EnvironmentObject private var player: PlayerModel
    @AppStorage("ipadPanelSide") private var panelSide = IPadPanelSide.left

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
            Section("Stations") {
                Toggle("Show QuickMix (Shuffle Stations)", isOn: Binding(
                    get: { player.showQuickMix }, set: player.setShowQuickMix))
                Text("Show Pandora’s mix of your stations in the station list. Hiding it won’t stop current playback.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Song History") {
                Toggle("Sync song history with iCloud", isOn: Binding(
                    get: { player.historySyncEnabled }, set: player.setHistorySyncEnabled))
                Text("Off by default. Enable on each device to combine up to 500 songs played in MercuryRadio, using the same iCloud and Pandora accounts.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Turning this off keeps your local history and leaves existing iCloud history in place.")
                    .font(.caption).foregroundStyle(.secondary)
                if player.historySyncEnabled {
                    Text(player.historySyncStatus).font(.caption).foregroundStyle(.secondary)
                    Button("Sync Now", action: player.syncHistoryNow)
                        .disabled(!player.connected || player.isSyncingHistory)
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The Mac player's hierarchy and control grouping, sized for a touch screen.
private struct IOSMainPlayer: View {
    @EnvironmentObject private var player: PlayerModel
    var showsStationsButton = true
    var showsHistoryButton = true
    var usesTabletControls = false
    @State private var controlsVisible = true
    var maximumWidth: CGFloat = 420
    var maximumArtworkEdge: CGFloat = 320

    var body: some View {
        if usesTabletControls { immersivePlayer }
        else { standardPlayer }
    }

    private var standardPlayer: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 16) {
                    IOSSongArtwork(url: player.artworkURL,
                                   edge: min(maximumArtworkEdge, max(100, min(geometry.size.width, maximumWidth) - 48), max(100, geometry.size.height - 300)))
                        .frame(maxWidth: .infinity)
                        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                        .accessibilityHidden(false)
                        .accessibilityLabel("Current album artwork")
                    VStack(alignment: .leading, spacing: 4) {
                        Text(player.title).font(.title3.weight(.semibold)).lineLimit(2)
                        Text(player.artist).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        Text(player.album.isEmpty ? " " : player.album)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            .accessibilityHidden(player.album.isEmpty)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 5) {
                        ProgressView(value: min(max(0, player.elapsed), max(1, player.duration)), total: max(1, player.duration))
                            .accessibilityLabel("Playback progress")
                        HStack {
                            Text(playbackTime(player.elapsed))
                            Spacer()
                            Text(playbackTime(player.duration))
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 0) {
                        HStack(spacing: 0) {
                            if showsStationsButton {
                                NavigationLink { IOSStationsView() } label: {
                                    playerIcon("list.bullet", label: "Stations")
                                }
                            }
                            if showsHistoryButton {
                                NavigationLink { IOSSongHistoryView() } label: {
                                    playerIcon("clock.arrow.circlepath", label: "Song Info")
                                }
                            }
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 0) {
                            Button(action: player.toggle) {
                                playerIcon(player.isPlaying || player.isLoading ? "pause.fill" : "play.fill",
                                           label: player.isPlaying || player.isLoading ? "Pause" : "Play")
                                    .font(.title2.weight(.semibold))
                            }.disabled(player.stationToken == nil)
                            Button(action: player.next) {
                                playerIcon("forward.end.fill", label: "Skip song")
                            }.disabled(player.stationToken == nil || player.isLoading)
                        }
                        Spacer(minLength: 4)
                        HStack(spacing: 0) {
                            Button { player.rateCurrentTrack(positive: false) } label: {
                                playerIcon(player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown",
                                           label: player.disliked ? "Remove thumbs down" : "Dislike song")
                            }
                            Button { player.rateCurrentTrack(positive: true) } label: {
                                playerIcon(player.liked ? "hand.thumbsup.fill" : "hand.thumbsup",
                                           label: player.liked ? "Remove thumbs up" : "Like song")
                            }
                        }.disabled(!player.canRate)
                    }.buttonStyle(.plain).font(.system(size: 18))
                    HStack(spacing: 10) {
                        Image(systemName: "speaker.fill")
                        Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...1) {
                            Text("Volume")
                        }
                        Image(systemName: "speaker.wave.3.fill")
                    }.font(.caption).foregroundStyle(.secondary)
                    if player.isLoading { ProgressView("Loading…").font(.caption) }
                }
                .padding(24)
                .frame(maxWidth: maximumWidth)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
    }

    /// Artwork stays aspect-fit in the complete player canvas; ambient color fills
    /// the space where cover and window aspect ratios differ. Glass floats above
    /// the image instead of reducing the space available to the artwork.
    private var immersivePlayer: some View {
        GeometryReader { geometry in
            let compactHeight = geometry.size.height < 500
            let margin: CGFloat = geometry.size.width < 400 ? 12 : 24
            ZStack {
                IPadAmbientArtwork(url: player.artworkURL)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: togglePlaybackControls)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Album artwork")
                    .accessibilityValue(controlsVisible ? "Playback controls visible" : "Playback controls hidden")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityHint("Double-tap to show or hide playback controls")
                // Gentle dimming behind floating controls keeps clear glass legible
                // without modifying the source image or cropping its edges.
                VStack {
                    Spacer()
                    LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
                        .frame(height: min(380, geometry.size.height * 0.65))
                }.allowsHitTesting(false).opacity(controlsVisible ? 1 : 0)
                GlassEffectContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        if !compactHeight {
                            HStack {
                                Spacer()
                                immersiveVolume
                                    .frame(width: 210)
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .glassEffect(.clear, in: Capsule())
                            }
                            .padding(.top, max(geometry.safeAreaInsets.top, 84) + 12)
                        }
                        Spacer(minLength: 12)
                        VStack(spacing: compactHeight ? 10 : 18) {
                            tabletPlaybackControls.frame(maxWidth: 520)
                            VStack(alignment: .leading, spacing: compactHeight ? 8 : 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(player.title).font(.title3.weight(.semibold))
                                        .lineLimit(compactHeight ? 1 : 2)
                                    Text(player.artist).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                    if !compactHeight && !player.album.isEmpty {
                                        Text(player.album).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                }
                                VStack(spacing: 4) {
                                    ProgressView(value: min(max(0, player.elapsed), max(1, player.duration)), total: max(1, player.duration))
                                        .tint(.white).accessibilityLabel("Playback progress")
                                    HStack {
                                        Text(playbackTime(player.elapsed))
                                        Spacer()
                                        Text(playbackTime(player.duration))
                                    }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                }
                                if compactHeight { immersiveVolume }
                                if player.isLoading { ProgressView("Loading…").font(.caption) }
                            }
                            .padding(compactHeight ? 14 : 20)
                            .frame(maxWidth: 620, alignment: .leading)
                            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 24))
                        }
                        .padding(.bottom, max(geometry.safeAreaInsets.bottom, 16))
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
        .ignoresSafeArea(.container)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarVisibility(controlsVisible ? .visible : .hidden, for: .navigationBar)
    }

    private func togglePlaybackControls() {
        withAnimation(.easeInOut(duration: 0.25)) { controlsVisible.toggle() }
    }

    private var immersiveVolume: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
            Slider(value: Binding(get: { player.volume }, set: { player.setVolume($0) }), in: 0...1) {
                Text("Volume")
            }.tint(.white)
            Image(systemName: "speaker.wave.3.fill")
        }.font(.caption)
    }

    private func tabletControlIcon(_ name: String, label: String, size: CGFloat) -> some View {
        playerIcon(name, label: label, edge: 60)
            .font(.system(size: size, weight: .semibold))
            .glassEffect(.clear.interactive(), in: Circle())
            .contentShape(Circle())
    }

    private var tabletPlaybackControls: some View {
        HStack(spacing: 0) {
            Button { player.rateCurrentTrack(positive: false) } label: {
                tabletControlIcon(player.disliked ? "hand.thumbsdown.fill" : "hand.thumbsdown",
                                  label: player.disliked ? "Remove thumbs down" : "Dislike song", size: 28)
            }.disabled(!player.canRate)
            Spacer(minLength: 12)
            HStack(spacing: 8) {
                Button(action: player.toggle) {
                    tabletControlIcon(player.isPlaying || player.isLoading ? "pause.fill" : "play.fill",
                                      label: player.isPlaying || player.isLoading ? "Pause" : "Play", size: 36)
                }.disabled(player.stationToken == nil)
                Button(action: player.next) {
                    tabletControlIcon("forward.end.fill", label: "Skip song", size: 30)
                }.disabled(player.stationToken == nil || player.isLoading)
            }
            Spacer(minLength: 12)
            Button { player.rateCurrentTrack(positive: true) } label: {
                tabletControlIcon(player.liked ? "hand.thumbsup.fill" : "hand.thumbsup",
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

/// Share a single AsyncImage between the visible cover and its ambient palette.
/// Reset the image loader on URL changes so a missing cover cannot show old art.
private struct IPadAmbientArtwork: View {
    let url: URL?
    @State private var palette = MercuryArtworkPalette.fallback.map { Color(red: $0.x, green: $0.y, blue: $0.z) }

    var body: some View {
        ZStack {
            IPadAmbientLight(colors: palette)
                .id(palette).transition(.opacity)
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(contentMode: .fit)
                            .onAppear { updatePalette(from: image) }
                    } else {
                        MercuryArtworkPlaceholder()
                            .onAppear { if phase.error != nil { resetPalette() } }
                    }
                }.id(url)
            } else {
                MercuryArtworkPlaceholder().onAppear { resetPalette() }
            }
        }
    }
    private func updatePalette(from image: Image) {
        let renderer = ImageRenderer(content: image.resizable().aspectRatio(contentMode: .fit).frame(width: 32, height: 32))
        renderer.scale = 1
        guard let snapshot = renderer.cgImage else { resetPalette(); return }
        let colors = MercuryArtworkPalette.samples(from: snapshot).map { Color(red: $0.x, green: $0.y, blue: $0.z) }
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
private struct IPadAmbientLight: View {
    let colors: [Color]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion || scenePhase != .active)) { timeline in
            let time = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let bounds = Path(CGRect(origin: .zero, size: size))
                context.fill(bounds, with: .linearGradient(
                    Gradient(colors: colors.map { $0.opacity(0.38) }), startPoint: .zero,
                    endPoint: CGPoint(x: size.width, y: size.height)))
                context.blendMode = .screen
                for index in colors.indices {
                    let phase = Double(index) * 1.7
                    let center = CGPoint(x: size.width * (0.5 + 0.42 * sin(time * 0.09 + phase)),
                                         y: size.height * (0.5 + 0.42 * cos(time * 0.07 + phase)))
                    let radius = max(size.width, size.height) * (0.68 + 0.08 * sin(time * 0.045 + phase))
                    context.fill(bounds, with: .radialGradient(
                        Gradient(colors: [colors[index].opacity(0.42), colors[index].opacity(0)]),
                        center: center, startRadius: 0, endRadius: radius))
                }
            }.background(.black)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct IOSStationsView: View {
    @EnvironmentObject private var player: PlayerModel
    @Environment(\.dismiss) private var dismiss
    var onStationSelected: (() -> Void)? = nil
    var usesInlineSearch = false
    @State private var inlineSearchVisible = false
    @FocusState private var inlineSearchFocused: Bool
    @State private var query = ""
    @State private var searchPresented = false
    @State private var results: [PandoraStationSearchResult] = []
    @State private var isSearching = false
    @State private var searchError: String?
    @State private var stationToDelete: PandoraStation?
    @State private var addedStationToPlay: String?
    @State private var isSaving = false
    @State private var actionError: String?
    @State private var mutation: Task<Void, Never>?

    private var searchTerm: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var addedStationIsPlaying: Bool {
        guard let token = addedStationToPlay else { return false }
        return player.stationToken == token && player.currentTrack != nil && player.isPlaying && !player.isLoading
    }

    var body: some View {
        Group {
            if usesInlineSearch { stationList }
            else {
                stationList.searchable(text: $query, isPresented: $searchPresented,
                    placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Add stations: artist or song")
            }
        }
    }

    private var stationList: some View {
        List {
            if usesInlineSearch && inlineSearchVisible {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Add stations: artist or song", text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($inlineSearchFocused)
                        .submitLabel(.search)
                        .accessibilityLabel("Search artists or songs to add a station")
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
                .onChange(of: inlineSearchFocused) { _, focused in
                    if focused { searchPresented = true }
                }
                .onChange(of: query) { _, value in
                    if !value.isEmpty { searchPresented = true }
                }
            }
            if searchPresented {
                Section("Add a station") {
                    if searchTerm.isEmpty {
                        Text("Search for an artist or song, then tap + to add a station.")
                            .foregroundStyle(.secondary)
                    } else if isSearching {
                        ProgressView("Searching Pandora…")
                            .frame(maxWidth: .infinity, alignment: .center)
                    } else if let searchError {
                        Text(searchError).foregroundStyle(.secondary)
                    } else if results.isEmpty {
                        Text("No matching artists or songs.").foregroundStyle(.secondary)
                    } else {
                        ForEach(results) { result in
                            Button { addStation(result) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: result.kind == .artist ? "person.fill" : "music.note")
                                        .foregroundStyle(.secondary).frame(width: 24)
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(result.name).foregroundStyle(.primary)
                                        Text([result.artist, result.kind.rawValue].compactMap { $0 }.joined(separator: " · "))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "plus.circle.fill").foregroundStyle(.tint)
                                }.padding(.vertical, 4)
                            }
                            .disabled(isSaving || !player.connected)
                            .accessibilityLabel("Add station from \(result.name), \(result.kind.rawValue)")
                        }
                    }
                }
            } else {
                ForEach(player.orderedStations) { station in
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
        }
        .scrollBounceBehavior(.always)
        .navigationTitle("Stations")
        .navigationBarTitleDisplayMode(.inline)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top < -60
        } action: { _, pulledDown in
            guard usesInlineSearch, pulledDown, !inlineSearchVisible else { return }
            withAnimation { inlineSearchVisible = true }
        }
        .accessibilityAction(named: "Search to add a station") {
            if usesInlineSearch { inlineSearchVisible = true; inlineSearchFocused = true }
            else { searchPresented = true }
        }
        .onChange(of: searchPresented) { _, presented in
            if !presented {
                query = ""
                if usesInlineSearch { inlineSearchFocused = false; inlineSearchVisible = false }
            }
        }
        .task(id: "\(player.connectionRevision):\(searchTerm)") { await search() }
        .overlay {
            if !searchPresented && player.visibleStations.isEmpty {
                ContentUnavailableView("No stations yet", systemImage: "radio",
                                       description: Text("Pull down to search for an artist or song and add a station."))
                    .allowsHitTesting(false)
            }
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
    private func search() async {
        let term = searchTerm
        let account = player.connectionRevision
        results = []; searchError = nil; isSearching = false
        guard !term.isEmpty, player.connected else { return }
        isSearching = true
        defer { if !Task.isCancelled { isSearching = false } }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let found = try await player.searchStationSeeds(term)
            guard !Task.isCancelled, player.connectionRevision == account, searchTerm == term else { return }
            results = found
        } catch {
            guard !Task.isCancelled, player.connectionRevision == account, searchTerm == term else { return }
            searchError = error.localizedDescription
        }
    }
    private func addStation(_ result: PandoraStationSearchResult) {
        updateStations {
            let station = try await player.createStation(musicToken: result.musicToken)
            addedStationToPlay = station.id
            player.selectStation(token: station.id)
            searchPresented = false
            query = ""
        }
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

    var body: some View {
        List(Array(player.songInfoEntries.reversed())) { entry in
            NavigationLink {
                IOSSongDetailView(entryID: entry.id)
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
        }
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

private func playbackTime(_ seconds: Double) -> String {
    let value = seconds.isFinite ? Int(min(359999, max(0, seconds))) : 0
    return String(format: "%d:%02d", value / 60, value % 60)
}
#endif
