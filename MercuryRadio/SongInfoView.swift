import SwiftUI

/// Main-window detail content. Browsing a historical song never starts playback.
struct SongInfoView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var info: PandoraSongInfo?
    @State private var isLoading = false
    @State private var failed = false
    @State private var retry = 0
    @State private var showsLyrics = false
    @State private var showsBiography = false
    @State private var creatingStation = false
    @State private var stationError: String?
    @State private var ratingError: String?
    private var selected: RadioSession.PlaybackEntry? {
        let id = panels.selectedHistoryID ?? player.currentPlaybackID
        return player.songInfoEntries.first { $0.id == id }
    }
    private var requestKey: String { "\(selected?.id.uuidString ?? "none")-\(retry)-\(player.connected)" }

    var body: some View {
        detail
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .disclosureGroupStyle(SongInfoDisclosureStyle())
            .onChange(of: selected?.id) { _, _ in
                showsLyrics = false
                showsBiography = false
            }
            .task(id: requestKey, loadDetails)
            .alert("Couldn’t rate song", isPresented: Binding(get: { ratingError != nil }, set: { if !$0 { ratingError = nil } })) {
                Button("OK") { ratingError = nil }
            } message: { Text(ratingError ?? "") }
            .alert("Couldn’t create station", isPresented: Binding(get: { stationError != nil }, set: { if !$0 { stationError = nil } })) {
                Button("OK") { stationError = nil }
            } message: { Text(stationError ?? "") }
    }

    private func loadDetails() async {
        info = nil
        failed = false
        isLoading = false
        guard player.connected, let selected else { return }
        let id = selected.id
        isLoading = true
        do {
            let result = try await player.songInfo(for: selected.track)
            try Task.checkCancellation()
            guard self.selected?.id == id, player.connected else { return }
            info = result
            isLoading = false
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled, self.selected?.id == id else { return }
            failed = true
            isLoading = false
        }
    }
    @ViewBuilder private var detail: some View {
        if let selected {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    artwork(info?.albumArtworkURL ?? selected.track.artworkURL, edge: 240)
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
                    Menu("Song Actions", systemImage: "ellipsis.circle") {
                        Button("Create Station from Song") { createStation(from: selected) }
                            .disabled(!player.connected || creatingStation || selected.track.token.isEmpty)
                        PandoraLinkMenu(song: selected.track)
                    }.menuStyle(.borderlessButton).fixedSize()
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
                }.padding(32).frame(maxWidth: .infinity, alignment: .leading)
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
                panels.showStations()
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
        MercuryArtworkImage(url: url).frame(width: edge, height: edge).clipShape(RoundedRectangle(cornerRadius: edge > 100 ? 12 : 5))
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
