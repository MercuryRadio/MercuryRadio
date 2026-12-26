import SwiftUI

/// A persistent reader for the current song, independent of History navigation.
struct MacSongReadingView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @State private var section = Section.artist
    @State private var info: PandoraSongInfo?
    @State private var loadedPlaybackID: UUID?
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var retry = 0

    private enum Section: String, CaseIterable, Identifiable {
        case artist, lyrics
        var id: String { rawValue }
        var title: String {
            switch self {
            case .lyrics: "Lyrics"
            case .artist: "Artist"
            }
        }
    }

    private var requestKey: String {
        "\(player.currentPlaybackID?.uuidString ?? "none")-\(retry)-\(player.connected)"
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Read song information", selection: $section) {
                ForEach(Section.allCases) { section in
                    Text(section.title).tag(section)
                }
            }
            .pickerStyle(.segmented).labelsHidden()
            .padding(.horizontal, 24).padding(.vertical, 12)
            readingContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: requestKey, loadInformation)
        .onExitCommand(perform: panels.hideReadingView)
    }

    @ViewBuilder private var readingContent: some View {
        if player.currentPlaybackID == nil {
            if player.isLoading { ProgressView("Loading next song…") }
            else { ContentUnavailableView("No Song Playing", systemImage: "music.note") }
        } else if isLoading || loadedPlaybackID != player.currentPlaybackID {
            ProgressView("Loading song information…")
        } else if let loadError {
            VStack(spacing: 12) {
                ContentUnavailableView("Couldn’t Load Song Information", systemImage: "wifi.exclamationmark",
                                       description: Text(loadError))
                Button("Try Again", action: reload)
            }.padding(24)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch section {
                    case .lyrics:
                        MacReadingText(text: info?.lyrics, credit: info?.lyricsCredit,
                                       unavailableMessage: "Lyrics aren’t available for this song.")
                    case .artist:
                        MacReadingText(text: info?.biography, credit: info?.biographyCredit,
                                       unavailableMessage: "Artist information isn’t available for this song.")
                    }
                    if info?.hadLoadingFailure == true {
                        Label("Some information couldn’t be loaded.", systemImage: "exclamationmark.circle")
                            .font(.callout).foregroundStyle(.secondary)
                        Button("Try Again", action: reload)
                    }
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 24)
                .frame(maxWidth: .infinity, alignment: .center)
            }
            // A new song or section starts at the top. Progress ticks and pause
            // keep the same scroll view and reading position.
            .id("\(player.currentPlaybackID?.uuidString ?? "none")-\(section.rawValue)")
            .defaultScrollAnchor(.top)
        }
    }

    private func reload() { retry += 1 }

    private func loadInformation() async {
        info = nil
        loadError = nil
        isLoading = true
        guard player.connected, let track = player.currentTrack,
              let playbackID = player.currentPlaybackID else {
            loadedPlaybackID = nil
            isLoading = false
            return
        }
        do {
            let result = try await player.songInfo(for: track)
            try Task.checkCancellation()
            guard player.connected, player.currentPlaybackID == playbackID else { return }
            info = result
            loadedPlaybackID = playbackID
            isLoading = false
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled, player.connected, player.currentPlaybackID == playbackID else { return }
            loadedPlaybackID = playbackID
            loadError = error.localizedDescription
            isLoading = false
        }
    }
}
