import SwiftUI
import UniformTypeIdentifiers

struct DesktopLibraryView: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let section: DesktopSection

    @State private var showsCreation = false
    @State private var showsOrder = false
    @State private var pendingDeletion: Playlist?
    @State private var isDeletingPlaylist = false
    @State private var deletionError: String?

    @State private var showsImporter = false
    @State private var isPreparingPlayback = false
    @State private var playbackErrorMessage: String?
    @State private var trackLocator = DesktopCollectionTrackLocator()
    @State private var songToLocate: Int?
    @State private var locateErrorMessage: String?
    private enum Sort: String { case added, name, artist }
    @AppStorage("desktop.library.songs.sort") private var songSort = Sort.added
    @AppStorage("desktop.library.downloads.sort") private var downloadSort = Sort.added
    @AppStorage("desktop.library.cloud.sort") private var cloudSort = Sort.added
    @State private var pendingCloudDeletion: CloudSong?
    private enum Filter { case all, favorites, downloaded }
    private enum Ownership { case all, owned, saved }
    @State private var filter: Filter = .all
    @State private var ownership: Ownership = .all
    @State private var favoriteSearchText = ""

    @State private var viewportWidth: CGFloat = 772
    @State private var selectedArtistID: Int?
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 16), count: viewportWidth >= 1000 ? 5 : viewportWidth >= 640 ? 4 : 3)
    }

    var body: some View {
        ScrollViewReader { proxy in
            Group {
                if section == .songs {
                    songsTable
                } else if section == .artists {
                    artistBrowser
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 18) {
                            content
                        }
                        .padding(.horizontal, 34)
                        .padding(.vertical, 20)
                    }
                }
            }
            .task(id: songToLocate) {
                if let songToLocate { await locateSong(songToLocate) }
            }
            .task(id: trackLocator.request) {
                await trackLocator.scroll(using: proxy, reduceMotion: reduceMotion)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { viewportWidth = $0 }
        .onChange(of: section) {
            songToLocate = nil
            trackLocator.reset()
            favoriteSearchText = ""
        }
        .searchable(text: $favoriteSearchText, placement: .toolbar, prompt: "ui.library.search.prompt")
        .toolbar {
            if !model.ui.isNowPlayingPresented {
                ToolbarItem {
                    Menu {
                        libraryOptions
                        headerActions
                        if section == .songs {
                            Button("ui.collection.locate_playing", systemImage: "scope") { songToLocate = currentSongID }
                                .disabled(currentSongID == nil || songToLocate != nil)
                        }
                    } label: { Label("ui.library.songs.filter", systemImage: "line.3.horizontal.decrease") }
                }
            }
        }
        .task(id: !favoriteSearchQuery.isEmpty || (section == .cloud && cloudSort != .added) ? section : nil) {
            guard !favoriteSearchQuery.isEmpty || (section == .cloud && cloudSort != .added) else { return }
            if section == .podcasts { await model.library.loadRemainingSubscribedPodcasts() }
            if section == .cloud { await model.cloud.loadRemaining() }
        }
        .task(id: shouldLoadFavoriteSearch) {
            guard shouldLoadFavoriteSearch else { return }
            await model.library.loadRemainingFavoriteSongs()
        }
        .desktopLoadingStatus(
            L10n.string("ui.collection.locating_playing"),
            isPresented: songToLocate != nil
        )
        .navigationTitle(section.title)
        .alert("ui.collection.locate_failed", isPresented: Binding(
            get: { locateErrorMessage != nil },
            set: { if !$0 { locateErrorMessage = nil } }
        )) {
            Button("ui.common.ok", role: .cancel) { locateErrorMessage = nil }
        } message: {
            Text(locateErrorMessage ?? "")
        }
        .confirmationDialog("ui.cloud.delete", isPresented: Binding(
            get: { pendingCloudDeletion != nil }, set: { if !$0 { pendingCloudDeletion = nil } }
        ), presenting: pendingCloudDeletion) { item in
            Button("ui.cloud.delete", role: .destructive) { Task { await model.cloud.delete(item) } }
            Button("ui.common.cancel", role: .cancel) {}
        } message: { item in Text(item.songName) }
        .disabled(isDeletingPlaylist)
        .confirmationDialog(
            "ui.playlists.delete.title",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { playlist in
            Button("ui.playlists.delete.action", role: .destructive) {
                Task { await deletePlaylist(playlist) }
            }
            Button("ui.common.cancel", role: .cancel) {}
        } message: { playlist in
            Text(L10n.format("ui.playlists.delete.message", playlist.name))
        }
        .alert("ui.library.error.title", isPresented: Binding(
            get: { deletionError != nil },
            set: { if !$0 { deletionError = nil } }
        )) {
            Button("ui.common.ok", role: .cancel) { deletionError = nil }
        } message: {
            Text(deletionError ?? "")
        }

        .task {
            await model.library.refresh()
            if section == .cloud {
                await model.cloud.refresh()
            }
        }
        .sheet(isPresented: $showsOrder) {
            LibraryPlaylistOrderView(api: model.api, library: model.library)
        }
        .sheet(isPresented: $showsCreation) {
            PlaylistCreationSheet { name, isPrivate in
                try await model.library.createPlaylist(name: name, isPrivate: isPrivate)
            }
        }
        .fileImporter(
            isPresented: $showsImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result,
                  let url = urls.first else { return }
            Task {
                let accessed = url.startAccessingSecurityScopedResource()
                defer {
                    if accessed { url.stopAccessingSecurityScopedResource() }
                }
                await model.cloud.upload(fileAt: url)
            }
        }
        .alert(
            L10n.string("ui.desktop.collection.play_all_failed"),
            isPresented: Binding(
                get: { playbackErrorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        playbackErrorMessage = nil
                    }
                }
            )
        ) {
            Button("ui.common.ok", role: .cancel) {
                playbackErrorMessage = nil
            }
        } message: {
            Text(playbackErrorMessage ?? L10n.string("ui.desktop.collection.complete_list_failed"))
        }
    }

    private func deletePlaylist(_ playlist: Playlist) async {
        isDeletingPlaylist = true
        defer { isDeletingPlaylist = false }
        do {
            try await model.library.deletePlaylist(playlist)
        } catch {
            deletionError = error.localizedDescription
        }
    }

    @ViewBuilder
    private var headerActions: some View {
        switch section {
        case .songs:
            Button(action: playFavoriteSongs) {
                HStack(spacing: 7) {
                    Label("ui.common.play_all", systemImage: "play.fill")
                    if isPreparingPlayback {
                        ProgressView()
                            .controlSize(.small)
                    }
                }
            }
            .disabled(
                includedSongs.isEmpty
                    || isPreparingPlayback
                    || (!favoriteSearchQuery.isEmpty
                        && (model.library.hasMoreFavoriteSongs
                            || filteredFavoriteSongs.isEmpty))
            )
        case .downloads:
            Button("ui.common.play_all", systemImage: "play.fill") {
                Task { await model.player.playAll(sortedDownloads) }
            }
            .disabled(sortedDownloads.isEmpty)
        case .playlists:
            if model.library.favoritePlaylists.count > 1 {
                Button("ui.playlists.order.library", systemImage: "arrow.up.arrow.down") { showsOrder = true }
            }
            Button("ui.playlists.create.title", systemImage: "plus") { showsCreation = true }
                .disabled(!model.library.isLoggedIn)
        case .cloud:
            if !model.cloud.items.isEmpty {
                Button("ui.common.play_all", systemImage: "play.fill") {
                    Task {
                        await model.cloud.loadRemaining()
                        guard !model.cloud.hasMore else { return }
                        await model.player.playAll(visibleCloudItems.map(\.simpleSong))
                    }
                }
            }
            Button("ui.cloud.upload_music", systemImage: "plus") { showsImporter = true }
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var content: some View {
        if isAwaitingInitialContent {
            Color.clear
                .frame(maxWidth: .infinity, minHeight: 340)
        } else {
            switch section {
            case .recent:
                recentLibrary
            case .songs:
                EmptyView()
            case .downloads:
                let active = model.downloads.activeDownloads.values.filter { matches($0.song) }.sorted {
                    $0.song.name.localizedStandardCompare($1.song.name) == .orderedAscending
                }
                if !active.isEmpty {
                    DesktopSectionHeader(title: L10n.string("ui.downloads.active"))
                    ForEach(active) { transfer in
                        HStack {
                            DesktopArtworkView(url: transfer.song.album?.artworkURL, cornerRadius: 5).frame(width: 38, height: 38)
                            VStack(alignment: .leading) {
                                Text(transfer.song.name)
                                ProgressView(value: transfer.fractionCompleted).progressViewStyle(.linear)
                            }
                            Button("ui.downloads.cancel") { model.downloads.cancel(songID: transfer.id) }
                        }
                    }
                }
                if !sortedDownloads.isEmpty || active.isEmpty { songList(sortedDownloads) }
            case .cloud:
                cloudList
            case .playlists:
                playlistGrid
            case .artists:
                EmptyView()
            case .albums:
                albumGrid
            case .podcasts:
                podcastGrid
            default:
                EmptyView()
            }
        }
    }

    @ViewBuilder
    private var recentLibrary: some View {
        let songs = model.library.recentSongs.filter(matches)
        let collections = model.library.recentCollections.filter { entry in
            guard !favoriteSearchQuery.isEmpty else { return true }
            switch entry.collection {
            case .album(let album):
                return album.name.localizedCaseInsensitiveContains(favoriteSearchQuery)
                    || album.artistText.localizedCaseInsensitiveContains(favoriteSearchQuery)
            case .playlist(let playlist):
                return playlist.name.localizedCaseInsensitiveContains(favoriteSearchQuery)
            }
        }
        let collectionAlbumIDs = Set(collections.compactMap { entry -> Int? in
            if case .album(let album) = entry.collection { return album.id }
            return nil
        })
        let albums = orderedUniqueAlbums(songs.compactMap(\.album))
            .filter { !collectionAlbumIDs.contains($0.id) }
        if !collections.isEmpty || !albums.isEmpty {
            Text("ui.library.recently_listening").font(.headline)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 24) {
                ForEach(collections) { entry in
                    switch entry.collection {
                    case .album(let album):
                        libraryAlbumCard(album)
                    case .playlist(let playlist):
                        DesktopMediaCard(title: playlist.name, subtitle: playlist.creator?.nickname,
                                         artworkURL: playlist.artworkURL,
                                         action: { model.ui.navigate(to: .playlist(playlist.id)) })
                    }
                }
                ForEach(albums.prefix(24)) { album in libraryAlbumCard(album) }
            }
        }
        if !songs.isEmpty {
            Text("ui.common.songs").font(.headline)
            songList(songs)
        } else if collections.isEmpty {
            libraryEmptyView
        }
    }

    private func libraryAlbumCard(_ album: Album) -> some View {
        DesktopMediaCard(title: album.name, creditArtists: album.artists, artworkURL: album.artworkURL,
                         action: { model.ui.navigate(to: .album(album.id)) })
    }

    @State private var selectedSongID: Int?
    @State private var showsAddPlaylist = false
    @State private var addError: String?

    @ViewBuilder private var libraryOptions: some View {
        if [.songs, .albums, .artists].contains(section) {
            Picker("ui.library.songs.filter", selection: $filter) {
                Text("ui.category.all").tag(Filter.all)
                Text("ui.library.filter.favorites").tag(Filter.favorites)
                if model.settings.isContentFeatureEnabled(.downloads) {
                    Text("ui.common.download").tag(Filter.downloaded)
                }
            }
        }
        if section == .playlists {
            Picker("ui.library.songs.filter", selection: $ownership) {
                Text("ui.library.playlists.all").tag(Ownership.all)
                Text("ui.library.playlists.owned").tag(Ownership.owned)
                Text("ui.library.playlists.saved").tag(Ownership.saved)
            }
        }
        if [.songs, .downloads, .cloud].contains(section) {
            Picker("ui.library.songs.sort", selection: section == .downloads ? $downloadSort : section == .cloud ? $cloudSort : $songSort) {
                Text("ui.library.songs.sort.added").tag(Sort.added)
                Text("ui.library.songs.sort.name").tag(Sort.name)
                Text("ui.library.songs.sort.artist").tag(Sort.artist)
            }
        }
    }

    private var songsTable: some View {
        let songs = filteredFavoriteSongs
        return VStack(spacing: 0) {
            Table(songs, selection: $selectedSongID) {
                TableColumn("ui.desktop.column.title") { song in
                    HStack(spacing: 6) {
                        if model.player.currentSong?.id == song.id {
                            Image(systemName: "waveform").foregroundStyle(.tint)
                                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: model.player.isPlaying && !reduceMotion)
                        }
                        Text(song.name).lineLimit(1)
                        Spacer(minLength: 0)
                        Menu {
                            tableActions(song)
                        } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .accessibilityLabel("ui.common.more")
                    }
                    .task(id: song.id == songs.last?.id ? model.library.favoriteSongsNextOffset : nil) {
                        if song.id == songs.last?.id && model.library.hasMoreFavoriteSongs && filter != .downloaded {
                            await model.library.loadMoreFavoriteSongs()
                        }
                    }
                }.width(min: 150, ideal: 245)
                TableColumn("ui.common.duration") { Text($0.durationText).monospacedDigit() }.width(50)
                TableColumn("ui.common.artist") { DesktopMusicCredits(artists: $0.artists, linksEnabled: !$0.isPodcastProgram).lineLimit(1) }
                TableColumn("ui.common.album") { DesktopMusicCredits(album: $0.album, linksEnabled: !$0.isPodcastProgram).lineLimit(1) }
                TableColumn("ui.common.download") { song in
                    if model.downloads.contains(songID: song.id) { Image(systemName: "arrow.down.circle") }
                }.width(44)
            }
            .tableStyle(.bordered(alternatesRowBackgrounds: true))
            .contextMenu(forSelectionType: Int.self) { ids in
                if let song = songs.first(where: { ids.contains($0.id) }) { tableActions(song) }
            } primaryAction: { ids in
                if let song = songs.first(where: { ids.contains($0.id) }) {
                    Task { await model.player.play(song, in: songs) }
                }
            }
            .overlay {
                if songs.isEmpty && !isAwaitingInitialContent {
                    if favoriteSearchQuery.isEmpty { libraryEmptyView }
                    else { ContentUnavailableView.search(text: favoriteSearchText) }
                }
            }
            if model.library.hasMoreFavoriteSongs && filter != .downloaded {
                DesktopCollectionPaginationFooter(isLoading: model.library.isLoadingMoreFavoriteSongs,
                    failureMessage: model.library.favoriteSongsLoadMoreError,
                    loadingTitle: L10n.string("ui.common.loading_more_songs")) {
                    await model.library.loadMoreFavoriteSongs()
                }
            }
        }
        .onChange(of: trackLocator.highlightedSongID) { _, id in
            if let id { selectedSongID = id }
        }
        .sheet(isPresented: $showsAddPlaylist) {
            PlaylistCreationSheet { name, isPrivate in
                try await model.library.createPlaylist(name: name, isPrivate: isPrivate)
            }
        }
        .alert("ui.playlists.add_failed", isPresented: Binding(get: { addError != nil }, set: { if !$0 { addError = nil } })) {
            Button("ui.common.ok") { addError = nil }
        } message: { Text(addError ?? "") }
    }

    private func tableActions(_ song: Song) -> some View {
        DesktopSongActions(song: song, showsPlaylistCreation: $showsAddPlaylist, playlistError: $addError)
    }

    private var favoriteSearchQuery: String {
        favoriteSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var shouldLoadFavoriteSearch: Bool {
        ([.albums, .artists].contains(section) || (section == .songs && (!favoriteSearchQuery.isEmpty || songSort != .added))) && filter != .downloaded
            && model.library.phase != .loading
    }

    private func matches(_ song: Song) -> Bool {
        favoriteSearchQuery.isEmpty || FavoriteSongSearch.matches(query: favoriteSearchQuery, title: song.name,
            artist: song.artistText, album: song.album?.name)
    }

    private var includedSongs: [Song] {
        let downloads = model.settings.isContentFeatureEnabled(.downloads) ? model.downloads.downloadedSongs : []
        switch filter {
        case .all:
            var seen = Set<Int>()
            return (model.library.favoriteSongs + downloads).filter { seen.insert($0.id).inserted }
        case .favorites: return model.library.favoriteSongs
        case .downloaded: return downloads
        }
    }

    private var sortedDownloads: [Song] {
        sorted(model.downloads.downloadedSongs.filter(matches), by: downloadSort)
    }

    private var filteredFavoriteSongs: [Song] { sorted(includedSongs.filter(matches), by: songSort) }

    private func sorted(_ songs: [Song], by order: Sort) -> [Song] {
        guard order != .added else { return songs }
        return songs.sorted {
            let a = order == .name ? $0.name : $0.artistText
            let b = order == .name ? $1.name : $1.artistText
            let comparison = a.localizedStandardCompare(b)
            return comparison == .orderedSame ? $0.id < $1.id : comparison == .orderedAscending
        }
    }

    private var isAwaitingInitialContent: Bool {
        switch section {
        case .recent:
            model.library.phase == .loading
                && model.library.recentSongs.isEmpty
        case .songs:
            model.library.phase == .loading
                && model.library.favoriteSongs.isEmpty
        case .playlists:
            model.library.phase == .loading
                && model.library.favoritePlaylists.isEmpty
        case .artists:
            model.library.phase == .loading && model.library.favoriteArtists.isEmpty
        case .albums:
            model.library.phase == .loading
                && model.library.favoriteAlbums.isEmpty
        case .podcasts:
            model.library.phase == .loading
                && model.library.subscribedPodcasts.isEmpty
        case .cloud:
            (model.cloud.phase == .loading || model.cloud.isUploading)
                && model.cloud.items.isEmpty
        default:
            false
        }
    }

    @ViewBuilder
    private func songList(
        _ songs: [Song],
        loadMoreToken: Int? = nil,
        onLoadMore: (() async -> Void)? = nil
    ) -> some View {
        if songs.isEmpty {
            libraryEmptyView
        } else {
            LazyVStack(spacing: 2) {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    let row = DesktopTrackRow(
                        song: song,
                        index: index,
                        songs: songs,
                        showsArtwork: true,
                        isHighlighted: section == .songs
                            && trackLocator.highlightedSongID == song.id
                    )
                    .id(song.id)

                    if song.id == songs.last?.id,
                       let loadMoreToken,
                       let onLoadMore {
                        row.task(id: loadMoreToken) {
                            await onLoadMore()
                        }
                    } else {
                        row
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var playlistGrid: some View {
        let playlists = model.library.favoritePlaylists.filter { playlist in
            let owned = playlist.creator?.userID == model.library.profile?.id
            return (ownership == .all || (ownership == .owned) == owned)
                && (favoriteSearchQuery.isEmpty || playlist.name.localizedCaseInsensitiveContains(favoriteSearchQuery))
        }
        if playlists.isEmpty {
            libraryEmptyView
        } else {
            let owned = playlists.filter { $0.creator?.userID == model.library.profile?.id }
            let saved = playlists.filter { $0.creator?.userID != model.library.profile?.id }
            if !owned.isEmpty { playlistShelf(owned, title: "ui.library.playlists.owned") }
            if !saved.isEmpty { playlistShelf(saved, title: "ui.library.playlists.saved") }
        }
    }

    private func playlistShelf(_ playlists: [Playlist], title: LocalizedStringKey) -> some View {
        Section {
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
                    .contextMenu {
                        if model.library.canDelete(playlist) {
                            Button("ui.playlists.delete.action", systemImage: "trash", role: .destructive) {
                                pendingDeletion = playlist
                            }
                        }
                    }
                }
            }
        } header: { Text(title).font(.headline) }
    }

    private var visibleArtists: [Artist] {
        var seen = Set<Int>()
        let candidates = (filter == .downloaded ? [] : model.library.favoriteArtists)
            + (filter == .favorites ? [] : includedSongs.flatMap(\.artists))
        return candidates.filter {
            seen.insert($0.id).inserted && (favoriteSearchQuery.isEmpty
                || $0.name.localizedCaseInsensitiveContains(favoriteSearchQuery))
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var artistBrowser: some View {
        let artists = visibleArtists
        return HSplitView {
            List(artists, selection: $selectedArtistID) { artist in
                HStack(spacing: 9) {
                    DesktopCircularArtworkView(url: artist.artworkURL).frame(width: 34, height: 34)
                    Text(artist.name).lineLimit(1)
                }.padding(.vertical, 3).tag(artist.id)
            }
            .listStyle(.plain)
            .frame(minWidth: 170, idealWidth: 250, maxWidth: 300)
            .accessibilityLabel("ui.library.artists.title")
            if let artist = artists.first(where: { $0.id == selectedArtistID }) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        Button { model.ui.navigate(to: .artist(artist.id)) } label: {
                            Label(artist.name, systemImage: "arrow.up.forward").font(.title.bold())
                        }.buttonStyle(.plain)
                        let songs = includedSongs.filter { $0.artists.contains(where: { $0.id == artist.id }) }
                        let albums = model.library.favoriteAlbums.filter { $0.artists.contains(where: { $0.id == artist.id }) } + songs.compactMap(\.album)
                        let uniqueAlbums = orderedUniqueAlbums(albums)
                        if !uniqueAlbums.isEmpty {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 16)], spacing: 18) {
                                ForEach(uniqueAlbums) { album in
                                    libraryAlbumCard(album)
                                }
                            }
                        }
                        if !songs.isEmpty { songList(songs) }
                    }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("ui.desktop.library.select_artist").font(.headline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func orderedUniqueAlbums(_ albums: [Album]) -> [Album] {
        var seen = Set<Int>()
        return albums.filter { seen.insert($0.id).inserted }
    }

    @ViewBuilder
    private var albumGrid: some View {
        var seen = Set<Int>()
        let candidates = (filter == .downloaded ? [] : model.library.favoriteAlbums)
            + (filter == .favorites ? [] : includedSongs.compactMap(\.album))
        let albums = candidates.filter { seen.insert($0.id).inserted && (favoriteSearchQuery.isEmpty ||
            $0.name.localizedCaseInsensitiveContains(favoriteSearchQuery) || $0.artistText.localizedCaseInsensitiveContains(favoriteSearchQuery)) }
        if albums.isEmpty {
            libraryEmptyView
        } else {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(albums) { album in
                    libraryAlbumCard(album)
                }
            }
        }
    }

    @ViewBuilder
    private var podcastGrid: some View {
        let podcasts = model.library.subscribedPodcasts.filter { favoriteSearchQuery.isEmpty || $0.name.localizedCaseInsensitiveContains(favoriteSearchQuery) }
        if podcasts.isEmpty {
            libraryEmptyView
        } else {
            LazyVGrid(columns: columns, spacing: 24) {
                ForEach(podcasts) { podcast in
                    let card = DesktopMediaCard(
                        title: podcast.name,
                        subtitle: podcast.subtitle,
                        artworkURL: podcast.artworkURL,
                        action: { model.ui.navigate(to: .podcast(podcast.id)) }
                    )

                    if podcast.id == podcasts.last?.id,
                       model.library.hasMoreSubscribedPodcasts {
                        card.task(
                            id: model.library.subscribedPodcastsNextOffset
                        ) {
                            await model.library.loadMoreSubscribedPodcasts()
                        }
                    } else {
                        card
                    }
                }
            }

            if model.library.hasMoreSubscribedPodcasts {
                DesktopCollectionPaginationFooter(
                    isLoading:
                        model.library.isLoadingMoreSubscribedPodcasts,
                    failureMessage:
                        model.library.subscribedPodcastsLoadMoreError,
                    loadingTitle: L10n.string("ui.podcasts.loading_more")
                ) {
                    await model.library.loadMoreSubscribedPodcasts()
                }
            }
        }
    }

    private var visibleCloudItems: [CloudSong] {
        let filtered = model.cloud.items.filter {
            matches($0.simpleSong) || $0.artist.localizedCaseInsensitiveContains(favoriteSearchQuery)
                || $0.songName.localizedCaseInsensitiveContains(favoriteSearchQuery)
        }
        return filtered.sorted {
            switch cloudSort {
            case .added: return $0.addTime > $1.addTime
            case .name: return $0.songName.localizedStandardCompare($1.songName) == .orderedAscending
            case .artist: return $0.artist.localizedStandardCompare($1.artist) == .orderedAscending
            }
        }
    }

    @ViewBuilder
    private var cloudList: some View {
        if model.cloud.items.isEmpty {
            libraryEmptyView
        } else {
            let items = visibleCloudItems
            let queue = items.map(\.simpleSong)
            if items.isEmpty { libraryEmptyView }
            LazyVStack(spacing: 2) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: 0) {
                        DesktopTrackRow(
                            song: item.simpleSong,
                            index: index,
                            songs: queue,
                            showsArtwork: true
                        )
                        Button(role: .destructive) {
                            pendingCloudDeletion = item
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 8)
                    }
                    .task { await model.cloud.loadMoreIfNeeded(after: item) }
                }
            }
        }
    }

    @ViewBuilder
    private var libraryEmptyView: some View {
        if !favoriteSearchQuery.isEmpty {
            ContentUnavailableView.search(text: favoriteSearchQuery)
        } else if section == .downloads || filter == .downloaded {
            ContentUnavailableView("ui.downloads.empty", systemImage: "arrow.down.circle",
                                   description: Text("ui.downloads.empty.message"))
                .frame(maxWidth: .infinity, minHeight: 300)
        } else {
            unfilteredEmptyView
        }
    }

    private var unfilteredEmptyView: some View {
        ContentUnavailableView {
            Label(
                model.library.isLoggedIn
                    ? L10n.string("ui.desktop.library.empty")
                    : L10n.string("ui.desktop.library.sign_in_title"),
                systemImage: section.systemImage
            )
        } description: {
            Text(
                model.library.isLoggedIn
                    ? L10n.string("ui.desktop.library.empty.message")
                    : L10n.string("ui.desktop.library.sign_in_message")
            )
        } actions: {
            if !model.library.isLoggedIn {
                Button("ui.common.login") { model.ui.sheet = .login }
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 340)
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

    private var currentSongID: Int? {
        guard let song = model.player.currentSong,
              model.library.contains(song: song) else { return nil }
        return song.id
    }

    private func locateSong(_ songID: Int) async {
        defer { songToLocate = nil }
        locateErrorMessage = nil
        let isLoaded = await model.library.loadFavoriteSongForLocation(songID)
        guard !Task.isCancelled else { return }
        guard isLoaded else {
            locateErrorMessage = model.library.favoriteSongsLoadMoreError
                ?? L10n.string("ui.collection.locate_unavailable")
            return
        }
        trackLocator.locate(songID)
    }

    private func playFavoriteSongs() {
        guard !isPreparingPlayback else { return }
        isPreparingPlayback = true
        playbackErrorMessage = nil

        Task { @MainActor in
            defer { isPreparingPlayback = false }
            do {
                let songs: [Song]
                if favoriteSearchQuery.isEmpty && filter != .downloaded {
                    _ = try await model.library.favoriteSongsForPlayback()
                    songs = filteredFavoriteSongs
                } else {
                    songs = filteredFavoriteSongs
                }
                try Task.checkCancellation()
                await model.player.playAll(songs)
            } catch is CancellationError {
                return
            } catch {
                playbackErrorMessage = error.localizedDescription
            }
        }
    }
}
