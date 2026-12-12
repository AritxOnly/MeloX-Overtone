import SwiftUI

struct DesktopProfileView: View {
    @Environment(DesktopAppModel.self) private var model
    let profile: AccountProfile
    @State private var detail: AccountDetail?
    @State private var playlists: [Playlist] = []
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                let user = detail?.profile ?? profile
                HStack(spacing: 18) {
                    DesktopCircularArtworkView(url: user.artworkURL).frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(user.nickname).font(.largeTitle.bold())
                        if let signature = user.signature { Text(signature).foregroundStyle(.secondary) }
                    }
                }
                HStack(spacing: 16) {
                    if let follows = user.follows {
                        LabeledContent("ui.account.following", value: L10n.integer(follows)).fixedSize()
                    }
                    if let followers = user.followeds {
                        LabeledContent("ui.account.followers", value: L10n.integer(followers)).fixedSize()
                    }
                    Button("ui.account.listening_rank.title", systemImage: "chart.bar.xaxis") {
                        model.ui.navigate(to: .listeningRank(profile.id))
                    }
                }
                if let error {
                    Text(error).foregroundStyle(.secondary)
                    Button("ui.common.retry") { Task { await load() } }
                }
                if !playlists.isEmpty {
                    DesktopSectionHeader(title: L10n.string("ui.common.playlist"))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 18)], spacing: 18) {
                        ForEach(playlists) { playlist in
                            Button { model.ui.navigate(to: .playlist(playlist.id)) } label: {
                                VStack(alignment: .leading) {
                                    DesktopArtworkView(url: playlist.artworkURL).aspectRatio(1, contentMode: .fit)
                                    Text(playlist.name).lineLimit(2)
                                }
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }.navigationTitle(profile.nickname)
            .task(id: profile.id) { await load() }
    }

    private func load() async {
        error = nil
        do {
            async let fetched = model.api.userPlaylists(userID: profile.id)
            detail = try await model.api.userDetail(userID: profile.id)
            playlists = try await fetched
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}


struct DesktopListeningRankView: View {
    @Environment(DesktopAppModel.self) private var model
    let userID: Int
    @State private var period = UserPlayRecordPeriod.week
    @State private var records: [UserPlayRecord] = []
    @State private var failure: String?
    @State private var loading = true
    @State private var retry = 0

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                Picker("ui.account.listening_rank.period", selection: $period) {
                    Text("ui.account.listening_rank.week").tag(UserPlayRecordPeriod.week)
                    Text("ui.account.listening_rank.all_time").tag(UserPlayRecordPeriod.allTime)
                }.pickerStyle(.segmented).frame(maxWidth: 360)
                if loading {
                    ProgressView()
                } else if let failure {
                    DesktopDetailErrorView(message: failure) { retry += 1 }
                } else if records.isEmpty {
                    ContentUnavailableView("ui.account.listening_rank.empty", systemImage: "chart.bar.xaxis")
                } else {
                    let songs = records.map(\.song)
                    ForEach(Array(records.enumerated()), id: \.element.song.id) { index, record in
                        HStack {
                            DesktopTrackRow(song: record.song, index: index, songs: songs, showsArtwork: true)
                            Text(L10n.format("ui.common.play_count", record.playCount)).foregroundStyle(.secondary)
                        }
                    }
                }
            }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("ui.account.listening_rank.title")
        .task(id: "\(userID)-\(period.rawValue)-\(retry)") {
            loading = true
            failure = nil
            do {
                let result = try await model.api.userPlayRecords(userID: userID, period: period)
                try Task.checkCancellation()
                records = result
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
            if !Task.isCancelled { loading = false }
        }
    }
}
