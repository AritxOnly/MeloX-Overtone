import SwiftUI

struct MusicCollectionDownloadProgress: View {
    @Environment(DownloadStore.self) private var downloads

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fraction = downloads.batchFractionCompleted
        let count = "\(downloads.completedInBatch)/\(downloads.batchSize)"
        Group {
            if let fraction {
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: 2.5)
                    Circle()
                        .trim(from: 0, to: fraction)
                        .stroke(.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .linear(duration: 0.18), value: fraction)
                }
                .padding(1.25)
            } else {
                ProgressView().controlSize(.small).tint(.primary)
            }
        }
        .frame(width: 20, height: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ui.downloads.downloading")
        .accessibilityValue([count, fraction.map { L10n.percent($0) }].compactMap { $0 }.joined(separator: ", "))
        .accessibilityIdentifier("collection-download-progress")
    }
}

struct MusicCollectionDownloadMenuContent: View {
    let coordinator: MusicCollectionDownloadCoordinator
    let downloadableSongCount: Int
    let onDownloadAll: (MusicQuality) -> Void

    var body: some View {
        Menu {
            ForEach(MusicQuality.allCases) { quality in
                Button(quality.title) {
                    onDownloadAll(quality)
                }
            }
        } label: {
            Label(
                L10n.format("ui.downloads.download_all_count", downloadableSongCount),
                systemImage: "arrow.down.circle"
            )
        }
        .disabled(
            downloadableSongCount == 0
                || coordinator.isPreparing
        )

        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                coordinator.beginSelection()
            }
        } label: {
            Label("ui.common.select_multiple", systemImage: "checklist")
        }
        .disabled(
            downloadableSongCount == 0
                || coordinator.isPreparing
        )
    }
}

struct MusicCollectionDownloadSelectionToolbar: ToolbarContent {
    @Environment(DownloadStore.self) private var downloads

    let coordinator: MusicCollectionDownloadCoordinator
    let downloadableSongIDs: Set<Int>
    let onDownloadSelection: (MusicQuality) -> Void

    @ToolbarContentBuilder
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if downloads.hasActiveDownloads { MusicCollectionDownloadProgress() }
            Button("ui.common.done") {
                withAnimation(.easeInOut(duration: 0.2)) {
                    coordinator.finishSelection()
                }
            }
            .disabled(coordinator.isPreparing)
            .tint(.primary)
        }

        ToolbarItemGroup(placement: .bottomBar) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    coordinator.toggleAll(
                        songIDs: downloadableSongIDs
                    )
                }
            } label: {
                Label(
                    hasSelectedAllDownloadableSongs
                        ? L10n.string("ui.common.deselect_all")
                        : L10n.string("ui.common.select_all"),
                    systemImage: hasSelectedAllDownloadableSongs
                        ? "checkmark.circle.fill"
                        : "checkmark.circle"
                )
            }
            .disabled(
                downloadableSongIDs.isEmpty
                    || coordinator.isPreparing
            )

            Spacer()

            if coordinator.isPreparing {
                ProgressView()
                    .accessibilityLabel(
                        L10n.format(
                            "ui.downloads.preparing_song_count",
                            coordinator.preparingSongCount
                        )
                    )
            } else {
                Menu {
                    ForEach(MusicQuality.allCases) { quality in
                        Button(quality.title) {
                            onDownloadSelection(quality)
                        }
                    }
                } label: {
                    Label(
                        L10n.format("ui.downloads.download_selected_count", selectedDownloadCount),
                        systemImage: "arrow.down.circle"
                    )
                }
                .disabled(selectedDownloadCount == 0)
            }
        }
    }

    private var selectedDownloadCount: Int {
        coordinator.selectedSongIDs
            .intersection(downloadableSongIDs)
            .count
    }

    private var hasSelectedAllDownloadableSongs: Bool {
        !downloadableSongIDs.isEmpty && downloadableSongIDs.isSubset(of: coordinator.selectedSongIDs)
    }
}
