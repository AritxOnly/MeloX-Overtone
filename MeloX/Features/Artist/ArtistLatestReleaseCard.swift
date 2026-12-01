import SwiftUI

struct ArtistLatestReleaseCard: View {
    let album: Album

    var body: some View {
        let route = MusicRoute.album(album)
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)

        NavigationLink(value: route) {
            HStack(spacing: 14) {
                ArtworkImage(url: album.artworkURL, cornerRadius: 16)
                    .frame(width: 96, height: 96)

                VStack(alignment: .leading, spacing: 4) {
                    if let releaseDateText {
                        Text(releaseDateText)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }

                    Text(album.name)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)

                    if let songCountText {
                        Text(songCountText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(Color.primary.opacity(0.09), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .musicMatchedTransitionSource(for: route)
        .accessibilityElement(children: .combine)
    }

    private var releaseDateText: String? {
        guard let publishTime = album.publishTime, publishTime > 0 else {
            return nil
        }
        let date = Date(timeIntervalSince1970: publishTime / 1_000)
        return date.formatted(
            Date.FormatStyle(date: .long, time: .omitted).locale(L10n.locale)
        )
    }

    private var songCountText: String? {
        guard let size = album.size, size > 0 else {
            return album.type?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return L10n.format("ui.common.song_count", size)
    }
}
