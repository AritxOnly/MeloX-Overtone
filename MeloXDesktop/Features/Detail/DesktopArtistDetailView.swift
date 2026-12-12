import SwiftUI

struct DesktopArtistDetailView: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let artistID: Int

    @State private var artist: Artist?
    @State private var songs: [Song] = []
    @State private var albums: [Album] = []
    @State private var isFollowed = false
    @State private var isChangingFollowState = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var operationError: String?

    @Environment(\.colorScheme) private var colorScheme
    @State private var artworkPalette: ArtworkDetailPalette?
    @State private var showsAllSongs = false
    private var palette: ArtworkDetailPalette {
        artworkPalette?.collectionPalette(for: colorScheme) ?? .fallback(prefersDarkAppearance: colorScheme == .dark)
    }
    private var background: Color {
        Color(red: palette.backgroundRGB.x, green: palette.backgroundRGB.y, blue: palette.backgroundRGB.z)
    }
    @State private var head: ArtistHeadInfo?
    @State private var showsInfo = false
    @State private var biography: ArtistIntroduction?


    var body: some View {
        Group {
            if let artist {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 30) {
                        Color.clear.aspectRatio(1.55, contentMode: .fit)
                            .frame(maxHeight: 475)
                            .overlay { artistHero(artist) }
                            .clipped()

                        HStack(alignment: .top, spacing: 36) {
                            VStack(alignment: .leading, spacing: 12) {
                                DesktopSectionHeader(title: L10n.string("ui.desktop.artist.latest_releases"), trailingTitle: L10n.string("ui.common.view_all")) {
                                    model.ui.navigate(to: .artistCatalog(id: artist.id, name: artist.name, kind: .albums))
                                }
                                if let latest = albums.max(by: { ($0.publishTime ?? 0) < ($1.publishTime ?? 0) }) {
                                    Button { model.ui.navigate(to: .album(latest.id)) } label: {
                                        HStack(spacing: 16) {
                                            DesktopArtworkView(url: latest.artworkURL, cornerRadius: 16)
                                                .frame(width: 96, height: 96)
                                            Text(latest.name).font(.title3.bold()).lineLimit(3)
                                            Spacer()
                                        }
                                        .padding(12)
                                        .background(.quaternary, in: .rect(cornerRadius: 30))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .frame(maxWidth: 345, alignment: .topLeading)

                            VStack(alignment: .leading, spacing: 12) {
                                DesktopSectionHeader(title: L10n.string("ui.artist.popular_songs"), trailingTitle: L10n.string("ui.common.view_all")) {
                                    model.ui.navigate(to: .artistCatalog(id: artist.id, name: artist.name, kind: .songs))
                                }
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 208), spacing: 16)], alignment: .leading, spacing: 4) {
                                    ForEach(Array((showsAllSongs ? songs : Array(songs.prefix(6))).enumerated()), id: \.element.id) { index, song in
                                        DesktopTrackRow(song: song, index: index, songs: songs, sourceID: artist.id, showsArtwork: true, shelf: true)
                                    }
                                }
                                if songs.count > 6 {
                                    Button(showsAllSongs ? L10n.string("ui.common.collapse") : L10n.string("ui.common.expand")) {
                                        showsAllSongs.toggle()
                                    }.buttonStyle(.link)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                        }
                        .padding(.horizontal, 34)
                        let albumsOnly = albums.filter { !isSingle($0) }
                        if !albumsOnly.isEmpty {
                            releases(albumsOnly, title: "ui.common.albums").padding(.horizontal, 34)
                        }
                        let singles = albums.filter(isSingle)
                        if !singles.isEmpty {
                            releases(singles, title: "ui.artist.singles_and_eps").padding(.horizontal, 34)
                        }
                    }
                }
                .background(background)
                .environment(\.colorScheme, palette.prefersDarkAppearance ? .dark : .light)
                .ignoresSafeArea(edges: .top)
            } else if isLoading {
                DesktopDetailLoadingView(message: L10n.string("ui.artist.loading"))
            } else {
                DesktopDetailErrorView(message: errorMessage ?? L10n.string("ui.error.unknown")) {
                    Task { await load() }
                }
            }
        }
        .navigationTitle("")
        .task(id: artistID) { await load() }
        .toolbar {
            if let artist, let url = URL(string: "https://music.163.com/artist?id=\(artist.id)") {
                ShareLink(item: url).foregroundStyle(.primary)
                Menu {
                    Button("ui.artist.info.title") { showsInfo = true }
                    Button(isFollowed ? L10n.string("ui.desktop.artist.following") : L10n.string("ui.desktop.artist.follow")) {
                        toggleFollowState(artist)
                    }.disabled(isChangingFollowState || !model.library.isLoggedIn)
                } label: { Image(systemName: "ellipsis") }.foregroundStyle(.primary)
            }
        }
        .sheet(isPresented: $showsInfo) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(artist?.name ?? "").font(.title.bold())
                    Spacer()
                    Button("ui.common.done") { showsInfo = false }
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(biography?.briefDesc ?? head?.briefDesc ?? L10n.string("ui.artist.info.empty"))
                        ForEach(biography?.introduction ?? []) { section in
                            Text(section.title).font(.headline)
                            Text(section.body)
                        }
                    }.textSelection(.enabled)
                }
            }.padding(24).frame(width: 480, height: 360)
                .task { biography = try? await model.api.artistIntroduction(id: artistID) }
        }
        .animation(
            reduceMotion ? nil : .smooth(duration: 0.30),
            value: isLoading
        )
        .alert(
            L10n.string("ui.desktop.artist.follow_failed"),
            isPresented: Binding(
                get: { operationError != nil },
                set: { if !$0 { operationError = nil } }
            )
        ) {
            Button("ui.common.ok") { operationError = nil }
        } message: {
            Text(operationError ?? L10n.string("ui.error.netease_operation_incomplete"))
        }
    }

    private func isSingle(_ album: Album) -> Bool {
        let type = album.type?.lowercased() ?? ""
        return type.contains("single") || type.contains("ep") || type.contains("单曲")
    }

    private func releases(_ releases: [Album], title: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.title2.bold())
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 16) {
                    ForEach(releases) { album in
                        DesktopMediaCard(title: album.name, creditArtists: album.artists, artworkURL: album.artworkURL,
                                     action: { model.ui.navigate(to: .album(album.id)) }, playAction: { play(album) }).frame(width: 152)
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    private func artistHero(_ artist: Artist) -> some View {
        let url = head?.heroArtworkURL ?? makeArtworkURL(from: artist.picURL ?? artist.avatarURL, dimension: 1200)
        let isPlayingArtist = model.player.isPlaying && model.player.currentSong?.artists.contains(where: { $0.id == artist.id }) == true
        return ZStack(alignment: .bottom) {
            DesktopArtworkView(url: url, cornerRadius: 0)
                .blur(radius: 34).scaleEffect(1.12)
            DesktopArtworkView(url: url, cornerRadius: 0)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
            LinearGradient(stops: [.init(color: .clear, location: 0.55), .init(color: background, location: 1)],
                           startPoint: .top, endPoint: .bottom)
            VStack(spacing: 14) {
                Text(artist.name).font(.system(size: 62, weight: .bold)).multilineTextAlignment(.center)
                HStack(spacing: 22) {
                    Button { showsInfo = true } label: {
                        Image(systemName: "info").frame(width: 26, height: 30)
                    }.accessibilityLabel("ui.artist.info.title")
                    Button {
                        if isPlayingArtist { model.player.togglePlayback() }
                        else { Task { await model.player.playAll(songs, sourceID: artist.id) } }
                    } label: {
                        Image(systemName: isPlayingArtist ? "pause.fill" : "play.fill")
                            .font(.title).frame(width: 46, height: 56)
                    }.buttonStyle(.borderedProminent).tint(.primary).accessibilityLabel(isPlayingArtist ? L10n.string("ui.player.pause") : L10n.string("ui.common.play"))
                        .disabled(songs.isEmpty)
                    Button { toggleFollowState(artist) } label: {
                        Image(systemName: isFollowed ? "star.fill" : "star")
                            .frame(width: 26, height: 30)
                    }.disabled(isChangingFollowState || !model.library.isLoggedIn)
                        .accessibilityLabel(isFollowed ? L10n.string("ui.desktop.artist.following") : L10n.string("ui.desktop.artist.follow"))
                }.font(.title3.weight(.semibold)).buttonStyle(.bordered).buttonBorderShape(.circle)
            }.foregroundStyle(.primary).padding(28)
        }.clipped()
            .task(id: url) {
                let colors = await ArtworkAccentColorProvider.shared.detailPalette(for: url)
                if !Task.isCancelled { artworkPalette = colors }
            }
    }

    private func load() async {
        isLoading = true
        errorMessage = nil
        do {
            async let header = try? model.api.artistHeadInfo(id: artistID)
            async let releases = model.api.artistAlbums(id: artistID, offset: 0, limit: 100)
            let detail = try await model.api.artist(id: artistID)
            let firstPage = try await releases
            try Task.checkCancellation()
            artist = detail.0
            songs = detail.1
            albums = firstPage.items
            isFollowed = detail.0.isFollowed
                || model.library.contains(artist: detail.0)
            let headerInfo = await header
            try Task.checkCancellation()
            head = headerInfo
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func toggleFollowState(_ artist: Artist) {
        guard !isChangingFollowState else { return }
        let requested = !isFollowed
        let previous = isFollowed
        isChangingFollowState = true
        isFollowed = requested

        Task {
            defer { isChangingFollowState = false }
            do {
                try await model.library.setArtistFollowed(
                    artist,
                    isFollowed: requested
                )
            } catch {
                isFollowed = previous
                operationError = error.localizedDescription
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
}
