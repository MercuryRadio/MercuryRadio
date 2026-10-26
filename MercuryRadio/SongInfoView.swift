import SwiftUI

/// Browsing saved history loads metadata; feedback on older entries leaves playback alone.
struct SongInfoView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var selection: UUID?
    @State private var info: PandoraSongInfo?
    @State private var isLoading = false
    @State private var failed = false
    @State private var retry = 0
    @State private var showsLyrics = false
    @State private var showsBiography = false
    @State private var creatingStation = false
    @State private var stationError: String?
    @State private var ratingError: String?
    private var entries: [RadioSession.PlaybackEntry] { Array(player.songInfoEntries.reversed()) }
    private var selected: RadioSession.PlaybackEntry? { entries.first { $0.id == selection } }
    private var requestKey: String { "\(selection?.uuidString ?? "none")-\(retry)-\(player.connected)" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                PanelWindowButtons(panel: .songInfo).fixedSize()
                if panels.compact.contains(.songInfo) {
                    ZStack {
                        PanelDragHandle(panels: panels, panel: .songInfo, caption: "Song Info window header", showsCaption: false)
                        HStack(spacing: 6) {
                            artwork(player.artworkURL, edge: 22)
                            TrackTicker(text: player.artist.isEmpty ? player.title : "\(player.artist) — \(player.title)")
                        }.font(.system(size: 11)).allowsHitTesting(false)
                    }.frame(maxWidth: .infinity).frame(height: 28)
                } else {
                    PanelDragHandle(panels: panels, panel: .songInfo, caption: "Song Info window header", showsCaption: false)
                        .frame(maxWidth: .infinity).frame(height: 28)
                }
                PanelOptionsMenu(panel: .songInfo)
            }.padding(.horizontal, 10).frame(height: 36)
                .overlay {
                    if !panels.compact.contains(.songInfo) { ExpandedPanelTitle(title: "Song Info") }
                }
            if !panels.compact.contains(.songInfo) {
                HSplitView {
                    historyList.frame(minWidth: 190, idealWidth: 220, maxWidth: 240)
                    detail.frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .background(PanelBackgroundDrag(panels: panels, panel: .songInfo))
        .disclosureGroupStyle(SongInfoDisclosureStyle())
        .onAppear { reconcileSelection() }
        .onChange(of: entries.map(\.id)) { _, _ in reconcileSelection() }
        .onChange(of: panels.compact.contains(.songInfo)) { _, _ in
            selection = player.currentPlaybackID ?? entries.first?.id
        }
        .onChange(of: selection) { _, _ in
            showsLyrics = false; showsBiography = false
        }
        .onChange(of: player.connected) { _, connected in
            if !connected { selection = nil; info = nil; failed = false; isLoading = false; ratingError = nil }
        }
        .task(id: requestKey) {
            info = nil; failed = false; isLoading = false
            guard player.connected, let selected else { return }
            let id = selected.id
            isLoading = true
            do {
                let result = try await player.songInfo(for: selected.track)
                try Task.checkCancellation()
                guard selection == id, player.connected else { return }
                info = result; isLoading = false
            } catch is CancellationError {
                // The replacement task owns the current selection's loading state.
            } catch {
                guard !Task.isCancelled, selection == id, player.connected else { return }
                failed = true; isLoading = false
            }
        }
        .alert("Couldn’t rate song", isPresented: Binding(get: { ratingError != nil }, set: { if !$0 { ratingError = nil } })) {
            Button("OK") { ratingError = nil }
        } message: { Text(ratingError ?? "") }
        .alert("Couldn’t create station", isPresented: Binding(get: { stationError != nil }, set: { if !$0 { stationError = nil } })) {
            Button("OK") { stationError = nil }
        } message: { Text(stationError ?? "") }
    }
    private func reconcileSelection() {
        if panels.compact.contains(.songInfo) {
            selection = player.currentPlaybackID ?? entries.first?.id
            return
        }
        if let selection, entries.contains(where: { $0.id == selection }) { return }
        selection = entries.first?.id
    }
    private var historyList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if entries.isEmpty {
                Text("Songs appear here as they start playing.")
                    .font(.callout).foregroundStyle(.secondary).padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(entries, selection: $selection) { entry in
                    HStack(spacing: 10) {
                        artwork(entry.track.artworkURL, edge: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text(entry.track.title).font(.system(size: 13, weight: .semibold)).lineLimit(2)
                                if entry.id == player.currentPlaybackID {
                                    Image(systemName: "speaker.wave.2.fill").font(.caption2)
                                        .foregroundStyle(selection == entry.id ? Color.primary : MercuryTheme.accent).accessibilityLabel("Current song")
                                }
                                if entry.rating != .none {
                                    Image(systemName: entry.rating == .up ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                                        .font(.caption2).foregroundStyle(selection == entry.id ? Color.primary : MercuryTheme.accent)
                                        .accessibilityLabel("\(entry.rating == .up ? "Thumbs up" : "Thumbs down") on \(entry.station)")
                                        .help("\(entry.rating == .up ? "Thumbs up" : "Thumbs down") on \(entry.station)")
                                }
                            }
                            Text(entry.track.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Label(entry.station, systemImage: "antenna.radiowaves.left.and.right")
                                .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                .help("Station: \(entry.station)")
                                .accessibilityLabel("Station: \(entry.station)")
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.padding(.vertical, 1).tag(entry.id).listRowSeparator(.hidden)
                        .contextMenu {
                            Button("Thumbs Up") { rate(entry, positive: true) }
                                .help("Thumbs up on \(entry.station)")
                                .accessibilityLabel("Thumbs up on \(entry.station)")
                                .disabled(!player.canRateHistoryEntry(entry))
                            Button("Thumbs Down") { rate(entry, positive: false) }
                                .help("Thumbs down on \(entry.station)")
                                .accessibilityLabel("Thumbs down on \(entry.station)")
                                .disabled(!player.canRateHistoryEntry(entry))
                            Divider()
                            Button("Create Station from Song") { createStation(from: entry) }
                                .disabled(!player.connected || creatingStation || entry.track.token.isEmpty)
                            Divider()
                            PandoraLinkMenu(song: entry.track)
                        }
                }.listStyle(.plain).scrollContentBackground(.hidden)
                    .accessibilityLabel("Current song and saved song history")
            }
            Text("\(entries.count) songs · Recent history")
                .font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.vertical, 10)
            if let error = player.historyStorageError {
                Text(error).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 12).padding(.bottom, 10)
            }
        }
    }
    @ViewBuilder private var detail: some View {
        if let selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    artwork(info?.albumArtworkURL ?? selected.track.artworkURL, edge: 180)
                        .frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(selected.track.title).font(.title2.bold())
                        Text(selected.track.artist).font(.headline).foregroundStyle(.secondary)
                        if !selected.track.album.isEmpty { Text(selected.track.album).font(.callout).foregroundStyle(.secondary) }
                        Text("Station: \(selected.station)").font(.callout).foregroundStyle(.secondary)
                        if selected.id != player.currentPlaybackID {
                            Text(selected.playedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                        }
                    }.textSelection(.enabled)
                    HStack(spacing: 14) {
                        Button { rate(selected, positive: false) } label: {
                            Image(systemName: selected.rating == .down ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                                .foregroundStyle(MercuryTheme.accent)
                                .frame(width: 28, height: 28).contentShape(Rectangle())
                        }.help(selected.rating == .down ? "Remove thumbs down" : "Thumbs down on \(selected.station)").accessibilityLabel(selected.rating == .down ? "Remove thumbs down" : "Thumbs down on \(selected.station)")
                        Button { rate(selected, positive: true) } label: {
                            Image(systemName: selected.rating == .up ? "hand.thumbsup.fill" : "hand.thumbsup")
                                .foregroundStyle(MercuryTheme.accent)
                                .frame(width: 28, height: 28).contentShape(Rectangle())
                        }.help(selected.rating == .up ? "Remove thumbs up" : "Thumbs up on \(selected.station)").accessibilityLabel(selected.rating == .up ? "Remove thumbs up" : "Thumbs up on \(selected.station)")
                        if player.ratingHistoryID == selected.id { ProgressView().controlSize(.small) }
                    }.buttonStyle(.plain).font(.system(size: 16)).disabled(!player.canRateHistoryEntry(selected))
                    if isLoading { ProgressView("Loading song details…").controlSize(.small) }
                    if failed {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Song details couldn’t be loaded.").font(.callout).foregroundStyle(.secondary)
                            Button("Try Again") { retry += 1 }
                        }
                    } else if !isLoading {
                        if info?.hadLoadingFailure == true {
                            Text("Some details couldn’t be loaded.").font(.callout).foregroundStyle(.secondary)
                            Button("Try Again") { retry += 1 }
                        }
                        lyricsSection
                        biographySection(artist: selected.track.artist)
                    }
                }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            }.id(selected.id)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "music.note.list").font(.largeTitle).foregroundStyle(.secondary)
                Text("Song Info").font(.headline)
                Text("Select a song to see its details.").font(.callout).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    private func createStation(from entry: RadioSession.PlaybackEntry) {
        guard !creatingStation, player.connected else { return }
        creatingStation = true
        Task {
            defer { creatingStation = false }
            do {
                let station = try await player.createStation(trackToken: entry.track.token)
                panels.search = ""
                player.selectStation(token: station.id)
            } catch is CancellationError {} catch {
                if player.connected { stationError = "“\(entry.track.title)”\n\(error.localizedDescription)" }
            }
        }
    }
    private func rate(_ entry: RadioSession.PlaybackEntry, positive: Bool) {
        Task {
            do { try await player.rateHistoryEntry(id: entry.id, positive: positive) }
            catch is CancellationError {} catch {
                if player.connected { ratingError = "“\(entry.track.title)” · \(entry.station)\n\(error.localizedDescription)" }
            }
        }
    }
    private var lyricsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            DisclosureGroup(isExpanded: $showsLyrics) {
                VStack(alignment: .leading, spacing: 8) {
                    if let lyrics = info?.lyrics, !lyrics.isEmpty {
                        ScrollView {
                            Text(lyrics).font(.body).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                        }.frame(minHeight: 180, maxHeight: 280)
                            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                            .accessibilityLabel("Complete song lyrics")
                        if let credit = info?.lyricsCredit { Text(credit).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                    } else { Text("Lyrics aren’t available for this song.").font(.callout).foregroundStyle(.secondary) }
                }.padding(.top, 8)
            } label: {
                Text("Lyrics").font(.headline).foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func biographySection(artist: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            DisclosureGroup(isExpanded: $showsBiography) {
                VStack(alignment: .leading, spacing: 8) {
                    if let biography = info?.biography, !biography.isEmpty {
                        Text(biography).font(.body).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let credit = info?.biographyCredit { Text(credit).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
                    } else { Text("Artist information isn’t available.").font(.callout).foregroundStyle(.secondary) }
                }.padding(.top, 8)
            } label: {
                HStack(spacing: 10) {
                    if let url = info?.artistArtworkURL { artwork(url, edge: 48) }
                    Text(artist.isEmpty ? "About the artist" : "About \(artist)").font(.headline).foregroundStyle(.primary)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
    private func artwork(_ url: URL?, edge: CGFloat) -> some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image { image.resizable().scaledToFill() }
            else {
                Image(systemName: "music.note").font(.system(size: edge / 3)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.primary.opacity(0.06))
            }
        }.frame(width: edge, height: edge).clipShape(RoundedRectangle(cornerRadius: edge > 100 ? 12 : 5))
            .accessibilityHidden(true)
    }
}

/// One full-width button owns the disclosure header's entire hit area.
private struct SongInfoDisclosureStyle: DisclosureGroupStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { configuration.isExpanded.toggle() } label: {
                HStack(spacing: 8) {
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(width: 12)
                    configuration.label
                }.frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityValue(configuration.isExpanded ? "Expanded" : "Collapsed")
            if configuration.isExpanded { configuration.content }
        }
    }
}
