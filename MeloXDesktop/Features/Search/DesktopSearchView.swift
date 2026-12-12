import AppKit
import Observation
import SwiftUI

@MainActor
@Observable
private final class DesktopSearchStore {
    var query = ""
    var submitted = ""
    var history = UserDefaults.standard.stringArray(forKey: "desktopSearchHistory") ?? []
    var kind: SearchKind = .songs
    var source: DesktopSearchSource = .catalog
    var showsOverview = true
    var overviewArtists: [Artist] = []
    var overviewAlbums: [Album] = []
    private(set) var payload: SearchPayload?
    private(set) var suggestions: [String] = []
    private(set) var isSearching = false
    private(set) var errorMessage: String?

    @ObservationIgnored
    private var activeSearchID: UUID?

    @ObservationIgnored
    private var resultCache = SearchResultCache()

    func submit(_ text: String) {
        let keyword = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return }
        kind = .songs
        showsOverview = true
        query = keyword
        submitted = keyword
        history = Array(([keyword] + history.filter { $0 != keyword }).prefix(20))
        UserDefaults.standard.set(history, forKey: "desktopSearchHistory")
    }

    func search(using model: DesktopAppModel) async {
        let keyword = submitted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            activeSearchID = nil
            resultCache.clear()
            isSearching = false
            payload = nil
            errorMessage = nil
            return
        }

        let requestedKind = kind
        let requestedSource = source
        let order = MusicSourceLibrary.shared.searchOrder
        if requestedSource == .catalog,
           let cached = resultCache.value(for: keyword, kind: requestedKind, order: order) {
            activeSearchID = nil
            payload = cached
            errorMessage = nil
            isSearching = false
            return
        }

        let searchID = UUID()
        activeSearchID = searchID
        isSearching = true
        errorMessage = nil
        defer {
            if activeSearchID == searchID {
                isSearching = false
            }
        }

        do {
            payload = nil
            try Task.checkCancellation()
            guard activeSearchID == searchID else { return }
            let loadedPayload: SearchPayload
            if requestedSource == .catalog {
                loadedPayload = try await MusicSourceLibrary.shared.catalogSearch(
                    keyword, kind: requestedKind, limit: 60, order: order, api: model.api
                ) { songs in
                    guard !Task.isCancelled, self.activeSearchID == searchID else { return }
                    self.payload = SearchPayload(songs: songs, albums: nil, artists: nil, playlists: nil, podcasts: nil)
                }
            } else {
                loadedPayload = libraryPayload(
                    matching: keyword,
                    model: model
                )
            }
            try Task.checkCancellation()
            guard activeSearchID == searchID else { return }
            if requestedSource == .catalog {
                resultCache.insert(loadedPayload, for: keyword, kind: requestedKind, order: order)
            }
            payload = loadedPayload
        } catch is CancellationError {
            return
        } catch {
            guard activeSearchID == searchID else { return }
            errorMessage = error.localizedDescription
        }
    }

    func loadOverview(using model: DesktopAppModel) async {
        overviewArtists = []
        overviewAlbums = []
        let keyword = submitted
        guard !keyword.isEmpty, showsOverview else { return }
        if source == .library {
            let data = libraryPayload(matching: keyword, model: model)
            overviewArtists = data.artists ?? []
            overviewAlbums = data.albums ?? []
        } else {
            let order = MusicSourceLibrary.shared.searchOrder
            async let artists = try? MusicSourceLibrary.shared.catalogSearch(keyword, kind: .artists, limit: 12, order: order, api: model.api)
            async let albums = try? MusicSourceLibrary.shared.catalogSearch(keyword, kind: .albums, limit: 12, order: order, api: model.api)
            let values = await (artists, albums)
            guard !Task.isCancelled, submitted == keyword, source == .catalog else { return }
            overviewArtists = values.0?.artists ?? []
            overviewAlbums = values.1?.albums ?? []
        }
    }

    func loadSuggestions(using model: DesktopAppModel) async {
        suggestions = []
        let keywords = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard model.settings.searchSuggestionsEnabled,
              source == .catalog, !keywords.isEmpty else { return }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let loaded = try await model.api.searchSuggestions(keywords)
            try Task.checkCancellation()
            suggestions = loaded
        } catch {
            return
        }
    }

    private func libraryPayload(
        matching keyword: String,
        model: DesktopAppModel
    ) -> SearchPayload {
        let library = model.library
        let songs = unique(
            library.favoriteSongs
                + (model.settings.isContentFeatureEnabled(
                    .listeningHistory
                ) ? library.recentSongs : []),
            by: \.id
        )
        let matchingSongs = songs.filter {
            matches(
                keyword,
                values: [$0.name, $0.artistText, $0.album?.name]
            )
        }
        let albums = unique(
            library.favoriteAlbums + songs.compactMap(\.album),
            by: \.id
        ).filter {
            matches(keyword, values: [$0.name, $0.artistText])
        }
        let artists = unique(
            library.favoriteArtists + songs.flatMap(\.artists),
            by: \.id
        ).filter {
            matches(keyword, values: [$0.name] + $0.aliases)
        }
        let playlists = library.favoritePlaylists.filter {
            matches(keyword, values: [$0.name, $0.creator?.nickname])
        }
        let podcasts = model.settings.isContentFeatureEnabled(.podcasts)
            ? library.subscribedPodcasts.filter {
                matches(keyword, values: [$0.name, $0.subtitle])
            }
            : []

        return SearchPayload(
            songs: matchingSongs,
            albums: albums,
            artists: artists,
            playlists: playlists,
            podcasts: podcasts
        )
    }

    private func matches(
        _ keyword: String,
        values: [String?]
    ) -> Bool {
        values.compactMap { $0 }.contains {
            $0.localizedCaseInsensitiveContains(keyword)
        }
    }

    private func unique<Element, ID: Hashable>(
        _ values: [Element],
        by keyPath: KeyPath<Element, ID>
    ) -> [Element] {
        var seen = Set<ID>()
        return values.filter { seen.insert($0[keyPath: keyPath]).inserted }
    }
}

private enum DesktopSearchSource: Hashable {
    case catalog
    case library
}

struct DesktopSearchView: View {
    @Environment(DesktopAppModel.self) private var model
    @State private var store = DesktopSearchStore()

    @State private var focusRequest = 0
    @State private var contentWidth: CGFloat = 772

    private var resultColumnCount: Int { contentWidth >= 1000 ? 4 : contentWidth >= 640 ? 3 : 2 }

    private let columns = [
        GridItem(.adaptive(minimum: 150, maximum: 210), spacing: 20)
    ]

    var body: some View {
        @Bindable var store = store

        VStack(spacing: 0) {
            ScrollView {
                Group {
                    if store.submitted.isEmpty {
                        discovery
                    } else if let error = store.errorMessage {
                        ContentUnavailableView(
                            "ui.desktop.search.failed",
                            systemImage: "exclamationmark.magnifyingglass",
                            description: Text(error)
                        )
                        .frame(maxWidth: .infinity, minHeight: 320)
                    } else if let payload = store.payload {
                        if store.showsOverview { overview(payload) }
                        else { results(payload) }
                    } else if store.isSearching {
                        Color.clear
                            .frame(maxWidth: .infinity, minHeight: 320)
                    } else {
                        ContentUnavailableView(
                            "ui.desktop.search.empty.title",
                            systemImage: "magnifyingglass",
                            description: Text("ui.desktop.search.empty.message")
                        )
                        .frame(maxWidth: .infinity, minHeight: 320)
                    }
                }
                .padding(.horizontal, 34)
                .padding(.vertical, 12)
            }
            .modifier(SearchScrollEdge(submitted: !store.submitted.isEmpty))
        }
        .task { await model.home.load() }
        .desktopLoadingStatus(
            L10n.string("ui.desktop.search.searching"),
            isPresented: store.isSearching
        )
        .animation(.smooth(duration: 0.22), value: store.query.isEmpty)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { contentWidth = $0 }
        .onAppear { focusRequest += 1 }
        .onChange(of: model.ui.searchFocusRequest) { focusRequest += 1 }
        .onChange(of: store.query) { _, value in
            if value != store.submitted { store.submitted = "" }
        }
        .navigationTitle("")
        .toolbar {
            ToolbarItem(placement: .principal) {
                DesktopCatalogSearchField(text: $store.query, focusRequest: focusRequest,
                                          submit: { store.submit($0) })
                    .frame(width: min(500, max(220, contentWidth * 0.42)))
                    .accessibilityLabel("ui.search.prompt")
            }
            ToolbarItem(placement: .primaryAction) {
                Picker("ui.desktop.search.type", selection: $store.source) {
                    Text("ui.desktop.search.catalog").tag(DesktopSearchSource.catalog)
                    Text("ui.desktop.sidebar.library").tag(DesktopSearchSource.library)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            if !store.submitted.isEmpty {
                ToolbarItem {
                    Menu {
                        Button("ui.desktop.search.top_results") { store.kind = .songs; store.showsOverview = true }
                        ForEach(availableSearchKinds) { kind in Button(kind.title) { select(kind) } }
                    } label: { Label("ui.desktop.search.type", systemImage: "line.3.horizontal.decrease") }
                }
            }
        }
        .task(id: [store.submitted, String(describing: store.source), String(store.showsOverview)] + MusicSourceLibrary.shared.searchOrder.ids) {
            await store.loadOverview(using: model)
        }
        .task(id: "\(model.settings.searchSuggestionsEnabled):\(store.source):\(store.query)") {
            await store.loadSuggestions(using: model)
        }
        .task(id: searchRequestID) {
            await store.search(using: model)
        }
        .onChange(
            of: model.settings.isContentFeatureEnabled(.podcasts)
        ) { _, podcastsEnabled in
            if !podcastsEnabled, store.kind == .podcasts {
                store.kind = .songs
            }
        }
    }

    private var discovery: some View {
        VStack(alignment: .leading, spacing: 18) {
            if !store.query.isEmpty && !store.suggestions.isEmpty {
                ForEach(store.suggestions, id: \.self) { term in
                    Button(term) { store.submit(term) }.buttonStyle(.link)
                }
            } else {
                if !store.history.isEmpty {
                    HStack {
                        Text("ui.search.recent").font(.headline)
                        Spacer()
                        Button("ui.common.clear") {
                            store.history = []
                            UserDefaults.standard.removeObject(forKey: "desktopSearchHistory")
                        }
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 16) {
                            ForEach(store.history, id: \.self) { term in
                                resultButton(title: term, subtitle: "", image: nil, symbol: "clock", circular: true) {
                                    store.submit(term)
                                }.frame(width: 214)
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                Text("ui.search.browse_categories").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: contentWidth >= 1000 ? 5 : 4), alignment: .leading, spacing: 16) {
                    ForEach(SearchMusicCategory.all.filter { $0.requiredContentFeature.map(model.settings.isContentFeatureEnabled) ?? true }) { item in
                        DesktopSearchCategoryTile(item: item) {
                            model.ui.navigate(to: item.requiredContentFeature == .podcasts ? .section(.radio) : .playlistCategory(item.requestName))
                        }
                    }
                }
                if !model.home.recommendedPlaylists.isEmpty {
                    Text("ui.search.popular_recommendations").font(.title2.bold())
                    playlistGrid(Array(model.home.recommendedPlaylists.prefix(8)))
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func select(_ kind: SearchKind) {
        store.showsOverview = false
        store.kind = kind
    }

    @ViewBuilder private func overview(_ payload: SearchPayload) -> some View {
        let songs = payload.songs ?? []
        let artists = store.overviewArtists
        let albums = store.overviewAlbums
        if songs.isEmpty && albums.isEmpty && artists.isEmpty {
            emptyResults
        } else {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 10) {
                    sectionLink(L10n.string("ui.desktop.search.top_results"), kind: .songs)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: resultColumnCount), spacing: 14) {
                        if let artist = artists.first {
                            resultButton(title: artist.name, subtitle: L10n.string("ui.common.artist"), image: artist.artworkURL, circular: true) {
                                model.ui.navigate(to: .artist(artist.id))
                            }
                        }
                        ForEach(songs.prefix(2 * resultColumnCount - (artists.isEmpty ? 0 : 1))) { song in
                            resultButton(title: song.name, subtitle: song.artistText, image: song.album?.artworkURL) {
                                Task { await model.player.play(song, in: songs) }
                            }.contextMenu {
                                Button("ui.song.view_information") { model.ui.navigate(to: .song(song.id)) }
                                Button("ui.player.play_next") { Task { await model.player.playNext(song) } }
                            }
                        }
                    }
                }
                if !artists.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionLink(SearchKind.artists.title, kind: .artists)
                        ScrollView(.horizontal) {
                            LazyHStack(alignment: .top, spacing: 16) {
                                ForEach(artists) { artist in
                                    DesktopMediaCard(title: artist.name, linksTitle: true, artworkURL: artist.artworkURL, isCircular: true,
                                                     action: { model.ui.navigate(to: .artist(artist.id)) }).frame(width: min(164, max(120, (contentWidth - 68) / 5.5)))
                                }
                            }
                        }.scrollIndicators(.hidden)
                    }
                }
                if !albums.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        sectionLink(SearchKind.albums.title, kind: .albums)
                        ScrollView(.horizontal) {
                            LazyHStack(alignment: .top, spacing: 16) {
                                ForEach(albums) { album in
                                    DesktopMediaCard(title: album.name, creditArtists: album.artists, artworkURL: album.artworkURL,
                                                     action: { model.ui.navigate(to: .album(album.id)) }).frame(width: 146)
                                }
                            }
                        }.scrollIndicators(.hidden)
                    }
                }
                if !songs.isEmpty {
                    sectionLink(SearchKind.songs.title, kind: .songs)
                    ForEach(Array(songs.prefix(6).enumerated()), id: \.element.id) { index, song in
                        DesktopTrackRow(song: song, index: index, songs: songs, showsArtwork: true)
                    }
                }
            }
        }
    }

    private func sectionLink(_ title: String, kind: SearchKind) -> some View {
        Button { select(kind) } label: {
            HStack(spacing: 4) {
                Text(title).font(.headline)
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
            }
        }.buttonStyle(.plain)
    }

    private func resultButton(title: String, subtitle: String, image: URL?, symbol: String = "music.note",
                              circular: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let image {
                    DesktopArtworkView(url: image, cornerRadius: circular ? 22 : 4).frame(width: 42, height: 42)
                } else {
                    Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).frame(width: 42, height: 42)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).lineLimit(1)
                    if !subtitle.isEmpty { Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.tertiary)
            }.padding(8).frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        }
        .buttonStyle(.bordered)
        .tint(.secondary)
        .foregroundStyle(.primary)
        .buttonBorderShape(.roundedRectangle(radius: 8))
    }

    private var availableSearchKinds: [SearchKind] {
        SearchKind.allCases.filter {
            $0 != .podcasts
                || model.settings.isContentFeatureEnabled(.podcasts)
        }
    }

    private var searchRequestID: [String] {
        [String(describing: store.source), String(store.kind.rawValue), store.submitted] + MusicSourceLibrary.shared.searchOrder.ids
    }

    @ViewBuilder
    private func results(_ payload: SearchPayload) -> some View {
        switch store.kind {
        case .songs:
            let songs = payload.songs ?? []
            if songs.isEmpty {
                emptyResults
            } else {
                LazyVStack(spacing: 2) {
                    ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                        DesktopTrackRow(song: song, index: index, songs: songs, showsArtwork: true)
                    }
                }
            }
        case .albums:
            mediaGrid(payload.albums ?? [])
        case .artists:
            artistGrid(payload.artists ?? [])
        case .playlists:
            playlistGrid(payload.playlists ?? [])
        case .podcasts:
            podcastGrid(payload.podcasts ?? [])
        }
    }

    private var emptyResults: some View {
        ContentUnavailableView.search(text: store.query)
            .frame(maxWidth: .infinity, minHeight: 300)
    }

    @ViewBuilder
    private func mediaGrid(_ albums: [Album]) -> some View {
        if albums.isEmpty {
            emptyResults
        } else {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(albums) { album in
                    DesktopMediaCard(
                        title: album.name,
                        creditArtists: album.artists,
                        artworkURL: album.artworkURL,
                        action: { model.ui.navigate(to: .album(album.id)) },
                        playAction: { play(album) }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func artistGrid(_ artists: [Artist]) -> some View {
        if artists.isEmpty {
            emptyResults
        } else {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(artists) { artist in
                    DesktopMediaCard(
                        title: artist.name,
                        subtitle: artist.aliases.first,
                        linksTitle: true,
                        artworkURL: artist.artworkURL,
                        isCircular: true,
                        action: { model.ui.navigate(to: .artist(artist.id)) }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func playlistGrid(_ playlists: [Playlist]) -> some View {
        if playlists.isEmpty {
            emptyResults
        } else {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(playlists) { playlist in
                    DesktopMediaCard(
                        title: playlist.name,
                        subtitle: playlist.creator?.nickname,
                        artworkURL: playlist.artworkURL,
                        playCount: playlist.playCount,
                        showsPlayCount: model.settings.showPlayCount,
                        action: { model.ui.navigate(to: .playlist(playlist.id)) },
                        playAction: { play(playlist) }
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func podcastGrid(_ podcasts: [Podcast]) -> some View {
        if podcasts.isEmpty {
            emptyResults
        } else {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(podcasts) { podcast in
                    DesktopMediaCard(
                        title: podcast.name,
                        subtitle: podcast.subtitle,
                        artworkURL: podcast.artworkURL,
                        action: { model.ui.navigate(to: .podcast(podcast.id)) }
                    )
                }
            }
        }
    }

    private func play(_ album: Album) {
        Task {
            guard let detail = try? await model.api.album(id: album.id) else { return }
            model.library.recordCollectionPlayback(.album(album))
            await model.player.playAlbum(detail.1, id: album.id)
        }
    }

    private func play(_ playlist: Playlist) {
        Task {
            guard let detail = try? await model.api.playlist(
                id: playlist.id,
                trackLimit: nil
            ) else { return }
            model.library.recordCollectionPlayback(.playlist(detail))
            await model.player.playAll(detail.tracks, sourceID: playlist.id)
        }
    }
}


private struct SearchScrollEdge: ViewModifier {
    let submitted: Bool

    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 26, *), submitted {
            content.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            content
        }
    }
}

/// The catalog field stays centered in the window toolbar. NSSearchField owns
/// the search icon, cancel button, focus ring and keyboard editing behavior.
private struct DesktopCatalogSearchField: NSViewRepresentable {
    @Binding var text: String
    let focusRequest: Int
    let submit: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = L10n.string("ui.search.prompt")
        field.setAccessibilityLabel(L10n.string("ui.search.prompt"))
        field.delegate = context.coordinator
        field.target = context.coordinator
        field.action = #selector(Coordinator.submitSearch(_:))
        field.sendsWholeSearchString = true
        field.controlSize = .large
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        if field.stringValue != text { field.stringValue = text }
        if coordinator.lastFocusRequest != focusRequest {
            coordinator.lastFocusRequest = focusRequest
            DispatchQueue.main.async { [weak field] in
                guard let field, let window = field.window else { return }
                window.makeFirstResponder(field)
            }
        }
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        var parent: DesktopCatalogSearchField
        var lastFocusRequest: Int?
        init(_ parent: DesktopCatalogSearchField) { self.parent = parent }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            parent.text = field.stringValue
        }

        @objc func submitSearch(_ sender: NSSearchField) {
            parent.text = sender.stringValue
            if !sender.stringValue.isEmpty { parent.submit(sender.stringValue) }
        }
    }
}

private struct DesktopSearchCategoryTile: View {
    @Environment(DesktopAppModel.self) private var model
    let item: SearchMusicCategory
    let action: () -> Void
    @State private var artwork: URL?

    var body: some View {
        Button(action: action) {
            Color.clear.aspectRatio(1.78, contentMode: .fit)
                .background {
                    ZStack {
                        item.colors.first
                        if let artwork {
                            DesktopArtworkView(url: artwork, cornerRadius: 0)
                                .saturation(0.25).blendMode(.multiply)
                        }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    Text(item.localizedName).font(.headline).foregroundStyle(.white)
                        .padding(10).shadow(radius: 2)
                }
                .clipShape(.rect(cornerRadius: 8))
        }.buttonStyle(.plain)
        .task(id: item.id) {
            guard artwork == nil else { return }
            if item.requiredContentFeature == .podcasts {
                artwork = model.home.featuredPodcasts.first?.artworkURL ?? model.library.subscribedPodcasts.first?.artworkURL
            } else {
                let playlists = try? await model.api.playlists(category: item.requestName, limit: 1)
                if !Task.isCancelled { artwork = playlists?.first?.artworkURL }
            }
        }
    }
}
