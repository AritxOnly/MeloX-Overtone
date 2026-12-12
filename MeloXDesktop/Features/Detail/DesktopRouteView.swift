import SwiftUI

struct DesktopRouteView: View {
    @Environment(DesktopAppModel.self) private var model
    let route: DesktopRoute

    var body: some View {
        switch route {
        case .album(let id):
            DesktopAlbumDetailView(albumID: id)
        case .artist(let id):
            DesktopArtistDetailView(artistID: id)
                .id(id)
        case .artistCatalog(let id, let name, let kind):
            DesktopArtistCatalogView(artistID: id, artistName: name, kind: kind)
                .id(route)
        case .listeningRank(let id):
            DesktopListeningRankView(userID: id)
        case .profile(let profile):
            DesktopProfileView(profile: profile)
        case .activity(let feed):
            DesktopInboxActivityView(feed: feed)
        case .conversation(let contact):
            DesktopConversationPane(contact: contact)
                .onAppear { model.ui.isConversationOpen = true }
                .onDisappear { model.ui.isConversationOpen = false }
        case .playlistCategory(let category):
            DesktopDiscoveryView(initialCategory: category)
        case .releases:
            DesktopReleasesView()
        case .dailySongs:
            DesktopPersonalizedPlaylistView(kind: .dailySongs)
        case .privateRoaming:
            DesktopPersonalizedPlaylistView(kind: .privateRoaming)
        case .playlist(let id):
            DesktopPlaylistDetailView(playlistID: id)
        case .podcast(let id):
            DesktopPodcastDetailView(podcastID: id)
        case .podcastCategory(let id, let title):
            DesktopPodcastCategoryView(categoryID: id, title: title)
        case .section(let section):
            DesktopSectionContentView(section: section)
        case .similarSongs(let songID):
            DesktopPersonalizedPlaylistView(
                kind: .similarSongs(seedSongID: songID)
            )
        case .song(let id):
            DesktopSongDetailView(songID: id)
        }
    }
}

struct DesktopCollectionSupplementaryAction {
    let title: String
    let systemImage: String
    var isRunning = false
    var isDisabled = false
    let action: () -> Void
}

struct DesktopCollectionHeader: View {
    let artworkURL: URL?
    let kind: String
    let title: String
    var subtitle: String? = nil
    var artists: [Artist] = []
    var album: Album? = nil
    var linksEnabled = true
    let metadata: String?
    let description: String?
    let songs: [Song]
    let sourceID: Int?
    var isFavorite = false
    var favoriteAction: (() -> Void)?
    var shareURL: URL?
    var artworkSystemImage: String?
    var artworkTint: Color = .red
    var downloadAll: (() async -> Void)?
    var collectionTrackIDs: [Int]?
    var supplementaryAction: DesktopCollectionSupplementaryAction?
    var onPlayAll: ((Bool) async -> Void)?
    var toolsInToolbar = false

    @Environment(DesktopAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDescriptionExpanded = false

    var body: some View {
        HStack(alignment: .center, spacing: 32) {
            artworkContent
                .frame(width: 268, height: 268)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            details
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var artworkContent: some View {
        if let artworkSystemImage {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(artworkTint.opacity(0.14))
                Image(systemName: artworkSystemImage)
                    .font(.system(size: 92, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(artworkTint)
            }
            .clipShape(.rect(cornerRadius: 11, style: .continuous))
        } else {
            DesktopArtworkView(url: artworkURL, cornerRadius: 7)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Spacer(minLength: 4)
            Text(title).font(.system(size: 25, weight: .bold)).lineLimit(2)
            if !artists.isEmpty || album != nil {
                DesktopMusicCredits(artists: artists, album: album, linksEnabled: linksEnabled, color: .primary)
                    .font(.system(size: 24)).lineLimit(2)
            } else if let subtitle, !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 24)).lineLimit(2)
            }
            Text([kind, metadata].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 6)
            descriptionView
            if description?.isEmpty == false { Spacer(minLength: 4) }
            actions
        }
        .frame(minHeight: 268)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var descriptionView: some View {
        if let description, !description.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(description)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(isDescriptionExpanded ? nil : 3)
                    .textSelection(.enabled)

                if description.count > 120 || description.contains("\n") {
                    Button(
                        isDescriptionExpanded
                            ? L10n.string("ui.common.collapse")
                            : L10n.string("ui.common.more")
                    ) {
                        withAnimation(
                            reduceMotion ? nil : .smooth(duration: 0.24)
                        ) {
                            isDescriptionExpanded.toggle()
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(model.settings.accent.color)
                }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button("ui.player.shuffle", systemImage: "shuffle") {
                Task {
                    if let onPlayAll {
                        await onPlayAll(true)
                    } else {
                        await model.player.playAll(
                            songs.shuffled(),
                            sourceID: sourceID
                        )
                    }
                }
            }
            .labelStyle(.iconOnly)
            .buttonBorderShape(.circle)
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(songs.isEmpty)

            Button {
                Task {
                    if let onPlayAll {
                        await onPlayAll(false)
                    } else {
                        await model.player.playAll(songs, sourceID: sourceID)
                    }
                }
            } label: {
                Label("ui.common.play", systemImage: "play.fill").frame(minWidth: 82)
            }
            .buttonBorderShape(.capsule)
            .tint(.primary)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(songs.isEmpty)

            if let supplementaryAction {
                Button(action: supplementaryAction.action) {
                    Label {
                        Text(supplementaryAction.title)
                    } icon: {
                        if supplementaryAction.isRunning {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: supplementaryAction.systemImage)
                        }
                    }
                }
                .buttonStyle(.bordered)
                .disabled(
                    supplementaryAction.isDisabled
                        || supplementaryAction.isRunning
                )
            }

            if let favoriteAction {
                Button(action: favoriteAction) {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.bordered)
                .help(
                    isFavorite
                        ? L10n.string("ui.desktop.collection.unfavorite")
                        : L10n.string("ui.desktop.collection.favorite")
                )
            }

            if !toolsInToolbar {
                DesktopCollectionTools(shareURL: shareURL, songs: songs, collectionTrackIDs: collectionTrackIDs, downloadAll: downloadAll)
            }
        }
    }
}

struct DesktopCollectionTools: View {
    @Environment(DesktopAppModel.self) private var model
    let shareURL: URL?
    let songs: [Song]
    var collectionTrackIDs: [Int]?
    var downloadAll: (() async -> Void)?

    var body: some View {
        Group {
            if let shareURL {
                ShareLink(item: shareURL) { Image(systemName: "square.and.arrow.up") }
                    .buttonStyle(.bordered)
                    .help(L10n.string("ui.common.share"))
            }
            if model.settings.isContentFeatureEnabled(.downloads) {
                let ids = Set(collectionTrackIDs ?? songs.map(\.id))
                let completed = model.downloads.downloads.filter { ids.contains($0.id) }.count
                let active = model.downloads.activeDownloads.values.filter { ids.contains($0.id) }
                Button {
                    Task {
                        if let downloadAll { await downloadAll() }
                        else { model.downloads.start(songs, quality: model.settings.quality) }
                    }
                } label: {
                    if !active.isEmpty {
                        let fraction = active.compactMap(\.fractionCompleted).reduce(0, +)
                        ProgressView(value: (Double(completed) + fraction) / Double(max(ids.count, 1)))
                            .progressViewStyle(.circular).controlSize(.small)
                    } else {
                        Image(systemName: completed == ids.count && !ids.isEmpty ? "checkmark.circle" : "arrow.down.circle")
                    }
                }.buttonStyle(.bordered).disabled(ids.isEmpty || completed == ids.count || !active.isEmpty)
                    .accessibilityLabel("ui.desktop.collection.download_all")
                    .help(L10n.string("ui.desktop.collection.download_all"))
            }
        }
    }
}

struct DesktopCollectionTrackList: View {
    let songs: [Song]
    let sourceID: Int?
    var showsArtwork = false
    var showsAlbumColumn = true
    var usesTrackNumbers = false
    var groupsByDisc = false
    var footer: (() -> AnyView)? = nil
    var onRemoveSong: ((Song) -> Void)?
    var onPlaySong: ((Song) async -> Void)?
    var highlightedSongID: Int?

    var body: some View {
        let entries = makeEntries()
        let discGroups = groupsByDisc
            ? makeDiscGroups(from: entries)
            : []

        Group {
            if groupsByDisc, discGroups.count > 1 {
                ForEach(discGroups) { group in
                    Text(L10n.format("ui.desktop.collection.disc", group.id))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(
                            .top,
                            group.id == discGroups.first?.id ? 0 : 18
                        )
                        .padding(.horizontal, 12)
                        .padding(.bottom, 5)

                    ForEach(group.entries) { entry in
                        row(entry)
                    }
                }
            } else {
                ForEach(entries) { entry in
                    row(entry)
                }
            }

            if let footer {
                footer()
            }
        }
    }

    @ViewBuilder
    private func row(_ entry: TrackEntry) -> some View {
        DesktopTrackRow(
            song: entry.song,
            index: entry.index,
            songs: songs,
            sourceID: sourceID,
            showsArtwork: showsArtwork,
            showsAlbumColumn: showsAlbumColumn,
            displayNumber: usesTrackNumbers
                ? String(entry.song.trackNumber ?? entry.index + 1)
                : nil,
            onRemoveSong: onRemoveSong,
            onPlaySong: onPlaySong,
            isHighlighted: entry.id == highlightedSongID
        )
        .id(entry.id)
    }

    private func makeEntries() -> [TrackEntry] {
        Array(songs.enumerated()).map {
            TrackEntry(index: $0.offset, song: $0.element)
        }
    }

    private func makeDiscGroups(
        from entries: [TrackEntry]
    ) -> [DiscGroup] {
        var order: [String] = []
        var values: [String: [TrackEntry]] = [:]

        for entry in entries {
            let key = normalizedDisc(entry.song.disc)
            if values[key] == nil {
                order.append(key)
                values[key] = []
            }
            values[key, default: []].append(entry)
        }

        return order.map {
            DiscGroup(id: $0, entries: values[$0] ?? [])
        }
    }

    private func normalizedDisc(_ value: String?) -> String {
        guard let value else { return "1" }
        let digits = value.filter(\.isNumber)
        if let number = Int(digits) {
            return String(number)
        }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? "1" : normalized
    }

    private struct TrackEntry: Identifiable {
        let index: Int
        let song: Song

        var id: Int { song.id }
    }

    private struct DiscGroup: Identifiable, Equatable {
        let id: String
        let entries: [TrackEntry]

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.id == rhs.id
        }
    }
}

struct DesktopDetailLoadingView: View {
    let message: String

    var body: some View {
        Color.clear
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .desktopLoadingStatus(message, isPresented: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
    }
}

struct DesktopDetailErrorView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("ui.error.music_content_load_failed", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("ui.common.retry", action: retry)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}


struct DesktopCollectionSurface: ViewModifier {
    let artworkURL: URL?
    @State private var palette: ArtworkDetailPalette?
    @Environment(\.colorScheme) private var systemScheme

    func body(content: Content) -> some View {
        let source = palette?.sourceRGB
        let prefersDark = source.map { ($0.x * 0.2126 + $0.y * 0.7152 + $0.z * 0.0722) < 0.84 } ?? (systemScheme == .dark)
        let rgb = source.map { prefersDark ? $0 * 0.19 + SIMD3(repeating: 0.035) : $0 * 0.88 }
        let surface = rgb.map { Color(red: $0.x, green: $0.y, blue: $0.z) } ?? Color(nsColor: .textBackgroundColor)
        let scheme: ColorScheme = prefersDark ? .dark : .light
        content
            .background(surface.ignoresSafeArea())
            .environment(\.colorScheme, scheme)
            .task(id: artworkURL) {
                let value = await ArtworkAccentColorProvider.shared.detailPalette(for: artworkURL)
                if !Task.isCancelled { palette = value }
            }
    }
}
