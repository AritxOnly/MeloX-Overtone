import SwiftUI

struct SongCreditRowView: View {
    let person: SongCreditPerson

    var body: some View {
        if let artistID = person.artistID, artistID > 0 {
            NavigationLink(value: MusicRoute.artist(artistID)) {
                rowContent
            }
            .musicMatchedTransitionSource(for: MusicRoute.artist(artistID))
        } else {
            rowContent
        }
    }

    private var rowContent: some View {
        HStack(spacing: 12) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(person.role)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var avatar: some View {
        if let avatarURL = person.avatarURL {
            ArtworkImage(url: avatarURL, cornerRadius: 20, rowSize: 40)
                .frame(width: 40, height: 40)
        } else {
            Text(person.monogram)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(.secondary)
                .frame(width: 40, height: 40)
                .background(.quaternary, in: Circle())
                .accessibilityHidden(true)
        }
    }
}
