import SwiftUI

struct DesktopHomeView: View {
    @Environment(DesktopAppModel.self) private var model

    private enum Metrics {
        static let horizontalPadding: CGFloat = 34
        static let heroMinimumCardWidth: CGFloat = 200
        static let heroSpacing: CGFloat = 16
        static let mediaMinimumCardWidth: CGFloat = 145
        static let mediaSpacing: CGFloat = 16

        struct ShelfLayout {
            let cardWidth: CGFloat
            let visibleItemCount: Int
        }

        static func shelfLayout(
            containerWidth: CGFloat,
            reservedTrailingWidth: CGFloat,
            minimumCardWidth: CGFloat,
            spacing: CGFloat
        ) -> ShelfLayout {
            let usableWidth = max(
                containerWidth
                    - reservedTrailingWidth
                    - horizontalPadding * 2,
                0
            )
            let columnCount = max(
                Int(
                    (usableWidth + spacing)
                        / (minimumCardWidth + spacing)
                ),
                1
            )
            let totalSpacing = spacing * CGFloat(columnCount - 1)
            let rawWidth = (usableWidth - totalSpacing)
                / CGFloat(columnCount)
            return ShelfLayout(
                cardWidth: max(rawWidth.rounded(.down), 1),
                visibleItemCount: columnCount
            )
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let heroLayout = Metrics.shelfLayout(
                containerWidth: proxy.size.width,
                reservedTrailingWidth: 0,
                minimumCardWidth: Metrics.heroMinimumCardWidth,
                spacing: Metrics.heroSpacing
            )
            let mediaLayout = Metrics.shelfLayout(
                containerWidth: proxy.size.width,
                reservedTrailingWidth: 0,
                minimumCardWidth: Metrics.mediaMinimumCardWidth,
                spacing: Metrics.mediaSpacing
            )

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    HStack {
                        Text("ui.navigation.home").font(.system(size: 34, weight: .bold))
                        Spacer()
                        Button { model.ui.sheet = .account } label: {
                            if let profile = model.library.profile {
                                DesktopCircularArtworkView(url: profile.artworkURL).frame(width: 32, height: 32)
                            } else {
                                Image(systemName: "person.crop.circle").font(.title)
                            }
                        }.buttonStyle(.plain).accessibilityLabel("ui.desktop.settings.account")
                    }

                    ForEach(model.settings.homeSectionOrder) { section in
                        switch section {
                        case .quickActions:
                            DesktopHomeQuickActionsView(cardWidth: heroLayout.cardWidth, spacing: Metrics.heroSpacing,
                                                        visibleItemCount: heroLayout.visibleItemCount, trailingOverlayInset: 0)
                        case .recentlyPlayed:
                            if model.settings.isContentFeatureEnabled(.listeningHistory), !model.library.recentSongs.isEmpty {
                                songCardSection(title: section.title, songs: Array(model.library.recentSongs.prefix(12)),
                                                layout: mediaLayout, trailingOverlayInset: 0)
                            }
                        case .newAlbums:
                            if !model.home.newAlbums.isEmpty {
                                albumSection(layout: mediaLayout, trailingOverlayInset: 0)
                            }
                        case .recommendation(let slot):
                            if let shelf = model.home.recommendations.first(where: { $0.slot == slot }) {
                                switch shelf.content {
                                case .playlists(let playlists):
                                    if slot == .recommendedPlaylists {
                                        heroSection(playlists: playlists, layout: heroLayout, trailingOverlayInset: 0)
                                    } else {
                                        playlistSection(title: shelf.title, playlists: playlists, layout: mediaLayout, trailingOverlayInset: 0)
                                    }
                                case .songs(let songs):
                                    songCardSection(title: shelf.title, songs: songs, layout: mediaLayout, trailingOverlayInset: 0)
                                case .podcastPrograms(let programs):
                                    if model.settings.isContentFeatureEnabled(.podcasts) {
                                        podcastProgramSection(title: shelf.title, programs: programs, layout: mediaLayout, trailingOverlayInset: 0)
                                    }
                                }
                            }
                        }
                    }

                    if case .failed(let message) = model.home.phase {
                        ContentUnavailableView(
                            "ui.error.home.load_failed",
                            systemImage: "wifi.exclamationmark",
                            description: Text(message)
                        )
                        .frame(maxWidth: .infinity, minHeight: 320)
                    }
                }
                .padding(.horizontal, Metrics.horizontalPadding)
                .padding(.top, 4)
                .padding(.bottom, 34)
            }
        }
        .navigationTitle("")
        .task { await model.home.load() }
    }

    @ViewBuilder
    private func heroSection(
        playlists: [Playlist],
        layout: Metrics.ShelfLayout,
        trailingOverlayInset: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            DesktopSectionHeader(title: L10n.string("ui.home.section.recommended_playlists"))

            if playlists.isEmpty {
                if model.home.phase == .loading {
                    Color.clear
                    .frame(height: 270)
                }
            } else {
                DesktopHomePagingShelf(
                    items: Array(playlists.prefix(7)),
                    cardWidth: layout.cardWidth,
                    spacing: Metrics.heroSpacing,
                    visibleItemCount: layout.visibleItemCount,
                    trailingOverlayInset: trailingOverlayInset
                ) { playlist in
                    DesktopHeroCard(
                        title: playlist.name,
                        subtitle: playlist.creator?.nickname,
                        eyebrow: playlist.copywriter ?? L10n.string("ui.home.section.tailored"),
                        artworkURL: playlist.artworkURL,
                        playCount: playlist.playCount,
                        showsPlayCount: model.settings.showPlayCount
                    ) {
                        model.ui.navigate(to: .playlist(playlist.id))
                    }
                }
            }
        }
    }

    private func songCardSection(
        title: String,
        songs: [Song],
        layout: Metrics.ShelfLayout,
        trailingOverlayInset: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            DesktopSectionHeader(title: title)
            DesktopHomePagingShelf(
                items: songs,
                cardWidth: layout.cardWidth,
                spacing: Metrics.mediaSpacing,
                visibleItemCount: layout.visibleItemCount,
                trailingOverlayInset: trailingOverlayInset
            ) { song in
                DesktopMediaCard(
                    title: song.name,
                    subtitle: song.artistText,
                    artworkURL: song.album?.artworkURL,
                    action: { model.ui.navigate(to: .song(song.id)) },
                    playAction: {
                        Task { await model.player.play(song, in: songs) }
                    }
                )
            }
        }
    }

    private func playlistSection(
        title: String, playlists: [Playlist],
        layout: Metrics.ShelfLayout,
        trailingOverlayInset: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            DesktopSectionHeader(title: title)
            DesktopHomePagingShelf(
                items: playlists,
                cardWidth: layout.cardWidth,
                spacing: Metrics.mediaSpacing,
                visibleItemCount: layout.visibleItemCount,
                trailingOverlayInset: trailingOverlayInset
            ) { playlist in
                DesktopMediaCard(
                    title: playlist.name,
                    subtitle: playlist.creator?.nickname ?? playlist.copywriter,
                    artworkURL: playlist.artworkURL,
                    playCount: playlist.playCount,
                    showsPlayCount: model.settings.showPlayCount,
                    action: { model.ui.navigate(to: .playlist(playlist.id)) },
                    playAction: { play(playlist) }
                )
            }
        }
    }

    private func albumSection(
        layout: Metrics.ShelfLayout,
        trailingOverlayInset: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            DesktopSectionHeader(
                title: L10n.string("ui.albums.new.title"),
                trailingTitle: L10n.string("ui.common.view_all")
            ) {
                model.ui.navigate(to: .releases)
            }
            DesktopHomePagingShelf(
                items: Array(model.home.newAlbums.prefix(12)),
                cardWidth: layout.cardWidth,
                spacing: Metrics.mediaSpacing,
                visibleItemCount: layout.visibleItemCount,
                trailingOverlayInset: trailingOverlayInset
            ) { album in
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

    private func podcastProgramSection(
        title: String, programs: [PodcastProgram],
        layout: Metrics.ShelfLayout,
        trailingOverlayInset: CGFloat
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            DesktopSectionHeader(
                title: title,
                trailingTitle: L10n.string("ui.navigation.podcasts")
            ) {
                model.ui.selection = .radio
            }
            DesktopHomePagingShelf(
                items: programs,
                cardWidth: layout.cardWidth,
                spacing: Metrics.mediaSpacing,
                visibleItemCount: layout.visibleItemCount,
                trailingOverlayInset: trailingOverlayInset
            ) { program in
                DesktopMediaCard(
                    title: program.name,
                    subtitle: program.radio.name,
                    artworkURL: program.artworkURL,
                    action: { model.ui.navigate(to: .podcast(program.radio.id)) },
                    playAction: program.playbackSong.map { song in
                        { Task { await model.player.play(song) } }
                    }
                )
            }
        }
    }

    private func play(_ playlist: Playlist) {
        Task {
            guard let detail = try? await model.api.playlist(
                id: playlist.id,
                trackLimit: nil
            ) else { return }
            model.library.recordCollectionPlayback(.playlist(detail))
            await model.player.playAll(detail.tracks, sourceID: detail.id)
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
