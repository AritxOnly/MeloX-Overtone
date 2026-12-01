import SwiftUI
import UIKit

struct ArtistDetailHeroView: View {
    let artist: Artist
    let heroArtworkURL: URL?
    let viewport: CGSize
    let palette: ArtworkDetailPalette
    let songs: [Song]
    let isFollowed: Bool
    let isChangingFollowState: Bool
    let canFollow: Bool
    let isPlayingArtist: Bool
    let onShowInfo: () -> Void
    let onPlay: () -> Void
    let onToggleFollow: () -> Void

    var body: some View {
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let height = min(viewport.width * 1.22, max(300, viewport.height * 0.78), 620)

        VStack(spacing: 18) {
            Spacer(minLength: 80)
            Text(artist.name)
                .font(.system(size: isPad ? 52 : 42, weight: .black))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.55)
                .foregroundStyle(.primary)
                .shadow(
                    color: palette.prefersDarkAppearance
                        ? .black.opacity(0.35)
                        : .clear,
                    radius: 12,
                    y: 4
                )
                .padding(.horizontal, 24)

            actionButtons
        }
        .frame(maxWidth: .infinity, minHeight: height)
        .padding(.bottom, 8)
        .background(alignment: .top) {
            if let heroArtworkURL {
                ImmersiveCollectionArtwork(url: heroArtworkURL, width: viewport.width, height: height)
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 24) {
            Button(action: onShowInfo) {
                Image(systemName: "info")
                    .frame(width: 48, height: 48)
                    .background(.primary.opacity(0.12), in: .circle)
            }
            .accessibilityLabel("ui.artist.info.title")

            Button(action: onPlay) {
                Image(systemName: isPlayingArtist ? "pause.fill" : "play.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(palette.backgroundColor)
                    .frame(width: 72, height: 72)
                    .background(.primary, in: .circle)
            }
            .disabled(songs.isEmpty)
            .accessibilityLabel(isPlayingArtist
                ? L10n.string("ui.player.pause")
                : L10n.string("ui.artist.play_popular_songs"))

            Button(action: onToggleFollow) {
                Image(systemName: isFollowed ? "star.fill" : "star")
                    .frame(width: 48, height: 48)
                    .background(.primary.opacity(0.12), in: .circle)
            }
            .disabled(isChangingFollowState || !canFollow)
            .accessibilityLabel(isFollowed
                ? L10n.string("ui.desktop.artist.following")
                : L10n.string("ui.desktop.artist.follow"))
        }
        .font(.title2.weight(.semibold))
        .buttonStyle(.plain)
    }
}
