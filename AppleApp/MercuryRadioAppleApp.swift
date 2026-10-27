import SwiftUI

@main
struct MercuryRadioAppleApp: App {
    @StateObject private var player = PlayerModel()
    var body: some Scene {
        WindowGroup {
            AppleRadioView().environmentObject(player)
        }
    }
}

struct AppleRadioView: View {
    @EnvironmentObject private var player: PlayerModel
    var body: some View {
        Group {
            if player.connected {
                #if os(tvOS)
                HStack(spacing: 64) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            Text("Stations").font(.title)
                            ForEach(player.stations) { station in
                                Button(station.stationName) { player.selectStation(token: station.id) }
                            }
                            Button("Refresh Stations", action: player.refreshStations).disabled(player.isRefreshingStations)
                            Button("Sign Out", action: player.signOut)
                        }.padding()
                    }.frame(maxWidth: 520).focusSection()
                    AppleNowPlaying().frame(maxWidth: .infinity).focusSection()
                }.padding(60).onPlayPauseCommand(perform: player.toggle)
                #else
                NavigationSplitView {
                    List {
                        ForEach(player.stations) { station in
                            NavigationLink {
                                AppleNowPlaying().onAppear {
                                    if player.stationToken != station.id { player.selectStation(token: station.id) }
                                }
                            } label: {
                                Label(station.stationName, systemImage: player.stationToken == station.id ? "speaker.wave.2.fill" : "radio")
                            }
                        }
                    }
                    .navigationTitle("Stations")
                    .overlay { if player.stations.isEmpty { ContentUnavailableView("No stations", systemImage: "radio", description: Text("Create a station on pandora.com, then refresh.")) } }
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button("Sign Out", action: player.signOut) }
                        ToolbarItem(placement: .topBarTrailing) { Button("Refresh", systemImage: "arrow.clockwise", action: player.refreshStations).disabled(player.isRefreshingStations) }
                    }
                } detail: { AppleNowPlaying() }
                #endif
            } else { AppleSignIn() }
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
            Text("Mercury Radio").font(.largeTitle.bold())
            Text("Sign in to Pandora").font(.title2)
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
                AsyncImage(url: player.artworkURL) { image in image.resizable().scaledToFit() } placeholder: {
                    Image(systemName: "music.note").resizable().scaledToFit().padding(64).foregroundStyle(.secondary)
                }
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
