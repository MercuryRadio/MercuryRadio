import SwiftUI

/// Explicit AppKit sizing prevents SwiftUI's segmented picker from switching
/// between its equal-width and fitted intrinsic sizes during search updates.
private struct StationSourceControl: NSViewRepresentable {
    @Binding var browseGenres: Bool
    let isEnabled: Bool
    func makeCoordinator() -> Coordinator { Coordinator(selection: $browseGenres) }
    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl(labels: ["Artists and Songs", "Genres"], trackingMode: .selectOne,
            target: context.coordinator, action: #selector(Coordinator.selectSource(_:)))
        control.segmentDistribution = .fillProportionally
        control.setAccessibilityLabel("Create station from")
        return control
    }
    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.selection = $browseGenres
        control.selectedSegment = browseGenres ? 1 : 0
        control.isEnabled = isEnabled
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSSegmentedControl, context: Context) -> CGSize? {
        CGSize(width: 236, height: 24)
    }
    final class Coordinator: NSObject {
        var selection: Binding<Bool>
        init(selection: Binding<Bool>) { self.selection = selection }
        @objc func selectSource(_ sender: NSSegmentedControl) { selection.wrappedValue = sender.selectedSegment == 1 }
    }
}

private struct StationSeedSearchSheet: View {
    @EnvironmentObject private var player: PlayerModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let actionTitle: String
    let prompt: String
    var allowsGenres = false
    @State private var browseGenres = false
    @State private var genreCache: [PandoraGenreCategory]?
    let onSelect: @MainActor (PandoraStationSearchResult) async throws -> Void
    @State private var query = ""
    @State private var results: [PandoraStationSearchResult] = []
    @State private var selection: String?
    @State private var isSearching = false
    @State private var isSaving = false
    @State private var error: String?
    @FocusState private var searchFocused: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.headline)
            if allowsGenres {
                HStack(spacing: 8) {
                    Text("Create station from").fixedSize().frame(width: 116, alignment: .leading)
                    StationSourceControl(browseGenres: $browseGenres, isEnabled: !isSaving)
                        .frame(width: 236, height: 24)
                }.frame(width: 360)
            }
            TextField(browseGenres ? "Filter genres" : "Search artists or songs", text: $query).textFieldStyle(.roundedBorder)
                .focused($searchFocused).disabled(isSaving).frame(width: 360)
            List(results, selection: $selection) { result in
                HStack {
                    Image(systemName: result.kind == .artist ? "person.fill" : "music.note")
                        .foregroundStyle(.secondary).frame(width: 20)
                    VStack(alignment: .leading) {
                        Text(result.name).lineLimit(1)
                        Text(result.artist ?? result.kind.rawValue).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }.tag(result.id)
            }.listStyle(.inset).disabled(isSaving)
                .frame(width: 360, alignment: .leading)
                .overlay {
                    if results.isEmpty && !isSearching {
                        Text(browseGenres ? "No matching genres."
                             : (query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? prompt : "No matching artists or songs."))
                            .foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                    }
                }
            if let error { Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                if isSearching || isSaving { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(isSaving)
                Button(actionTitle) { applySelection() }.keyboardShortcut(.defaultAction)
                    .disabled(selection == nil || isSaving || isSearching || !player.connected)
            }
        }
        // Fix the content bounds before adding margins. Otherwise the List's
        // changing ideal width (empty/loading/results) can consume the padding.
        .frame(width: 360, height: 360, alignment: .topLeading)
        .padding(20)
        .interactiveDismissDisabled(isSaving)
            .onAppear { searchFocused = true }
            .task(id: "\(browseGenres):\(query)") {
                results = []; selection = nil; error = nil
                let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
                guard browseGenres || !search.isEmpty else { isSearching = false; return }
                isSearching = true
                do {
                    try await Task.sleep(for: .milliseconds(300))
                    let matches: [PandoraStationSearchResult]
                    if browseGenres {
                        let categories: [PandoraGenreCategory]
                        if let genreCache { categories = genreCache }
                        else {
                            categories = try await player.genreStations()
                            try Task.checkCancellation()
                            genreCache = categories
                        }
                        matches = PandoraGenreCategory.search(categories, query: search)
                    } else { matches = try await player.searchStationSeeds(search) }
                    try Task.checkCancellation()
                    results = matches; isSearching = false
                } catch is CancellationError {
                } catch {
                    guard !Task.isCancelled else { return }
                    self.error = error.localizedDescription; isSearching = false
                }
            }
    }
    private func applySelection() {
        guard let selection, let result = results.first(where: { $0.id == selection }), !isSaving else { return }
        isSaving = true; error = nil
        Task {
            defer { isSaving = false }
            do {
                try await onSelect(result)
                dismiss()
            } catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
    }
}

private struct EditStationSheet: View {
    @EnvironmentObject private var player: PlayerModel
    @Environment(\.dismiss) private var dismiss
    let station: PandoraStation
    @State private var name = ""
    @State private var details: PandoraStationDetails?
    @State private var isBusy = false
    @State private var error: String?
    @State private var retry = 0
    @State private var showsSeedSearch = false
    @State private var removing: Removal?
    @State private var tab = EditorTab.variety
    @FocusState private var nameFocused: Bool
    private enum EditorTab { case variety, thumbsUp, thumbsDown }
    private enum Removal {
        case seed(PandoraStationSeed)
        case feedback(PandoraStationFeedback, positive: Bool)
        var name: String {
            switch self { case .seed(let seed): seed.name; case .feedback(let rating, _): rating.songName }
        }
        var description: String {
            switch self {
            case .seed: "This removes the artist or song seed from this station in your Pandora account."
            case .feedback(_, let positive): "This clears the thumbs-\(positive ? "up" : "down") rating for this song on this station."
            }
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Edit Station").font(.headline)
            HStack(spacing: 12) {
                AsyncImage(url: details?.station.artworkURL ?? station.artworkURL) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { Image(systemName: "radio").font(.title).frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(.secondary) }
                }.frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 6)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        TextField("Station name", text: $name).textFieldStyle(.roundedBorder).focused($nameFocused)
                            .onSubmit { saveName() }
                            .disabled(isBusy || details?.station.allowsRename != true)
                        Button("Save Name") { saveName() }
                            .disabled(isBusy || details?.station.allowsRename != true || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name == details?.station.stationName)
                    }
                    if let details {
                        if let date = details.station.addedAt { Text("Created \(date.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary) }
                        if !details.genres.isEmpty { Text(details.genres.joined(separator: ", ")).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                        if !details.station.allowsRename { Text("Pandora does not allow renaming this station.").font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
            if let details {
                VStack(spacing: 8) {
                    Picker("Station details", selection: $tab) {
                        Text("Variety (\(details.seeds.count))").tag(EditorTab.variety)
                        Text("Thumbs Up (\(details.thumbsUp.count))").tag(EditorTab.thumbsUp)
                        Text("Thumbs Down (\(details.thumbsDown.count))").tag(EditorTab.thumbsDown)
                    }.pickerStyle(.segmented).labelsHidden()
                    Group {
                        switch tab {
                        case .variety: variety(details)
                        case .thumbsUp: feedback(details.thumbsUp, positive: true)
                        case .thumbsDown: feedback(details.thumbsDown, positive: false)
                        }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                VStack(spacing: 10) {
                    if isBusy { ProgressView("Loading station…") }
                    else { Button("Try Again") { retry += 1 } }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let error { Text(error).font(.callout).foregroundStyle(.red).textSelection(.enabled) }
            HStack {
                if isBusy && details != nil { ProgressView().controlSize(.small) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).disabled(isBusy)
            }
        }.padding(20).frame(width: 560, height: 500)
            .interactiveDismissDisabled(isBusy || showsSeedSearch)
            .task(id: retry) { await load() }
            .sheet(isPresented: $showsSeedSearch) {
                StationSeedSearchSheet(title: "Add Variety", actionTitle: "Add Seed", prompt: "Search for an artist or song to add variety.") { result in
                    let seed = try await player.addStationSeed(token: station.id, musicToken: result.musicToken)
                    details?.seeds.removeAll { $0.id == seed.id }
                    details?.seeds.append(seed)
                }.environmentObject(player)
            }
            .confirmationDialog("Remove “\(removing?.name ?? "item")”?",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                titleVisibility: .visible, presenting: removing) { item in
                    Button("Remove", role: .destructive) { remove(item) }
                    Button("Cancel", role: .cancel) {}
                } message: { item in Text(item.description) }
    }
    private func variety(_ details: PandoraStationDetails) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            List {
                Section("Artists") {
                    ForEach(details.seeds.filter { $0.kind == .artist }) { seed in seedRow(seed, details: details) }
                }
                Section("Songs") {
                    ForEach(details.seeds.filter { $0.kind == .song }) { seed in seedRow(seed, details: details) }
                }
            }.listStyle(.inset)
            HStack {
                Button("Add Artist or Song", systemImage: "plus") { showsSeedSearch = true }
                    .disabled(isBusy || !details.station.allowsAddMusic)
                if !details.station.allowsAddMusic { Text("Pandora does not allow changing this station's variety.").font(.caption).foregroundStyle(.secondary) }
            }
        }.padding(10)
    }
    private func seedRow(_ seed: PandoraStationSeed, details: PandoraStationDetails) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(seed.name).lineLimit(1)
                if seed.kind == .song { Text(seed.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer()
            Button("Remove Seed", systemImage: "trash") { removing = .seed(seed) }
                .labelStyle(.iconOnly).buttonStyle(.borderless)
                .disabled(isBusy || !details.station.allowsAddMusic || details.seeds.count <= 1)
                .help(details.seeds.count <= 1 ? "Keep at least one artist or song seed" : "Remove seed")
        }
    }
    private func feedback(_ ratings: [PandoraStationFeedback], positive: Bool) -> some View {
        List {
            if ratings.isEmpty { Text("No thumbs-\(positive ? "up" : "down") ratings.").foregroundStyle(.secondary) }
            ForEach(ratings) { rating in
                HStack {
                    VStack(alignment: .leading) {
                        Text(rating.songName).lineLimit(1)
                        Text(rating.artistName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Button("Remove Rating", systemImage: "trash") { removing = .feedback(rating, positive: positive) }
                        .labelStyle(.iconOnly).buttonStyle(.borderless).disabled(isBusy).help("Remove rating")
                }
            }
        }.listStyle(.inset).padding(10)
    }
    private func load() async {
        isBusy = true; error = nil
        defer { isBusy = false }
        do {
            let loaded = try await player.stationDetails(token: station.id)
            try Task.checkCancellation()
            details = loaded; name = loaded.station.stationName; nameFocused = loaded.station.allowsRename
        } catch is CancellationError {} catch { self.error = error.localizedDescription }
    }
    private func perform(_ operation: @escaping @MainActor () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true; error = nil
        Task {
            defer { isBusy = false }
            do { try await operation() }
            catch is CancellationError {} catch { self.error = error.localizedDescription }
        }
    }
    private func saveName() {
        let savedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        perform {
            try await player.renameStation(token: station.id, name: savedName)
            if let current = details?.station { details?.station = current.renamed(to: savedName) }
            name = savedName
        }
    }
    private func remove(_ item: Removal) {
        perform {
            switch item {
            case .seed(let seed):
                guard let details, details.seeds.count > 1 else { throw PandoraError.invalidInput("Keep at least one artist or song seed.") }
                try await player.removeStationSeed(token: station.id, id: seed.id)
                self.details?.seeds.removeAll { $0.id == seed.id }
            case .feedback(let rating, let positive):
                try await player.removeStationFeedback(token: station.id, id: rating.id)
                if positive { details?.thumbsUp.removeAll { $0.id == rating.id } }
                else { details?.thumbsDown.removeAll { $0.id == rating.id } }
            }
        }
    }
}

struct StationsPanelView: View {
    @EnvironmentObject private var player: PlayerModel
    @EnvironmentObject private var panels: PandoraPanels
    @AppStorage("stationOrder") private var order = StationOrder.recentlyPlayed
    @State private var selectedStationToken: String?
    @State private var showsAddStation = false
    @State private var editingStation: PandoraStation?
    @State private var removingStation: PandoraStation?
    @State private var isRemovingStation = false
    @State private var stationError: String?
    private var selectedStation: PandoraStation? { player.stations.first { $0.id == selectedStationToken } }
    private var stations: [PandoraStation] {
        order.sorted(player.stations.filter { panels.search.isEmpty || $0.stationName.localizedCaseInsensitiveContains(panels.search) })
    }
    private var status: String {
        if player.isLoading { return "Loading music…" }
        if player.isRefreshingStations { return "Refreshing stations…" }
        if order == .recentlyPlayed {
            if player.historyStatus == .loading { return "Loading recent history…" }
            if player.historyStatus == .unavailable { return "Recent history unavailable" }
        }
        return "\(stations.count) of \(player.stations.count) stations"
    }
    private func playStation(_ token: String) {
        if token == player.stationToken { player.play() }
        else { player.selectStation(token: token) }
    }
    private var compactStationSelection: Binding<String?> {
        Binding(get: {
            guard let token = player.stationToken, player.stations.contains(where: { $0.stationToken == token }) else { return nil }
            return token
        }, set: { token in
            if let token { playStation(token) }
        })
    }
    var body: some View {
        Group {
            if panels.compact.contains(.stations) {
                HStack(spacing: 8) {
                    PanelWindowButtons(panel: .stations).fixedSize()
                    Picker("Station", selection: compactStationSelection) {
                        if compactStationSelection.wrappedValue == nil { Text("Choose a station").tag(nil as String?) }
                        ForEach(order.sorted(player.stations)) { station in
                            Text(station.stationName).tag(station.stationToken as String?)
                        }
                    }.pickerStyle(.menu).labelsHidden().controlSize(.small)
                        .frame(maxWidth: .infinity).disabled(!player.connected || player.stations.isEmpty)
                        .help("Change station").accessibilityLabel("Change station")
                    PanelDragHandle(panels: panels, panel: .stations, caption: "Stations window header", showsCaption: false)
                        .frame(width: 14, height: 28)
                    PanelOptionsMenu(panel: .stations)
                }.font(.system(size: 11)).padding(.horizontal, 10).frame(height: 36)
                    .background(PanelBackgroundDrag(panels: panels, panel: .stations))
            } else { expanded }
        }
        .onAppear { selectedStationToken = player.stationToken }
        .onChange(of: player.stationToken) { _, token in selectedStationToken = token }
        .onChange(of: player.stations.map(\.stationToken)) { _, tokens in
            if let selectedStationToken, !tokens.contains(selectedStationToken) { self.selectedStationToken = nil }
        }
        .onChange(of: player.connected) { _, connected in
            if !connected { showsAddStation = false; editingStation = nil; removingStation = nil; stationError = nil }
        }
        .sheet(isPresented: $showsAddStation) {
            StationSeedSearchSheet(title: "Add Station", actionTitle: "Add Station", prompt: "Search for an artist or song to start a station.", allowsGenres: true) { result in
                let station = try await player.createStation(musicToken: result.musicToken)
                panels.search = ""
                selectedStationToken = station.id
                playStation(station.id)
            }.environmentObject(player)
        }
        .sheet(item: $editingStation) { station in
            EditStationSheet(station: station).environmentObject(player)
        }
        .confirmationDialog("Remove “\(removingStation?.stationName ?? "station")”?",
            isPresented: Binding(get: { removingStation != nil }, set: { if !$0 { removingStation = nil } }),
            titleVisibility: .visible, presenting: removingStation) { station in
                Button("Remove Station", role: .destructive) {
                    isRemovingStation = true
                    Task {
                        defer { isRemovingStation = false }
                        do { try await player.deleteStation(token: station.id) }
                        catch is CancellationError {} catch { if player.connected { stationError = error.localizedDescription } }
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("This removes the station from your Pandora account.") }
        .alert("Station action failed", isPresented: Binding(get: { stationError != nil }, set: { if !$0 { stationError = nil } })) {
            Button("OK") { stationError = nil }
        } message: { Text(stationError ?? "") }
    }
    private var expanded: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                PanelWindowButtons(panel: .stations).fixedSize()
                PanelDragHandle(panels: panels, panel: .stations, caption: "Stations window header", showsCaption: false)
                    .frame(maxWidth: .infinity).frame(height: 28)
                PanelOptionsMenu(panel: .stations)
            }.padding(.horizontal, 10).frame(height: 36)
                .overlay { ExpandedPanelTitle(title: order.title) }
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Find a station", text: $panels.search).textFieldStyle(.plain)
                        .accessibilityLabel("Find a station")
                        .onExitCommand { panels.search = "" }
                    if !panels.search.isEmpty {
                        Button { panels.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
                    }
                }.padding(9).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                if stations.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: panels.search.isEmpty ? "radio" : "magnifyingglass").font(.largeTitle).foregroundStyle(.secondary)
                        Text(panels.search.isEmpty ? "Your stations live here" : "No matching stations").font(.headline)
                        Text(panels.search.isEmpty ? "Create a station on Pandora, then refresh your list." : "Try another name or clear your search.")
                            .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        if panels.search.isEmpty {
                            Link("Open Pandora", destination: URL(string: "https://www.pandora.com")!)
                        } else { Button("Clear Search") { panels.search = "" } }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(stations, selection: $selectedStationToken) { station in
                        HStack(spacing: 10) {
                            AsyncImage(url: station.artworkURL) { phase in
                                if let image = phase.image { image.resizable().scaledToFill() }
                                else {
                                    Image(systemName: "radio").font(.system(size: 15)).foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .background(Color.primary.opacity(0.06))
                                }
                            }.frame(width: 42, height: 42)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                .accessibilityHidden(true)
                            Text(station.stationName).font(.system(size: 13, weight: player.stationToken == station.stationToken ? .semibold : .regular))
                                .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                            if player.stationToken == station.stationToken {
                                Image(systemName: "speaker.wave.2.fill").font(.system(size: 12))
                                    .foregroundStyle(selectedStationToken == station.id ? Color.primary : MercuryTheme.accent).accessibilityLabel("Current station")
                            }
                        }.padding(.vertical, 1).tag(station.stationToken).listRowSeparator(.hidden)
                    }.listStyle(.plain).scrollContentBackground(.hidden)
                        .contextMenu(forSelectionType: String.self) { tokens in
                            if let token = tokens.first, tokens.count == 1,
                               let url = PandoraClient.pandoraURL("https://www.pandora.com/station/play/" + token) {
                                Link("Open Station on Pandora", destination: url)
                            }
                        } primaryAction: { tokens in
                            guard let token = tokens.first else { return }
                            playStation(token)
                        }
                        .accessibilityLabel("Pandora stations")
                }
                HStack(spacing: 6) {
                    HStack(spacing: 0) {
                        Button { showsAddStation = true } label: {
                            Image(systemName: "plus").frame(width: 28, height: 30).contentShape(Rectangle())
                        }.accessibilityLabel("Add Station")
                            .disabled(!player.connected || isRemovingStation)
                            .help("Add a station")
                        Button { removingStation = selectedStation } label: {
                            Image(systemName: "minus").frame(width: 28, height: 30).contentShape(Rectangle())
                        }.accessibilityLabel("Remove Station")
                            .disabled(!player.connected || selectedStation == nil || selectedStation?.isQuickMix == true || isRemovingStation)
                            .help("Remove selected station")
                        Button { editingStation = selectedStation } label: {
                            Image(systemName: "pencil").frame(width: 28, height: 30).contentShape(Rectangle())
                        }.accessibilityLabel("Edit Station")
                            .disabled(!player.connected || selectedStation == nil || selectedStation?.isQuickMix == true || isRemovingStation)
                            .help("Edit selected station")
                    }
                    if isRemovingStation { ProgressView().controlSize(.mini) }
                    if player.isLoading || player.isRefreshingStations || (order == .recentlyPlayed && player.historyStatus == .loading) { ProgressView().controlSize(.mini) }
                    Text(status)
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    Button("Refresh Stations", systemImage: "arrow.clockwise", action: player.refreshStations)
                        .labelStyle(.iconOnly).buttonStyle(.plain).frame(width: 20, height: 18)
                        .disabled(!player.connected || player.isRefreshingStations || isRemovingStation)
                        .help("Refresh stations")
                    StationPanelMenuButton(kind: .sort).fixedSize()
                }.labelStyle(.iconOnly).buttonStyle(.plain).frame(height: 30)
            }.padding(.horizontal, 16).padding(.bottom, 16)
        }.background(PanelBackgroundDrag(panels: panels, panel: .stations))
    }
}
