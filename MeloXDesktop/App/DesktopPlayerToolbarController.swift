import AppKit
import SwiftUI

/// Keeps the navigation stack and its search field alive behind the expanded player.
/// Both presentations use a unified system toolbar so AppKit positions the window buttons.
@MainActor
final class DesktopPlayerToolbarController: NSObject, NSToolbarDelegate {
    private static let volume = NSToolbarItem.Identifier("Overtone.Player.Volume")

    private weak var window: NSWindow?
    private let model: DesktopAppModel
    private let openMiniPlayer: () -> Void
    private var pageToolbar: NSToolbar?
    private var pageTitleVisibility: NSWindow.TitleVisibility = .visible
    private var isPlayerPresented = false
    private var isInstalled = false
    private lazy var playerToolbar: NSToolbar = {
        let toolbar = NSToolbar(identifier: "Overtone.NowPlaying")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        return toolbar
    }()

    private lazy var leadingControls: NSTitlebarAccessoryViewController = {
        let controller = NSTitlebarAccessoryViewController()
        // A navigation toolbar item starts after the sidebar. This titlebar slot is next to the traffic lights.
        controller.layoutAttribute = .left
        let host = NSHostingView(rootView: DesktopNowPlayingWindowControls(
            close: { [weak model] in model?.ui.isNowPlayingPresented = false },
            openMiniPlayer: openMiniPlayer
        )
        .padding(.leading, 13)
        .environment(\.colorScheme, .dark))
        host.setFrameSize(host.fittingSize)
        controller.view = host
        return controller
    }()

    init(model: DesktopAppModel, openMiniPlayer: @escaping () -> Void) {
        self.model = model
        self.openMiniPlayer = openMiniPlayer
    }

    func attach(to window: NSWindow?) {
        guard self.window !== window else { return }
        detach()
        self.window = window
        synchronize()
    }

    func update(isPlayerPresented: Bool) {
        self.isPlayerPresented = isPlayerPresented
        synchronize()
    }

    func detach() {
        restorePageToolbar()
        window = nil
    }

    private func synchronize() {
        guard let window else { return }
        if isPlayerPresented {
            guard !isInstalled else { return }
            pageToolbar = window.toolbar
            pageTitleVisibility = window.titleVisibility
            isInstalled = true
            window.titleVisibility = .hidden
            window.toolbar = playerToolbar
            playerToolbar.isVisible = true
            window.addTitlebarAccessoryViewController(leadingControls)
        } else {
            restorePageToolbar()
        }
    }

    private func restorePageToolbar() {
        guard let window, isInstalled else { return }
        isInstalled = false
        leadingControls.removeFromParent()
        window.toolbar = pageToolbar
        window.titleVisibility = pageTitleVisibility
        pageToolbar = nil
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.volume]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard identifier == Self.volume else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = L10n.string("ui.player.volume")
        item.view = NSHostingView(rootView: DesktopNowPlayingVolumeControl()
            .environment(model).environment(\.colorScheme, .dark))
        item.isBordered = false
        return item
    }
}
