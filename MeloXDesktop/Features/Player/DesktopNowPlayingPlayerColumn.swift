import SwiftUI

struct DesktopNowPlayingPlayerColumn: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    let layout: DesktopNowPlayingLayout
    let tint: Color
    let isActive: Bool

    let showsMotionArtwork: Bool
    let canToggleArtwork: Bool
    let artworkAction: () -> Void
    @AppStorage("motionArtworkEnabled") private var motionEnabled = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var motionURL: URL?

    var body: some View {
        let elementScale = layout.elementScale

        VStack(alignment: .leading, spacing: 0) {
            Button(action: artworkAction) {
                DesktopNowPlayingArtwork(
                    artworkURL: model.player.currentSong?.album?.artworkURL,
                    songName: model.player.currentSong?.name,
                    pausedSize: layout.artworkSize,
                    isPlaying: model.player.isPlaying,
                    shrinksWhenPaused: model.settings.shrinksPausedArtwork,
                    motionURL: showsMotionArtwork && motionEnabled && !reduceMotion ? motionURL : nil,
                    playMotion: model.player.isPlaying && scenePhase == .active
                )
            }.buttonStyle(.plain)
            .accessibilityLabel(showsMotionArtwork ? L10n.string("ui.common.lyrics") : L10n.string("ui.desktop.player.song_artwork"))
            .accessibilityAddTraits(.isButton)
            .disabled(!canToggleArtwork)
            .task(id: motionSongID) {
                motionURL = nil
                guard let id = motionSongID else { return }
                let url = try? await model.api.motionArtworkURL(songID: id)
                if !Task.isCancelled { motionURL = url }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, layout.artworkTopInset)

            HStack(alignment: .bottom, spacing: 10 * elementScale) {
                metadata(elementScale: elementScale)

                Spacer(minLength: 6 * elementScale)

                if (model.player.currentSong?.id ?? 0) > 0 { favoriteButton(elementScale: elementScale) }
                playerMenu(elementScale: elementScale)
            }
            .padding(.top, layout.metadataTopInset)

            DesktopNowPlayingProgress(
                tint: tint,
                isActive: isActive,
                scale: elementScale
            )
            .padding(.top, 23 * elementScale)

            DesktopPlaybackControls(
                prominent: true,
                tint: .white,
                prominentWidth: layout.playerWidth,
                prominentScale: elementScale
            )
            .frame(maxWidth: .infinity)
            .padding(.top, 22 * elementScale)

            Spacer()
        }
    }

    private var motionSongID: Int? {
        guard showsMotionArtwork, motionEnabled, !reduceMotion, let song = model.player.currentSong,
              song.id > 0, song.musicSource == nil, !song.isPodcastProgram else { return nil }
        return song.id
    }

    private func metadata(elementScale: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 5 * elementScale) {
            Text(model.player.currentSong?.name ?? L10n.string("ui.desktop.player.not_playing"))
                .font(
                    .system(
                        size: 18 * elementScale,
                        weight: .bold
                    )
                )
                .lineLimit(1)
            Text(
                [
                    model.player.currentSong?.artistText,
                    model.player.currentSong?.album?.name,
                ]
                .compactMap { $0 }
                .joined(
                    separator: L10n.string(
                        "ui.common.title_detail_separator"
                    )
                )
            )
            .font(
                .system(
                    size: 14 * elementScale,
                    weight: .medium
                )
            )
            .foregroundStyle(.white.opacity(0.60))
            .lineLimit(1)
        }
    }

    private func favoriteButton(elementScale: CGFloat) -> some View {
        Button {
            guard let song = model.player.currentSong else { return }
            model.library.toggle(song: song)
        } label: {
            Image(
                systemName: model.player.currentSong.map {
                    model.library.contains(song: $0)
                } == true ? "star.fill" : "star"
            )
            .font(
                .system(
                    size: 13 * elementScale,
                    weight: .semibold
                )
            )
            .frame(
                width: 28 * elementScale,
                height: 28 * elementScale
            )
            .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .modifier(DesktopNowPlayingCircularGlass(scale: elementScale))
    }

    private func playerMenu(elementScale: CGFloat) -> some View {
        @Bindable var settings = model.settings
        return Menu {
            if let song = model.player.currentSong {
                Picker(
                    "ui.settings.lyrics.content.default_source",
                    selection: Binding(
                        get: { model.settings.lyricsSourcePreference },
                        set: { model.settings.lyricsSourcePreference = $0 }
                    )
                ) {
                    ForEach(LyricSourcePreference.allCases) { preference in
                        Text(preference.title).tag(preference)
                    }
                }

                if model.lyrics.lyrics.contains(where: { $0.translation?.isEmpty == false }) {
                    Toggle("ui.lyrics.show_translation", isOn: $settings.lyricsTranslationEnabled)
                }
                if model.lyrics.lyrics.contains(where: { $0.romanization?.isEmpty == false || !$0.romanizationSyllables.isEmpty }) {
                    Toggle("ui.settings.lyrics.content.show_romanization", isOn: $settings.lyricsRomanizationEnabled)
                }
                Divider()
                if song.id > 0, model.settings.isContentFeatureEnabled(.downloads) {
                    Button("ui.common.download", systemImage: "arrow.down.circle") {
                        model.downloads.start(
                            song,
                            quality: model.settings.quality
                        )
                    }
                }
                DesktopPlaybackQualityMenu(model: model)
                Button("ui.floating_lyrics.title", systemImage: "text.quote") {
                    DesktopFloatingLyricsPanelController.shared.show(model: model) {
                        NSApp.activate(ignoringOtherApps: true)
                        openWindow(id: "main")
                    }
                }
                Button("ui.listen_together.title", systemImage: "person.2.wave.2") {
                    model.ui.sheet = .listenTogether
                }
                .disabled(song.id <= 0)
                if model.settings.beatNetDebugEnabled {
                    Divider()
                    Button(
                        "ui.beatnet.debug.title",
                        systemImage: "waveform.path.ecg"
                    ) {
                        model.ui.sheet = .beatNetDebug
                    }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(
                    .system(
                        size: 13 * elementScale,
                        weight: .semibold
                    )
                )
                .frame(
                    width: 28 * elementScale,
                    height: 28 * elementScale
                )
                .contentShape(.circle)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .tint(.white)
        .foregroundStyle(.white)
        .modifier(DesktopNowPlayingCircularGlass(scale: elementScale))
    }
}
