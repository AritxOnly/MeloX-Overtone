import SwiftUI

enum SongDetailSection: String, CaseIterable {
    case credits
    case wiki

    var title: LocalizedStringKey {
        switch self {
        case .credits: "ui.song.credits.title"
        case .wiki: "ui.song.wiki.title"
        }
    }

    var systemImage: String {
        switch self {
        case .credits: "person.2"
        case .wiki: "book"
        }
    }
}

struct SongDetailMenuActions: View {
    let open: (SongDetailSection) -> Void

    var body: some View {
        ForEach(SongDetailSection.allCases, id: \.self) { section in
            Button(section.title, systemImage: section.systemImage) { open(section) }
        }
    }
}

struct SongDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(NeteaseAPI.self) private var api
    @Environment(PlayerStore.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(DownloadStore.self) private var downloads
    @Environment(AppSettings.self) private var settings
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let showsDismissButton: Bool
    @State private var selection: SongDetailSection
    @State private var showsLyrics = false
    @State private var song: Song
    @State private var lyricPayload: NeteaseLyricPayload?
    @State private var parsedLyrics: [LyricLine] = []
    @State private var isLoadingLyrics = true
    @State private var wiki: SongWiki?
    @State private var wikiPhase: LoadingPhase = .loading
    @State private var wikiRevision = 0
    @State private var wikiRequest = UUID()
    @State private var metadataRequest = UUID()
    @State private var artistAvatars: [Int: URL] = [:]
    @State private var presentedSheet: SongDetailSheet?

    init(song: Song, initialSection: SongDetailSection = .credits, showsDismissButton: Bool = false) {
        self.showsDismissButton = showsDismissButton
        _song = State(initialValue: song)
        _selection = State(initialValue: initialSection)
    }

    var body: some View {
        List {
            heroSection
            switch selection {
            case .credits:
                creditsSections
                albumSection
            case .wiki:
                wikiSections
            }
        }
        .listStyle(.insetGrouped)
        .refreshable {
            async let metadata: Void = loadMetadata()
            await loadWiki()
            await metadata
        }
        .navigationDestination(isPresented: $showsLyrics) {
            SongLyricsReaderView(
                song: song,
                lyrics: parsedLyrics,
                isPureMusic: lyricPayload?.isPureMusic == true,
                isLoading: isLoadingLyrics
            )
        }
        .navigationTitle("ui.song.information")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsDismissButton {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .tint(.primary)
                    .accessibilityLabel("ui.common.close")
                }
            }

            ToolbarItem(placement: .topBarTrailing) {
                moreMenu
            }
        }
        .sheet(item: $presentedSheet) { sheet in
            switch sheet {
            case .comments(let selectedSong):
                SongCommentsSheet(song: selectedSong)
            case .addToPlaylist(let selectedSong):
                AddToPlaylistSheet(song: selectedSong)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
        .task(id: song.id) {
            await loadMetadata()
        }
        .task(id: wikiRevision) {
            await loadWiki()
        }
        .alert(
            "ui.error.favorite_failed",
            isPresented: Binding(
                get: { library.errorMessage != nil },
                set: { if !$0 { library.clearError() } }
            )
        ) {
            Button("ui.common.ok", role: .cancel) {
                library.clearError()
            }
        } message: {
            Text(library.errorMessage ?? L10n.string("ui.common.unknown_error"))
        }
    }

    private var heroSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 16) {
                SongCreditsHeaderView(song: song)
                Picker("ui.song.information", selection: $selection) {
                    ForEach(SongDetailSection.allCases, id: \.self) { section in
                        Text(section.title).tag(section)
                    }
                }
                .pickerStyle(.segmented)

                if selection == .credits {
                    creditActions
                }
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private var creditActions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        let currentSong = player.currentSong?.id == song.id
        let playing = currentSong && player.isPlaying
        return layout {
            Button {
                if currentSong {
                    player.togglePlayback()
                } else {
                    Task { await player.play(song, in: [song]) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .accessibilityHidden(true)
                    Text(playing ? L10n.string("ui.common.pause") : L10n.string("ui.common.play"))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color.accentColor, in: Capsule())
                .contentShape(Capsule())
            }

            Button {
                showsLyrics = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "quote.bubble")
                        .accessibilityHidden(true)
                    Text("ui.song.credits.view_lyrics")
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(uiColor: .systemGray5), in: Capsule())
                .contentShape(Capsule())
            }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var wikiSections: some View {
        if let wiki, !wiki.isEmpty {
            SongWikiSections(wiki: wiki)
        }
        switch wikiPhase {
        case .loading:
            if wiki?.isEmpty != false {
                Section { ProgressView("ui.song.wiki.loading") }
            }
        case .loaded:
            if wiki?.isEmpty != false {
                ContentUnavailableView(
                    "ui.song.wiki.empty",
                    systemImage: "book",
                    description: Text("ui.song.wiki.empty.message")
                )
                .listRowBackground(Color.clear)
            }
        case .failed(let message):
            ContentUnavailableView {
                Label("ui.song.wiki.refresh_failed", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("ui.common.retry") { wikiRevision += 1 }
            }
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var creditsSections: some View {
        let sections = creditSections
        if sections.isEmpty {
            if isLoadingLyrics || wikiPhase == .loading {
                Section { ProgressView("ui.song.loading") }
            } else {
                ContentUnavailableView("ui.song.credits.empty", systemImage: "person.2")
                    .listRowBackground(Color.clear)
            }
        }
        ForEach(sections) { section in
            Section {
                ForEach(section.people) { person in
                    SongCreditRowView(person: person)
                }
            } header: {
                Text(section.title)
                    .font(.headline)
                    .textCase(nil)
            }
        }
    }

    @ViewBuilder
    private var albumSection: some View {
        if let album = song.album {
            Section {
                NavigationLink(value: MusicRoute.album(album)) {
                    HStack(spacing: 12) {
                        ArtworkImage(url: album.artworkURL, cornerRadius: 8)
                            .frame(width: 44, height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(album.name)
                                .font(.body.weight(.medium))
                                .lineLimit(1)
                            if let publishTime = song.publishTime ?? album.publishTime,
                               publishTime > 0 {
                                Text(
                                    Date(timeIntervalSince1970: publishTime / 1_000),
                                    format: .dateTime.year().month().day()
                                )
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .musicMatchedTransitionSource(for: MusicRoute.album(album))
            } header: {
                Text("ui.common.album")
                    .font(.headline)
                    .textCase(nil)
            }
        }
    }

    private var moreMenu: some View {
        Menu {
            if !song.isPodcastProgram {
                Button {
                    library.toggle(song: song)
                } label: {
                    Label(
                        library.contains(song: song)
                            ? L10n.string("ui.song.unlike")
                            : L10n.string("ui.song.like"),
                        systemImage: library.contains(song: song) ? "star.fill" : "star"
                    )
                }
            }

            Button {
                Task { await player.playNext(song) }
            } label: {
                Label(
                    "ui.player.play_next",
                    systemImage: "text.line.first.and.arrowtriangle.forward"
                )
            }

            Button {
                presentedSheet = .addToPlaylist(song)
            } label: {
                Label("ui.playlists.add_to", systemImage: "text.badge.plus")
            }

            if settings.isContentFeatureEnabled(.downloads) {
                downloadMenuContent
            }

            Divider()

            Button {
                presentedSheet = .comments(song)
            } label: {
                Label("ui.comments.view", systemImage: "bubble.left.and.bubble.right")
            }

            if let album = song.album {
                NavigationLink(value: MusicRoute.album(album)) {
                    Label(
                        L10n.format("ui.album.go_to", album.name),
                        systemImage: "square.stack"
                    )
                }
            }

            Divider()

            Menu {
                NeteaseShareMenuContent(resource: .song(song))
            } label: {
                Label("ui.song.share", systemImage: "square.and.arrow.up")
            }
        } label: {
            MusicToolbarSymbol(systemName: "ellipsis")
        }
        .tint(.primary)
        .accessibilityLabel("ui.common.more")
    }

    @ViewBuilder
    private var downloadMenuContent: some View {
        if downloads.isDownloading(songID: song.id) {
            Button {
                downloads.cancel(songID: song.id)
            } label: {
                Label("ui.downloads.cancel", systemImage: "xmark.circle")
            }
        } else if downloads.contains(songID: song.id) {
            Button(role: .destructive) {
                downloads.remove(songID: song.id)
            } label: {
                Label("ui.downloads.delete", systemImage: "trash")
            }
        } else {
            Menu {
                ForEach(MusicQuality.allCases) { quality in
                    Button(quality.title) {
                        downloads.start(song, quality: quality)
                    }
                }
            } label: {
                Label("ui.downloads.download_song", systemImage: "arrow.down.circle")
            }
        }
    }

    private var creditSections: [SongCreditSection] {
        SongCreditsBuilder.build(
            song: song,
            lyricPayload: lyricPayload,
            wiki: wiki,
            artistAvatars: artistAvatars
        )
    }

    private func loadWiki() async {
        let request = UUID()
        wikiRequest = request
        wikiPhase = .loading
        do {
            let result = try await api.songWiki(id: song.id)
            guard !Task.isCancelled, wikiRequest == request else { return }
            wiki = result
            wikiPhase = .loaded
        } catch {
            guard !Task.isCancelled, wikiRequest == request else { return }
            wikiPhase = .failed(error.localizedDescription)
        }
    }

    private func loadMetadata() async {
        let request = UUID()
        metadataRequest = request
        let currentSongID = song.id
        isLoadingLyrics = true

        async let detailTask: Song? = try? api.songDetails(ids: [currentSongID]).first
        async let lyricsTask: NeteaseLyricPayload? = try? api.neteaseLyrics(id: currentSongID)

        let detailedSong = await detailTask
        guard !Task.isCancelled, metadataRequest == request else { return }
        if let detailedSong {
            song = detailedSong
        }

        let loadedPayload = await lyricsTask
        guard !Task.isCancelled, metadataRequest == request else { return }
        if let loadedPayload {
            lyricPayload = loadedPayload
            parsedLyrics = LyricParser.parse(
                yrc: loadedPayload.yrc ?? "",
                lrc: loadedPayload.lrc ?? "",
                translatedYRC: loadedPayload.translatedYRC ?? "",
                translatedLRC: loadedPayload.translatedLRC ?? "",
                romanizedYRC: loadedPayload.romanizedYRC ?? "",
                romanizedLRC: loadedPayload.romanizedLRC ?? ""
            )
        }
        isLoadingLyrics = false

        await loadArtistAvatars(request: request)
    }

    private func loadArtistAvatars(request: UUID) async {
        let artistsNeedingAvatar = song.artists
            .filter { $0.id > 0 && $0.artworkURL == nil && artistAvatars[$0.id] == nil }
            .prefix(5)
        guard !artistsNeedingAvatar.isEmpty else { return }

        await withTaskGroup(of: (Int, URL?).self) { group in
            for artist in artistsNeedingAvatar {
                group.addTask { @MainActor in
                    let headInfo = try? await api.artistHeadInfo(id: artist.id)
                    return (artist.id, headInfo?.avatarURL)
                }
            }
            for await (artistID, url) in group {
                guard !Task.isCancelled, metadataRequest == request else { return }
                if let url {
                    artistAvatars[artistID] = url
                }
            }
        }
    }
}

private enum SongDetailSheet: Identifiable {
    case comments(Song)
    case addToPlaylist(Song)

    var id: String {
        switch self {
        case .comments(let song):
            "comments-\(song.id)"
        case .addToPlaylist(let song):
            "add-to-playlist-\(song.id)"
        }
    }
}
