import SwiftUI

struct DesktopAlbumDetailView: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let albumID: Int

    @State private var album: Album?
    @State private var songs: [Song] = []
    @State private var isSubscribed = false
    @State private var isChangingSubscription = false
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var operationError: String?
    @State private var query = ""
    @State private var trackLocator = DesktopCollectionTrackLocator()

    var body: some View {
        Group {
            if let album {
                ScrollViewReader { proxy in
                    List {
                        DesktopCollectionHeader(
                            artworkURL: album.artworkURL,
                            kind: album.type ?? L10n.string("ui.common.album"),
                            title: album.name,
                            subtitle: album.artistText,
                            metadata: metadata(album),
                            description: album.albumDescription,
                            songs: songs,
                            sourceID: album.id,
                            isFavorite: isSubscribed,
                            favoriteAction: toggleSubscription,
                            shareURL: URL(
                                string: "https://music.163.com/#/album?id=\(album.id)"
                            ),
                            onPlayAll: { shuffled in
                                model.library.recordCollectionPlayback(.album(album))
                                if shuffled { await model.player.playAll(songs.shuffled(), sourceID: album.id) }
                                else { await model.player.playAlbum(songs, id: album.id) }
                            },
                            toolsInToolbar: true
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 40, bottom: 22, trailing: 36))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)

                        let filtered = filterMusicCollectionTracks(songs, query: query)
                        if filtered.isEmpty && !query.isEmpty {
                            ContentUnavailableView.search(text: query)
                        }
                        DesktopCollectionTrackList(
                            songs: filtered,
                            sourceID: album.id,
                            showsAlbumColumn: false,
                            usesTrackNumbers: true,
                            groupsByDisc: true,
                            onPlaySong: { song in
                                model.library.recordCollectionPlayback(.album(album))
                                await model.player.playAlbum(songs, id: album.id, startingAt: song)
                            },
                            highlightedSongID: trackLocator.highlightedSongID
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 32, bottom: 0, trailing: 32))
                        .listRowBackground(Color.clear)
                        VStack(alignment: .leading, spacing: 3) {
                            if let date = album.publishTime {
                                Text(Date(timeIntervalSince1970: date / 1000).formatted(.dateTime.year().month().day().locale(L10n.locale)))
                            }
                            Text(L10n.format("ui.common.song_count", songs.count))
                        }
                        .font(.caption).foregroundStyle(.secondary)
                        .listRowInsets(EdgeInsets(top: 18, leading: 36, bottom: 24, trailing: 36))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .modifier(DesktopCollectionSurface(artworkURL: album.artworkURL))
                    .toolbar {
                        ToolbarItemGroup {
                            DesktopCollectionTools(shareURL: URL(string: "https://music.163.com/#/album?id=\(album.id)"), songs: songs)
                            if currentSongID != nil {
                                Button(
                                    L10n.string("ui.collection.locate_playing"),
                                    systemImage: "scope"
                                ) {
                                    if let currentSongID {
                                        trackLocator.locate(currentSongID)
                                    }
                                }
                                .labelStyle(.iconOnly)
                                .disabled(currentSongID == nil || isLoading)
                                .help(L10n.string("ui.collection.locate_playing"))
                            }
                        }
                    }
                    .task(id: trackLocator.request) {
                        await trackLocator.scroll(using: proxy, reduceMotion: reduceMotion)
                    }
                }
            } else if isLoading {
                DesktopDetailLoadingView(message: L10n.string("ui.album.loading"))
            } else {
                DesktopDetailErrorView(message: errorMessage ?? L10n.string("ui.error.unknown")) {
                    Task { await load() }
                }
            }
        }
        .navigationTitle("")
        .searchable(text: $query, placement: .toolbar, prompt: "ui.album.search_prompt")
        .task(id: albumID) { await load() }
        .animation(
            reduceMotion ? nil : .smooth(duration: 0.30),
            value: isLoading
        )
        .alert(
            L10n.string("ui.error.favorite_failed"),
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

    private var currentSongID: Int? {
        guard let id = model.player.currentSong?.id,
              filterMusicCollectionTracks(songs, query: query).contains(where: { $0.id == id }) else { return nil }
        return id
    }

    private func load() async {
        trackLocator.reset()
        isLoading = true
        errorMessage = nil
        do {
            let detail = try await model.api.album(id: albumID)
            album = detail.0
            songs = detail.1
            let dynamicSubscription = (
                try? await model.api.albumSubscriptionStatus(id: albumID)
            ) ?? false
            isSubscribed = model.library.contains(album: detail.0)
                || detail.0.isSubscribed
                || dynamicSubscription
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    private func toggleSubscription() {
        guard !isChangingSubscription, let album else { return }
        Task {
            let requested = !isSubscribed
            let previous = isSubscribed
            isChangingSubscription = true
            isSubscribed = requested
            defer { isChangingSubscription = false }
            do {
                try await model.library.setAlbumSubscribed(
                    album,
                    isSubscribed: requested
                )
            } catch {
                isSubscribed = previous
                operationError = error.localizedDescription
            }
        }
    }

    private func metadata(_ album: Album) -> String {
        var values: [String] = []
        if let publishTime = album.publishTime {
            values.append(
                Date(timeIntervalSince1970: publishTime / 1_000).formatted(
                    .dateTime.year().locale(L10n.locale)
                )
            )
        }
        if let size = album.size { values.append(L10n.format("ui.common.song_count", size)) }
        values.append(model.settings.quality.title)
        return L10n.joined(
            values,
            separatorKey: "ui.common.metadata_separator"
        )
    }
}
