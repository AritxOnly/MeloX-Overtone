import SwiftUI

struct SearchDiscoveryView: View {
    @Environment(NeteaseAPI.self) private var api
    @Environment(AppSettings.self) private var settings

    @State private var recommendations: [Playlist] = []
    @State private var phase: LoadingPhase = .loading
    @State private var reloadToken = 0
    @State private var isWide = false

    private var columns: [GridItem] {
        if isWide {
            return [GridItem(.adaptive(minimum: 176), spacing: 12)]
        }
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 28) {
                recommendationSection

                VStack(alignment: .leading, spacing: 14) {
                    Text("ui.search.browse_categories")
                        .font(.title2.bold())

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(visibleCategories) { category in
                            NavigationLink(value: category.route) {
                                SearchCategoryCard(category: category)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 8)
        }
        .onGeometryChange(for: Bool.self) { proxy in
            MusicShelfLayout(containerWidth: proxy.size.width).isWide
        } action: { value in
            isWide = value
        }
        .refreshable {
            await loadRecommendations()
        }
        .task(id: reloadToken) {
            guard recommendations.isEmpty else { return }
            await loadRecommendations()
        }
    }

    private var visibleCategories: [SearchMusicCategory] {
        SearchMusicCategory.all.filter { category in
            guard let feature = category.requiredContentFeature else {
                return true
            }
            return settings.isContentFeatureEnabled(feature)
        }
    }

    @ViewBuilder
    private var recommendationSection: some View {
        if !recommendations.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("ui.search.popular_recommendations")
                    .font(.title2.bold())
                    .padding(.horizontal)

                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(recommendations) { playlist in
                            NavigationLink(value: MusicRoute.playlist(playlist)) {
                                MediaCardView(
                                    title: playlist.name,
                                    subtitle: playlist.copywriter ?? playlist.creator?.nickname,
                                    artworkURL: playlist.artworkURL,
                                    artworkSize: 172
                                )
                                .frame(width: 172)
                            }
                            .buttonStyle(.plain)
                            .musicMatchedTransitionSource(for: MusicRoute.playlist(playlist))
                        }
                    }
                }
                .contentMargins(.horizontal, 16, for: .scrollContent)
                .scrollIndicators(.hidden)
            }
        } else if phase == .loading {
            HStack {
                Spacer()
                ProgressView("ui.search.loading_recommendations")
                Spacer()
            }
            .padding(.vertical, 24)
        } else if case .failed(let message) = phase {
            ContentUnavailableView {
                Label("ui.search.recommendations_failed", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("ui.common.retry") {
                    reloadToken += 1
                }
            }
        }
    }

    private func loadRecommendations() async {
        phase = .loading
        do {
            recommendations = try await api.recommendedPlaylists(limit: 10)
            phase = .loaded
        } catch is CancellationError {
            return
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }
}

private struct SearchCategoryCard: View {
    let category: SearchMusicCategory

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            LinearGradient(
                colors: category.colors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Image(systemName: category.systemImage)
                .font(.system(size: 60, weight: .bold))
                .foregroundStyle(.white.opacity(0.22))
                .rotationEffect(.degrees(-8))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(14)

            Text(category.localizedName)
                .font(.title3.bold())
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(14)
        }
        .aspectRatio(1.55, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}

private extension SearchMusicCategory {
    var route: MusicRoute {
        switch requestName {
        case "排行榜":
            .toplists
        case "播客":
            .podcasts
        default:
            .playlistCategory(requestName)
        }
    }
}
