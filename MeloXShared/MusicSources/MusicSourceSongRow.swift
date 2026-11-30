import SwiftUI

struct MusicSourceSongRow: View {
    let song: Song
    let reference: MusicSourceTrackID
    let play: () -> Void

    var body: some View {
        Button(action: play) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: song.name).lineLimit(1)
                let provider = MusicSourceLibrary.shared.packages.first { $0.id == reference.packageID }?.manifest.name
                Text(verbatim: [song.artistText, provider].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
