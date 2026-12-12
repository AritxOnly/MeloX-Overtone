import SwiftUI

struct SongWikiSections: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let wiki: SongWiki

    var body: some View {
        memorySection
        attributeSection
        tagSection

        ForEach(wiki.associationGroups) { group in
            associationSection(group)
        }

        reviewSection
        similarSongsSection
        relatedPlaylistsSection
        contributionSection
    }

    @ViewBuilder
    private var memorySection: some View {
        if !wiki.memories.isEmpty {
            Section {
                memorySummary
                    .padding(.vertical, 4)
            } header: {
                sectionHeader("ui.song.wiki.section.memories")
            }
        }
    }

    @ViewBuilder
    private var memorySummary: some View {
        let stacked = VStack(alignment: .leading, spacing: 12) { memoryFields }
        if dynamicTypeSize.isAccessibilitySize {
            stacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 24) { memoryFields }
                    .fixedSize(horizontal: true, vertical: false)
                stacked
            }
        }
    }

    private var memoryFields: some View {
        ForEach(wiki.memories) { memory in
            VStack(alignment: .leading, spacing: 4) {
                Text(memory.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(memory.value)
                    .font(.headline)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var tagSection: some View {
        if !wiki.tagGroups.isEmpty {
            Section {
                ForEach(wiki.tagGroups) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.title)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(
                            L10n.joined(
                                group.values,
                                separatorKey: "ui.common.compact_list_separator"
                            )
                        )
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 2)
                    .accessibilityElement(children: .combine)
                }
            } header: {
                sectionHeader("ui.song.wiki.section.tags")
            }
        }
    }

    @ViewBuilder
    private var attributeSection: some View {
        if !wiki.attributes.isEmpty {
            Section {
                ForEach(wiki.attributes) { attribute in
                    LabeledContent(attribute.title, value: attribute.value)
                }
            } header: {
                sectionHeader("ui.song.wiki.section.basic_information")
            }
        }
    }

    private func associationSection(
        _ group: SongWikiAssociationGroup
    ) -> some View {
        Section {
            ForEach(group.details) { detail in
                if let body = detail.body, detail.title != nil || detail.subtitle != nil {
                    DisclosureGroup {
                        Text(body)
                            .fixedSize(horizontal: false, vertical: true)
                    } label: {
                        associationLabel(detail)
                    }
                } else if let body = detail.body {
                    Text(body)
                } else {
                    associationLabel(detail)
                }
            }
        } header: {
            HStack {
                Text(group.title)
                Spacer()
                if let countText = group.countText {
                    Text(countText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .font(.headline)
            .textCase(nil)
        }
    }

    private func associationLabel(_ detail: SongWikiAssociationDetail) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let title = detail.title {
                Text(title)
                    .foregroundStyle(.primary)
            }
            if let subtitle = detail.subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var reviewSection: some View {
        if !wiki.reviews.isEmpty {
            Section {
                ForEach(wiki.reviews) { review in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(review.body)
                            .fixedSize(horizontal: false, vertical: true)
                        if let attribution = review.attribution {
                            Text(attribution)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                sectionHeader("ui.song.wiki.section.featured_reviews")
            }
        }
    }

    @ViewBuilder
    private var similarSongsSection: some View {
        if !wiki.similarSongs.isEmpty {
            Section {
                ForEach(wiki.similarSongs) { reference in
                    NavigationLink {
                        SongWikiRelatedSongDestination(reference: reference)
                    } label: {
                        HStack(spacing: 12) {
                            SongRowArtwork(
                                songID: reference.id, url: reference.artworkURL,
                                size: 46, cornerRadius: 6
                            )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(reference.title)
                                    .foregroundStyle(.primary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)

                                if let artist = reference.artist {
                                    Text(artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                }

                                if let note = reference.note {
                                    Text(note)
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: {
                sectionHeader("ui.song.wiki.section.similar_songs")
            }
        }
    }

    @ViewBuilder
    private var relatedPlaylistsSection: some View {
        if !wiki.relatedPlaylists.isEmpty {
            Section {
                ForEach(wiki.relatedPlaylists) { reference in
                    let route = MusicRoute.playlist(reference.playlist)
                    NavigationLink(value: route) {
                        HStack(spacing: 12) {
                            ArtworkImage(
                                url: reference.artworkURL,
                                cornerRadius: 6
                            )
                            .frame(width: 46, height: 46)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(reference.title)
                                    .foregroundStyle(.primary)
                                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)

                                if reference.playCount > 0 {
                                    Text(
                                        L10n.format(
                                            "ui.common.play_count",
                                            reference.playCount
                                        )
                                    )
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .musicMatchedTransitionSource(for: route)
                }
            } header: {
                sectionHeader("ui.song.wiki.section.related_playlists")
            }
        }
    }

    @ViewBuilder
    private var contributionSection: some View {
        if let url = wiki.contributionURL {
            Section {
                Link(destination: url) {
                    Label(
                        "ui.song.wiki.contribute",
                        systemImage: "square.and.pencil"
                    )
                }
            } header: {
                sectionHeader("ui.common.more")
            }
        }
    }

    private func sectionHeader(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .font(.headline)
            .textCase(nil)
    }
}

private struct SongWikiRelatedSongDestination: View {
    @Environment(NeteaseAPI.self) private var api

    let reference: SongWikiSongReference

    @State private var song: Song?
    @State private var phase: LoadingPhase = .loading
    @State private var reloadToken = 0

    var body: some View {
        Group {
            if let song {
                SongWikiView(song: song)
            } else {
                switch phase {
                case .loading:
                    ProgressView("ui.song.loading")
                        .frame(
                            maxWidth: .infinity,
                            maxHeight: .infinity
                        )
                case .failed(let message):
                    ConnectionUnavailableView(message: message) {
                        reloadToken += 1
                    }
                case .loaded:
                    ContentUnavailableView(
                        "ui.song.information_unavailable",
                        systemImage: "music.note"
                    )
                }
            }
        }
        .navigationTitle(reference.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: reloadToken) {
            await load()
        }
    }

    private func load() async {
        phase = .loading
        do {
            let details = try await api.songDetails(ids: [reference.id])
            try Task.checkCancellation()
            guard let loadedSong = details.first else {
                throw APIError.invalidResponse
            }
            song = loadedSong
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}
