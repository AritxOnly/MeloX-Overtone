import SwiftUI

struct DesktopCommentsSheet: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let discussion: CommentDiscussion

    var body: some View {
        NavigationStack {
            SongCommentsView(discussion: discussion)
                .navigationDestination(for: AccountProfile.self) { profile in
                    DesktopProfileView(profile: profile)
                }
                .toolbar {
                    Button("ui.common.done") { dismiss() }.keyboardShortcut(.cancelAction)
                }
        }
        .environment(model.library)
        .environment(model.api)
        .frame(width: 580, height: 500)
        .onChange(of: model.ui.path) { dismiss() }
    }
}
