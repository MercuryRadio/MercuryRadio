import SwiftUI

/// Selection only browses metadata; playback stays with the current station.
struct MacHistorySidebar: View {
    @Environment(\.self) private var appearanceEnvironment
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var creatingStation = false
    @State private var stationError: String?
    @State private var ratingError: String?
    // Resolve the semantic foreground before crossing the native List row host.
    // Native row hosts can otherwise resolve their labels in a different appearance.
    private var rowForeground: Color { Color(Color.primary.resolve(in: appearanceEnvironment)) }
    private var selection: Binding<UUID?> {
        Binding(get: { panels.selectedHistoryID }, set: panels.selectHistory)
    }
    private var entries: [RadioSession.PlaybackEntry] {
        player.songInfoEntries.reversed().filter { entry in
            let query = panels.historySearch.trimmingCharacters(in: .whitespacesAndNewlines)
            return query.isEmpty || [entry.track.title, entry.track.artist, entry.track.album, entry.station]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
    var body: some View {
        VStack(spacing: 0) {
            TextField("Find a song", text: $panels.historySearch)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 12).padding(.bottom, 8)
                .onExitCommand { panels.historySearch = "" }
            historyList
        }
        .alert("Couldn’t rate song", isPresented: Binding(get: { ratingError != nil }, set: { if !$0 { ratingError = nil } })) {
            Button("OK") { ratingError = nil }
        } message: { Text(ratingError ?? "") }
        .alert("Couldn’t create station", isPresented: Binding(get: { stationError != nil }, set: { if !$0 { stationError = nil } })) {
            Button("OK") { stationError = nil }
        } message: { Text(stationError ?? "") }
    }
    private var historyList: some View {
        VStack(alignment: .leading, spacing: 0) {
            if entries.isEmpty {
                Text(panels.historySearch.isEmpty ? "Songs appear here as they start playing." : "No matching songs.")
                    .font(.callout).foregroundStyle(.secondary).padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(entries, selection: selection) { entry in
                    HStack(spacing: 10) {
                        artwork(entry.track.artworkURL, edge: 42)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 4) {
                                Text(entry.track.title).font(.body.weight(.semibold)).lineLimit(2)
                                if entry.id == player.currentPlaybackID {
                                    Image(systemName: "speaker.wave.2.fill").font(.caption2)
                                        .foregroundStyle(panels.selectedHistoryID == entry.id ? rowForeground : MercuryTheme.accent).accessibilityLabel("Current song")
                                }
                                if entry.rating != .none {
                                    Image(systemName: entry.rating == .up ? "hand.thumbsup.fill" : "hand.thumbsdown.fill")
                                        .font(.caption2).foregroundStyle(panels.selectedHistoryID == entry.id ? rowForeground : MercuryTheme.accent)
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
                    }.foregroundStyle(rowForeground).padding(.vertical, 1).tag(entry.id).listRowSeparator(.hidden)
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
    private func artwork(_ url: URL?, edge: CGFloat) -> some View {
        MercuryArtworkImage(url: url).frame(width: edge, height: edge).clipShape(RoundedRectangle(cornerRadius: edge > 100 ? 12 : 5))
            .accessibilityHidden(true)
    }
}
