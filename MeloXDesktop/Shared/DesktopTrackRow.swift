import SwiftUI

struct DesktopTrackRow: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let song: Song
    let index: Int
    let songs: [Song]
    var sourceID: Int?
    var showsArtwork = false
    // Default to compact metadata with artwork; collections can opt in.
    var showsAlbumColumn: Bool? = nil
    var displayNumber: String?
    var onRemoveSong: ((Song) -> Void)?
    var onPlaySong: ((Song) async -> Void)?
    var isHighlighted = false
    var shelf = false

    @State private var isHovered = false
    @State private var showsPlaylistCreation = false
    @State private var playlistError: String?

    private var isCurrent: Bool {
        model.player.currentSong?.id == song.id
    }

    private var subtitle: String {
        guard let source = song.musicSource,
              let provider = MusicSourceLibrary.shared.packages.first(where: { $0.id == source.packageID }) else { return song.artistText }
        return [song.artistText, provider.manifest.name].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 8) {
            if showsArtwork {
                Button { Task { await playSong() } } label: {
                    DesktopArtworkView(url: song.album?.artworkURL, cornerRadius: 4)
                        .frame(width: 40, height: 40)
                        .overlay {
                            if isHovered || isCurrent {
                                Image(systemName: isCurrent && model.player.isPlaying ? "waveform" : "play.fill")
                                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isCurrent && model.player.isPlaying && !reduceMotion)
                                    .foregroundStyle(.white).shadow(radius: 2)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.format("ui.common.play_named", song.name))
            } else {
                Button { Task { await playSong() } } label: {
                    Group {
                        if isHovered || isCurrent {
                            Image(systemName: isCurrent && model.player.isPlaying ? "waveform" : "play.fill")
                                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: isCurrent && model.player.isPlaying && !reduceMotion)
                        } else {
                            Text(displayNumber ?? L10n.integer(index + 1))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(isCurrent ? model.settings.accent.color : .secondary)
                    .frame(width: 22)
                }
                .buttonStyle(.plain)
                .help(L10n.format("ui.common.play_named", song.name))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(song.name)
                    .font(.system(size: 13.5, weight: isCurrent ? .semibold : .regular))
                    .foregroundStyle(isCurrent ? model.settings.accent.color : .primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if showsArtwork {
                    Group {
                        if showsAlbumColumn == true, let album = song.album {
                            DesktopMusicCredits(album: album, linksEnabled: !song.isPodcastProgram)
                        } else if song.musicSource != nil {
                            Text(subtitle)
                        } else {
                            DesktopMusicCredits(artists: song.artists, linksEnabled: !song.isPodcastProgram)
                        }
                    }.font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            Spacer(minLength: 12)

            if showsAlbumColumn ?? !showsArtwork {
                DesktopMusicCredits(artists: showsArtwork ? song.artists : [], album: showsArtwork ? nil : song.album, linksEnabled: !song.isPodcastProgram)
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .frame(maxWidth: 180, alignment: .leading)
            }

            if !shelf {
                Text(song.durationText)
                    .font(.system(size: 12).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
            }
            songMenu
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: showsArtwork ? 52 : 44)
        .background(
            isHighlighted
                ? model.settings.accent.color.opacity(0.16)
                : isHovered ? Color.primary.opacity(0.045) : .clear,
            in: .rect(cornerRadius: 8)
        )
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .animation(
            reduceMotion ? nil : .easeOut(duration: 0.16),
            value: isHovered
        )
        .onTapGesture(count: 2) {
            Task {
                await playSong()
            }
        }
        .contextMenu { songMenuContent }
        .sheet(isPresented: $showsPlaylistCreation) {
            PlaylistCreationSheet { name, isPrivate in
                try await model.library.createPlaylist(name: name, isPrivate: isPrivate)
            }
        }
        .alert("ui.playlists.add_failed", isPresented: Binding(
            get: { playlistError != nil },
            set: { if !$0 { playlistError = nil } }
        )) {
            Button("ui.common.ok", role: .cancel) { playlistError = nil }
        } message: {
            Text(playlistError ?? "")
        }
    }

    private func playSong() async {
        if let onPlaySong {
            await onPlaySong(song)
        } else {
            await model.player.play(song, in: songs, sourceID: sourceID)
        }
    }

    private var songMenu: some View {
        Menu {
            songMenuContent
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 28, height: 28)
                .contentShape(.circle)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var songMenuContent: some View {
        DesktopSongActions(song: song, onRemoveSong: onRemoveSong,
                           showsPlaylistCreation: $showsPlaylistCreation, playlistError: $playlistError)
    }
}

struct DesktopSongActions: View {
    @Environment(DesktopAppModel.self) private var model
    let song: Song
    var onRemoveSong: ((Song) -> Void)?
    @Binding var showsPlaylistCreation: Bool
    @Binding var playlistError: String?

    var body: some View {
        Button("ui.player.play_next", systemImage: "text.line.first.and.arrowtriangle.forward") {
            Task { await model.player.playNext(song) }
        }
        Button("ui.player.add_to_queue", systemImage: "text.badge.plus") {
            model.player.addToPlaybackQueue(song)
        }

        if song.musicSource == nil && song.id > 0 { catalogActions }
    }

    @ViewBuilder private var catalogActions: some View {
        Menu("ui.playlists.add_to", systemImage: "text.badge.plus") {
            Button("ui.playlists.create.title", systemImage: "plus") { showsPlaylistCreation = true }
                .disabled(!model.library.isLoggedIn)
            Divider()
            if model.library.ownedPlaylists.isEmpty {
                Text("ui.playlists.none_available")
            } else {
                ForEach(model.library.ownedPlaylists) { playlist in
                    Button(playlist.name) {
                        Task {
                            do {
                                try await model.library.add(song: song, to: playlist)
                            } catch {
                                playlistError = error.localizedDescription
                            }
                        }
                    }
                }
            }
        }

        if let onRemoveSong {
            Button("ui.playlists.remove_song", systemImage: "minus.circle", role: .destructive) {
                onRemoveSong(song)
            }
        }

        Divider()
        Button(
            model.library.contains(song: song)
                ? L10n.string("ui.song.unlike")
                : L10n.string("ui.song.like"),
            systemImage: model.library.contains(song: song) ? "star.fill" : "star"
        ) {
            model.library.toggle(song: song)
        }
        if model.settings.isContentFeatureEnabled(.downloads) {
            if model.downloads.isDownloading(songID: song.id) {
                Button("ui.downloads.cancel", systemImage: "xmark.circle") {
                    model.downloads.cancel(songID: song.id)
                }
            } else if model.downloads.contains(songID: song.id) {
                Button("ui.downloads.delete", systemImage: "trash", role: .destructive) {
                    model.downloads.remove(songID: song.id)
                }
            } else {
                Button("ui.common.download", systemImage: "arrow.down.circle") {
                    model.downloads.start(song, quality: model.settings.quality)
                }
            }
        }

        Divider()
        Button("ui.song.view_information", systemImage: "info.circle") {
            model.ui.navigate(to: .song(song.id))
        }
        if let artist = song.artists.first {
            Button("ui.artist.go_to_generic", systemImage: "music.mic") {
                model.ui.navigate(to: .artist(artist.id))
            }
        }
        if let album = song.album {
            Button("ui.common.album", systemImage: "square.stack") {
                model.ui.navigate(to: .album(album.id))
            }
        }

        if let url = URL(string: "https://music.163.com/#/song?id=\(song.id)") {
            ShareLink(item: url) {
                Label("ui.common.share", systemImage: "square.and.arrow.up")
            }
        }
    }
}
