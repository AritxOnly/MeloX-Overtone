import SwiftUI

struct SongWikiSheet: View {
    let song: Song
    let initialSection: SongDetailSection

    @Namespace private var navigationNamespace

    var body: some View {
        NavigationStack {
            SongDetailView(song: song, initialSection: initialSection, showsDismissButton: true)
                .musicDestinations(in: navigationNamespace)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }
}
