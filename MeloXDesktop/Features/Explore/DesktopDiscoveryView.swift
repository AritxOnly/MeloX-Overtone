import SwiftUI

struct DesktopDiscoveryView: View {
    @Environment(DesktopAppModel.self) private var model
    @State private var category: String
    @State private var cache: [String: [Playlist]] = [:]
    @State private var errorMessage: String?
    @State private var retry = 0

    @State private var width: CGFloat = 772
    @State private var showsAllPlaylists = false

    private let categories = ["推荐歌单", "排行榜", "精品歌单", "全部", "华语", "欧美", "流行", "摇滚", "民谣", "电子", "轻音乐", "影视原声", "ACG"]
    private let columns = [GridItem(.adaptive(minimum: 145, maximum: 205), spacing: 20)]

    init(initialCategory: String = "推荐歌单") {
        _category = State(initialValue: initialCategory)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18, pinnedViews: [.sectionHeaders]) {
                HStack {
                    Text("ui.navigation.explore").font(.system(size: 34, weight: .bold))
                    Spacer()
                    Button("ui.music.new_songs", systemImage: "music.note") { model.ui.navigate(to: .releases) }
                }
                Section {
                    if let playlists = cache[category] {
                        if playlists.isEmpty {
                            ContentUnavailableView("ui.playlists.empty", systemImage: "music.note.list")
                        } else {
                            ScrollView(.horizontal) {
                                LazyHStack(alignment: .top, spacing: 16) {
                                    ForEach(playlists.prefix(5)) { playlist in
                                        Button {
                                            model.ui.navigate(to: .playlist(playlist.id))
                                        } label: {
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(localizedPlaylistCategory(category)).font(.caption2).foregroundStyle(.secondary)
                                                Text(playlist.name).font(.headline).lineLimit(1)
                                                Text(playlist.creator?.nickname ?? "").font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                                DesktopArtworkView(url: playlist.artworkURL, cornerRadius: 8)
                                                    .aspectRatio(1.5, contentMode: .fit).padding(.top, 5)
                                            }
                                            .frame(width: max(235, min(420, (width - 100) / 3)))
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }.scrollIndicators(.hidden)
                            DesktopSectionHeader(title: localizedPlaylistCategory(category),
                                                 trailingTitle: L10n.string(showsAllPlaylists ? "ui.common.collapse" : "ui.common.view_all")) {
                                showsAllPlaylists.toggle()
                            }
                            if showsAllPlaylists {
                                LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                                    ForEach(playlists.dropFirst(5)) { playlistCard($0) }
                                }
                            } else {
                                ScrollView(.horizontal) {
                                    LazyHStack(alignment: .top, spacing: 16) {
                                        ForEach(playlists.dropFirst(5)) { playlistCard($0).frame(width: min(180, max(146, (width - 96) / 6.5))) }
                                    }
                                }.scrollIndicators(.hidden)
                            }
                            if category == "推荐歌单", !model.home.newSongs.isEmpty {
                                DesktopSectionHeader(title: L10n.string("ui.music.new_songs"),
                                                     trailingTitle: L10n.string("ui.common.view_all")) { model.ui.navigate(to: .releases) }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 235), spacing: 16)], alignment: .leading, spacing: 3) {
                                    ForEach(Array(model.home.newSongs.prefix(12).enumerated()), id: \.element.id) { index, song in
                                        DesktopTrackRow(song: song, index: index, songs: model.home.newSongs, showsArtwork: true, shelf: true)
                                    }
                                }
                            }
                        }
                    } else if let errorMessage {
                        DesktopDetailErrorView(message: errorMessage) { retry += 1 }
                    } else {
                        ProgressView("ui.explore.loading").frame(maxWidth: .infinity, minHeight: 200)
                    }
                    if category == "推荐歌单", !model.home.topArtists.isEmpty {
                        DesktopSectionHeader(title: L10n.string("ui.desktop.explore.popular_artists"))
                        LazyVGrid(columns: columns, spacing: 20) {
                            ForEach(model.home.topArtists.prefix(18)) { artist in
                                DesktopMediaCard(title: artist.name, subtitle: artist.aliases.first, linksTitle: true, artworkURL: artist.artworkURL,
                                                 isCircular: true, action: { model.ui.navigate(to: .artist(artist.id)) })
                            }
                        }
                    }
                } header: {
                    HStack {
                        Menu {
                            Picker("ui.search.browse_categories", selection: $category) {
                                ForEach(categories.contains(category) ? categories : categories + [category], id: \.self) { item in
                                    Text(localizedPlaylistCategory(item)).tag(item)
                                }
                            }
                        } label: {
                            Text(localizedPlaylistCategory(category)).font(.headline)
                        }
                        .menuStyle(.borderlessButton).fixedSize()
                        Spacer()
                    }
                    .padding(.vertical, 5)
                    .background(.background)
                }
            }.padding(.horizontal, 34).padding(.top, 4).padding(.bottom, 24)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .onChange(of: category) { showsAllPlaylists = false; errorMessage = nil }
        .navigationTitle("")
        .task { await model.home.load() }
        .task(id: "\(category)-\(retry)") {
            let requested = category
            guard cache[requested] == nil else { return }
            do {
                let playlists = try await model.api.playlists(category: requested, limit: 50)
                try Task.checkCancellation()
                cache[requested] = playlists
            } catch {
                if !Task.isCancelled { errorMessage = error.localizedDescription }
            }
        }
    }

    private func playlistCard(_ playlist: Playlist) -> some View {
        DesktopMediaCard(title: playlist.name, subtitle: playlist.updateFrequency ?? playlist.creator?.nickname,
                         artworkURL: playlist.artworkURL, playCount: playlist.playCount,
                         showsPlayCount: model.settings.showPlayCount,
                         action: { model.ui.navigate(to: .playlist(playlist.id)) }, playAction: { play(playlist) })
    }

    private func play(_ playlist: Playlist) {
        Task {
            guard let detail = try? await model.api.playlist(id: playlist.id, trackLimit: nil) else { return }
            model.library.recordCollectionPlayback(.playlist(detail))
            await model.player.playAll(detail.tracks, sourceID: detail.id)
        }
    }
}

struct DesktopReleasesView: View {
    @Environment(DesktopAppModel.self) private var model
    @State private var albums: [Album] = []
    @State private var songs: [Song] = []
    @State private var failure: String?
    @State private var retry = 0
    @State private var loading = true

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                if loading { ProgressView() }
                if let failure { DesktopDetailErrorView(message: failure) { retry += 1 } }
                if !albums.isEmpty {
                    DesktopSectionHeader(title: L10n.string("ui.albums.new.title"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 205), spacing: 18)], spacing: 20) {
                        ForEach(albums) { album in
                            DesktopMediaCard(title: album.name, creditArtists: album.artists, artworkURL: album.artworkURL,
                                             action: { model.ui.navigate(to: .album(album.id)) })
                        }
                    }
                }
                if !songs.isEmpty {
                    DesktopSectionHeader(title: L10n.string("ui.music.new_songs"))
                    ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                        DesktopTrackRow(song: song, index: index, songs: songs, showsArtwork: true)
                    }
                }
            }.padding(34).frame(maxWidth: .infinity, alignment: .leading)
        }.navigationTitle("ui.music.new_songs")
            .task(id: "\(model.settings.musicArea)-\(retry)") {
                let area = model.settings.musicArea
                loading = true
                failure = nil
                do {
                    async let releases = model.api.newAlbums(limit: 20, area: area)
                    async let tracks = model.api.topSongs(region: HomeMusicRegion(settingValue: area), limit: 100)
                    let result = try await (releases, tracks)
                    try Task.checkCancellation()
                    (albums, songs) = result
                } catch {
                    if !Task.isCancelled { failure = error.localizedDescription }
                }
                if !Task.isCancelled { loading = false }
            }
    }
}

struct DesktopRadioView: View {
    @Environment(DesktopAppModel.self) private var model

    private let columns = [
        GridItem(.adaptive(minimum: 145, maximum: 205), spacing: 20)
    ]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 32) {
                Text("ui.navigation.podcasts")
                    .font(.system(size: 32, weight: .bold))

                if !model.home.podcastCategories.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        DesktopSectionHeader(title: L10n.string("ui.search.browse_categories"))
                        ScrollView(.horizontal, showsIndicators: false) {
                            LazyHStack(spacing: 10) {
                                ForEach(model.home.podcastCategories) { category in
                                    Button {
                                        model.ui.navigate(
                                            to: .podcastCategory(
                                                id: category.id,
                                                title: category.localizedName
                                            )
                                        )
                                    } label: {
                                        Label(
                                            category.localizedName,
                                            systemImage: "dot.radiowaves.left.and.right"
                                        )
                                        .font(.system(size: 13, weight: .medium))
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)

                                        .contentShape(.capsule)
                                    }
                                    .buttonStyle(.bordered).buttonBorderShape(.capsule)
                                    .help(
                                        L10n.format(
                                            "ui.desktop.podcasts.browse_category",
                                            category.localizedName
                                        )
                                    )
                                }
                            }
                        }
                    }
                }

                if !model.home.featuredPodcasts.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        DesktopSectionHeader(title: L10n.string("ui.podcasts.editors_choice"))
                        LazyVGrid(columns: columns, spacing: 24) {
                            ForEach(model.home.featuredPodcasts) { podcast in
                                DesktopMediaCard(
                                    title: podcast.name,
                                    subtitle: podcast.subtitle,
                                    artworkURL: podcast.artworkURL,
                                    action: {
                                        model.ui.navigate(to: .podcast(podcast.id))
                                    }
                                )
                            }
                        }
                    }
                }

                if !model.home.podcastPrograms.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        DesktopSectionHeader(title: L10n.string("ui.desktop.podcasts.latest_episodes"))
                        LazyVStack(spacing: 2) {
                            ForEach(Array(model.home.podcastPrograms.enumerated()), id: \.element.id) {
                                index,
                                program in
                                if let song = program.playbackSong {
                                    DesktopTrackRow(
                                        song: song,
                                        index: index,
                                        songs: model.home.podcastPrograms.compactMap(\.playbackSong),
                                        sourceID: program.radio.id,
                                        showsArtwork: true
                                    )
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 34)
            .padding(.vertical, 28)
        }
        .navigationTitle("ui.navigation.podcasts")
        .task { await model.home.load() }
    }
}
