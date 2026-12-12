import SwiftUI

struct SongCreditsHeaderView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let song: Song

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        layout {
            SongRowArtwork(songID: song.id, url: song.album?.artworkURL, size: 76, cornerRadius: 10)

            VStack(alignment: .leading, spacing: 3) {
                Text(song.name)
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                if !song.artistText.isEmpty {
                    Text(song.artistText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let albumName = song.album?.name, !albumName.isEmpty {
                    Text(albumName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else if let publishTime = song.publishTime, publishTime > 0 {
                    Text(Date(timeIntervalSince1970: publishTime / 1_000), format: .dateTime.year().month().day())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
