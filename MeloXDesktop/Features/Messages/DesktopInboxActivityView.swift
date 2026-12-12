import SwiftUI

struct DesktopInboxActivityView: View {
    @Environment(DesktopAppModel.self) private var model
    let feed: InboxFeed
    @State private var interaction: InboxFeed = .comments

    var body: some View {
        VStack {
            if feed == .comments {
                Picker("ui.messages.interactions", selection: $interaction) {
                    ForEach([InboxFeed.comments, .mentions]) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 230).padding(.top)
            }
            let selection = feed == .comments ? interaction : feed
            DesktopActivityList(feed: selection, userID: model.library.profile?.id ?? 0)
                .id(selection)
        }.navigationTitle(feed == .comments ? L10n.string("ui.messages.interactions") : feed.title)
    }
}

private struct DesktopActivityList: View {
    @Environment(DesktopAppModel.self) private var model
    let feed: InboxFeed
    let userID: Int
    @State private var items: [InboxActivity] = []
    @State private var more = false
    @State private var loading = false
    @State private var offset = 0
    @State private var before: Int64 = -1
    @State private var error: String?
    @State private var discussion: CommentDiscussion?

    var body: some View {
        List {
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 12) {
                    if let author = item.author {
                        Button { openProfile(author) } label: {
                            DesktopCircularArtworkView(url: author.artworkURL).frame(width: 36, height: 36)
                        }.buttonStyle(.plain).accessibilityLabel(author.displayName)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        if let author = item.author {
                            Button(author.displayName) { openProfile(author) }.buttonStyle(.plain).font(.headline)
                        }
                        if let thread = item.threadID {
                            Button {
                                discussion = CommentDiscussion(threadID: thread, resource: item.resource,
                                    commentID: item.commentID, parentID: item.parentCommentID,
                                    originalComment: item.originalComment, eventURL: item.eventURL)
                            } label: {
                                Text(item.text).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                            }.buttonStyle(.plain)
                        } else {
                            Text(item.text)
                            if let url = item.eventURL { Link("ui.messages.open_event", destination: url) }
                            if let author = item.author, feed == .followers {
                                Button("ui.messages.start_private_message") { model.ui.navigate(to: .conversation(author)) }
                            }
                        }
                    }
                }.padding(.vertical, 4)
            }
            if let error {
                Text(error)
                Button("ui.common.retry") { Task { await load() } }
            } else if loading { ProgressView() }
            else if more { Button("ui.messages.load_more") { Task { await load() } } }
            else if items.isEmpty { Text("ui.messages.no_activity").foregroundStyle(.secondary) }
        }.listStyle(.plain).task { await load() }
            .sheet(item: $discussion) { DesktopCommentsSheet(discussion: $0) }
    }

    private func openProfile(_ user: NeteaseMessageContact) {
        model.ui.navigate(to: .profile(AccountProfile(userID: user.id, nickname: user.displayName, avatarURLString: user.avatarURLString)))
    }

    private func load() async {
        guard !loading, userID > 0 else { return }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let result = try await model.api.inboxActivityPage(feed, userID: userID, offset: offset, before: before)
            let page = try result.activities(for: feed)
            try Task.checkCancellation()
            var seen = Set(items.map(\.id))
            let added = page.filter { seen.insert($0.id).inserted }
            items += added
            offset += page.count
            let next = page.last?.time ?? 0
            more = (result.more ?? (page.count == 30)) && !added.isEmpty
                && (feed == .mentions || feed == .followers || next > 0 && next != before)
            before = next
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
