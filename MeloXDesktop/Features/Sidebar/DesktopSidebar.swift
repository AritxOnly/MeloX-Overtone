import AppKit
import SwiftUI

struct DesktopSidebar: View {
    @Environment(DesktopAppModel.self) private var model
    @State private var sidebarWidth: CGFloat = 208
    @State private var visibility: NavigationSplitViewVisibility = .all
    private let primarySections: [DesktopSection] = [
        .search,
        .home,
        .discovery,
        .radio,
    ]
    private let librarySections: [DesktopSection] = [
        .recent,
        .artists,
        .albums,
        .songs,
        .podcasts,
        .localMusic,
        .downloads,
        .cloud,
    ]

    private enum SidebarItem: Hashable {
        case section(DesktopSection)
        case playlist(Int)
    }

    private var selection: Binding<SidebarItem?> {
        Binding {
            if model.ui.selection == .playlists,
               case .playlist(let id)? = model.ui.path.first,
               model.library.favoritePlaylists.prefix(30).contains(where: { $0.id == id }) {
                return .playlist(id)
            }
            return .section(model.ui.selection)
        } set: { item in
            switch item {
            case .section(let section):
                model.ui.selection = section
            case .playlist(let id):
                model.ui.selection = .playlists
                model.ui.navigate(to: .playlist(id))
            case nil:
                break
            }
        }
    }

    var body: some View {
        let ui = model.ui

        NavigationSplitView(columnVisibility: $visibility) {
            VStack(spacing: 0) {
                List(selection: selection) {
                    ForEach(primarySections.filter(model.isSectionEnabled)) { section in
                        sidebarRow(section)
                    }
                    Section("ui.desktop.sidebar.library") {
                        ForEach(librarySections.filter(model.isSectionEnabled)) { section in
                            sidebarRow(section)
                        }
                    }
                    Section("ui.desktop.sidebar.playlists") {
                        sidebarRow(.playlists)
                        ForEach(model.library.favoritePlaylists.prefix(30)) { playlist in
                            Label {
                                Text(playlist.name).lineLimit(1)
                            } icon: {
                                DesktopArtworkView(url: playlist.artworkURL, cornerRadius: 3)
                                    .frame(width: 20, height: 20)
                            }
                            .tag(SidebarItem.playlist(playlist.id))
                            .background { SidebarRowEmphasis() }
                        }
                    }
                }
                .listStyle(.sidebar)
                .controlSize(.large)
                pinnedFooter
            }
            .frame(minWidth: 208, idealWidth: 208, maxWidth: 320)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { sidebarWidth = $0 }
            .navigationSplitViewColumnWidth(min: 208, ideal: 208, max: 320)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            DesktopTabPage(section: ui.selection)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .inspector(isPresented: Binding(get: { ui.inspector != nil }, set: { if !$0 { ui.inspector = nil } })) {
            DesktopPlayerInspector(kind: ui.retainedInspector, isActive: ui.inspector != nil && !ui.isNowPlayingPresented)
                .inspectorColumnWidth(DesktopMainWindowMetrics.playerSidePanelWidth)
        }
        .overlay(alignment: .bottom) {
            DesktopGlobalBottomPlayer()
                .padding(.leading, visibility == .detailOnly ? 0 : sidebarWidth)
        }
        .onChange(
            of: model.settings.contentFeatures.disabledFeatures
        ) { _, _ in
            model.ensureSelectedSectionIsEnabled()
        }
    }

    private var pinnedFooter: some View {
        VStack(spacing: 0) {
            if let loadingMessage {
                Text(loadingMessage)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .padding(.horizontal, 10)
                    .accessibilityLabel(loadingMessage)
                    .transition(.opacity)
            }

            DesktopSidebarAccountFooter()
        }
        .animation(.easeInOut(duration: 0.18), value: loadingMessage)
    }

    private var loadingMessage: String? {
        if let message = model.ui.presentedLoadingMessage {
            return message
        }
        if model.settings.isContentFeatureEnabled(.cloudMusic),
           model.cloud.isUploading {
            return L10n.string("ui.cloud.uploading_music")
        }
        if let message = model.ui.contextualLoadingMessage {
            return message
        }
        if model.library.phase == .loading
            || (model.settings.isContentFeatureEnabled(.cloudMusic)
                && model.cloud.phase == .loading) {
            return L10n.string("ui.desktop.sidebar.loading_cloud_library")
        }
        if model.settings.isContentFeatureEnabled(.cloudMusic),
           model.cloud.isLoadingMore {
            return L10n.string("ui.cloud.loading_more")
        }
        if model.library.isLoadingMoreFavoriteSongs {
            return L10n.string("ui.desktop.sidebar.loading_more_favorites")
        }
        if model.settings.isContentFeatureEnabled(.podcasts),
           model.library.isLoadingMoreSubscribedPodcasts {
            return L10n.string("ui.podcasts.loading_more")
        }
        if model.home.phase == .loading {
            return L10n.string("ui.desktop.sidebar.loading_recommendations")
        }
        if model.player.isLoading {
            return L10n.string("ui.song.loading")
        }
        if model.lyrics.isLoading {
            return L10n.string("ui.desktop.sidebar.loading_lyrics")
        }
        return nil
    }

    private func sidebarRow(_ section: DesktopSection) -> some View {
        Label {
            Text(section.title)
        } icon: {
            Image(systemName: section.systemImage).foregroundStyle(model.settings.accent.color)
        }
        .font(.body)
        .frame(minHeight: 24)
        .tag(SidebarItem.section(section))
        .background { SidebarRowEmphasis() }
        .simultaneousGesture(TapGesture().onEnded {
            if section == .search && model.ui.selection == .search {
                model.ui.path.removeAll()
                model.ui.searchFocusRequest += 1
            }
        })
    }
}

/// Let AppKit draw its neutral sidebar selection, including when the list has keyboard focus.
private struct SidebarRowEmphasis: NSViewRepresentable {
    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.attachToRow() }

    final class Probe: NSView {
        private weak var row: NSTableRowView?
        private var observation: NSKeyValueObservation?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attachToRow()
        }

        func attachToRow() {
            var ancestor = window == nil ? nil : superview
            while let current = ancestor, !(current is NSTableRowView) { ancestor = current.superview }
            let newRow = ancestor as? NSTableRowView
            guard newRow !== row else { return }
            observation?.invalidate()
            row = newRow
            guard let newRow else { return }
            observation = newRow.observe(\.isEmphasized, options: [.new]) { row, change in
                if change.newValue == true {
                    MainActor.assumeIsolated { row.isEmphasized = false }
                }
            }
            newRow.isEmphasized = false
        }
    }
}

struct DesktopSidebarAccountFooter: View {
    @Environment(DesktopAppModel.self) private var model

    var body: some View {
        Button {
            model.ui.sheet = .account
        } label: {
            HStack(spacing: 9) {
                if let profile = model.library.profile {
                    DesktopCircularArtworkView(url: profile.artworkURL)
                        .frame(width: 30, height: 30)
                } else {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 29))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(.secondary)
                }

                Text(model.library.profile?.nickname ?? L10n.string("ui.desktop.sidebar.not_signed_in"))
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
        .frame(height: 54)
        .overlay(alignment: .top) { Divider() }
    }
}
