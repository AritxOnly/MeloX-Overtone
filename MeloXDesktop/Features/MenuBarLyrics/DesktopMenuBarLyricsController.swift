import AppKit
import Observation
import SwiftUI

/// Owns the menu bar status item that shows the current lyric line.
///
/// Like `DesktopFloatingLyricsPanelController`, this is a singleton started
/// once the main window appears, so it can open the main window through the
/// SwiftUI `openWindow` and `openSettings` actions it is handed.
@MainActor
final class DesktopMenuBarLyricsController: NSObject {
    static let shared = DesktopMenuBarLyricsController()

    private var model: DesktopAppModel?
    private var showMain: () -> Void = {}
    private var showSettings: () -> Void = {}
    private var statusItem: NSStatusItem?
    /// Transparent, click-through window that draws the lyric over the
    /// status item. See `installStatusItem()` for why it isn't inside the
    /// button.
    private var overlay: NSPanel?
    private var statusWindowObservers: [NSObjectProtocol] = []
    private var appearanceObservation: NSKeyValueObservation?

    /// Starts following the menu bar lyrics preference. Safe to call again.
    func start(
        model: DesktopAppModel,
        showMain: @escaping () -> Void,
        showSettings: @escaping () -> Void
    ) {
        self.showMain = showMain
        self.showSettings = showSettings
        guard self.model == nil else { return }
        self.model = model
        followPreference()
    }

    private func followPreference() {
        guard let model else { return }
        let isEnabled = withObservationTracking {
            model.settings.menuBarLyrics.isEnabled
        } onChange: {
            Task { @MainActor in
                DesktopMenuBarLyricsController.shared.followPreference()
            }
        }
        if isEnabled {
            installStatusItem()
        } else {
            removeStatusItem()
        }
    }

    private func installStatusItem() {
        guard statusItem == nil, let model else { return }

        let item = NSStatusBar.system.statusItem(
            withLength: DesktopMenuBarLyricsView.iconItemWidth
        )
        item.autosaveName = "MeloXMenuBarLyrics"
        guard let button = item.button else {
            NSStatusBar.system.removeStatusItem(item)
            return
        }
        button.title = ""
        button.image = nil
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.setAccessibilityLabel(
            L10n.string("ui.desktop.menu_bar_lyrics.title")
        )

        let rootView = DesktopMenuBarLyricsView(model: model) { width in
            DesktopMenuBarLyricsController.shared.statusItem?.length = width
        }
        .environment(\.locale, model.settings.appLanguage.locale)

        // The lyric is drawn in its own window over the (empty) button.
        // macOS mirrors a status item into every display's menu bar by
        // re-laying out and snapshotting the button's views whenever they
        // redraw. With an animated lyric inside the button that runs for
        // every frame and every display, saturating the main thread. An
        // empty button gives it nothing to mirror.
        let panel = DesktopMenuBarLyricsOverlayPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(
            rawValue: Int(CGWindowLevelForKey(.statusWindow)) + 1
        )
        panel.collectionBehavior = [
            .canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary,
        ]
        let hostingView = NSHostingView(rootView: AnyView(rootView))
        hostingView.sizingOptions = []
        panel.contentView = hostingView

        statusItem = item
        overlay = panel
        DispatchQueue.main.async {
            DesktopMenuBarLyricsController.shared.attachOverlay(attempt: 0)
        }
    }

    /// Follows the status item's window: its frame (the item moves when its
    /// width changes or it switches displays), its visibility (hidden menu
    /// bar, full-screen apps) and the menu bar's appearance.
    private func attachOverlay(attempt: Int) {
        guard let button = statusItem?.button else { return }
        guard let window = button.window else {
            // The status window can appear a moment after the item.
            guard attempt < 20 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                DesktopMenuBarLyricsController.shared.attachOverlay(
                    attempt: attempt + 1
                )
            }
            return
        }

        let center = NotificationCenter.default
        let windowNotifications: [Notification.Name] = [
            NSWindow.didMoveNotification,
            NSWindow.didResizeNotification,
            NSWindow.didChangeScreenNotification,
            NSWindow.didChangeOcclusionStateNotification,
        ]
        statusWindowObservers = windowNotifications.map { name in
            center.addObserver(forName: name, object: window, queue: .main) { _ in
                MainActor.assumeIsolated {
                    DesktopMenuBarLyricsController.shared.updateOverlayFrame()
                }
            }
        }
        statusWindowObservers.append(
            center.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { _ in
                MainActor.assumeIsolated {
                    DesktopMenuBarLyricsController.shared.updateOverlayFrame()
                }
            }
        )
        appearanceObservation = button.observe(
            \.effectiveAppearance,
            options: [.initial, .new]
        ) { button, _ in
            // AppKit changes `effectiveAppearance` on the main thread.
            MainActor.assumeIsolated {
                DesktopMenuBarLyricsController.shared.overlay?.appearance =
                    button.effectiveAppearance
            }
        }
        updateOverlayFrame()
    }

    /// Horizontal span of the camera notch on the screen that `frame` is
    /// on, if that screen has one. The status window's `screen` can lag
    /// behind when the menu bar moves between displays, so the screen is
    /// found from the frame itself.
    private static func notchRange(containing frame: CGRect) -> ClosedRange<CGFloat>? {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard let screen = NSScreen.screens.first(where: {
                  $0.frame.contains(center)
              }),
              let left = screen.auxiliaryTopLeftArea,
              let right = screen.auxiliaryTopRightArea,
              right.minX > left.maxX else {
            return nil
        }
        return left.maxX...right.minX
    }

    private func updateOverlayFrame() {
        guard let overlay,
              let button = statusItem?.button,
              let window = button.window else { return }
        let buttonFrame = window.convertToScreen(
            button.convert(button.bounds, to: nil)
        )
        // macOS draws nothing under the camera notch. An item reaching into
        // it would show a lyric cut off by the notch, so show none instead.
        let isUnderNotch = Self.notchRange(containing: buttonFrame).map {
            buttonFrame.maxX > $0.lowerBound && buttonFrame.minX < $0.upperBound
        } ?? false
        if window.isVisible,
           window.occlusionState.contains(.visible),
           !isUnderNotch {
            // Horizontally match the button; vertically match the menu bar
            // itself. The status window is taller than the bar and the
            // button sits a little low in it, while the overlay's bounds are
            // what centre and clip the lyric (words rising in from below
            // must not show under the bar).
            var frame = buttonFrame
            if let screen = window.screen {
                let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
                if menuBarHeight > 0 {
                    frame.origin.y = screen.frame.maxY - menuBarHeight
                    frame.size.height = menuBarHeight
                }
            }
            overlay.setFrame(frame, display: true)
            overlay.orderFrontRegardless()
        } else {
            overlay.orderOut(nil)
        }
    }

    private func removeStatusItem() {
        statusWindowObservers.forEach(NotificationCenter.default.removeObserver)
        statusWindowObservers = []
        appearanceObservation = nil
        overlay?.orderOut(nil)
        overlay?.contentView = nil
        overlay = nil
        guard let statusItem else { return }
        NSStatusBar.system.removeStatusItem(statusItem)
        self.statusItem = nil
    }

    // MARK: - Menu

    @objc private func statusItemClicked(_ sender: Any?) {
        guard let statusItem, let button = statusItem.button else { return }
        // Attach the menu only for this click so the button keeps routing
        // clicks here and the menu is rebuilt with the current state.
        statusItem.menu = makeMenu()
        button.performClick(nil)
        statusItem.menu = nil
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        guard let model else { return menu }

        let player = model.player
        let hasSong = player.currentSong != nil

        if let song = player.currentSong {
            let header = NSMenuItem(title: song.name, action: nil, keyEquivalent: "")
            header.isEnabled = false
            if !song.artistText.isEmpty {
                header.toolTip = song.artistText
            }
            menu.addItem(header)
            menu.addItem(.separator())
        }

        menu.addItem(item(
            L10n.string(player.isPlaying ? "ui.player.pause" : "ui.common.play"),
            #selector(togglePlayback),
            isEnabled: hasSong
        ))
        menu.addItem(item(
            L10n.string("ui.player.next"),
            #selector(playNext),
            isEnabled: hasSong
        ))
        menu.addItem(item(
            L10n.string("ui.player.previous"),
            #selector(playPrevious),
            isEnabled: hasSong
        ))

        menu.addItem(.separator())
        let romanizationItem = item(
            L10n.string("ui.desktop.menu_bar_lyrics.show_romanization"),
            #selector(toggleRomanization)
        )
        romanizationItem.state =
            model.settings.menuBarLyrics.showsRomanization ? .on : .off
        menu.addItem(romanizationItem)
        menu.addItem(item(
            L10n.string("ui.floating_lyrics.title"),
            #selector(showFloatingLyrics)
        ))
        menu.addItem(item(
            L10n.string("ui.floating_lyrics.open_main"),
            #selector(openMainWindow)
        ))
        menu.addItem(item(
            L10n.string("ui.desktop.menu_bar_lyrics.open_settings"),
            #selector(openSettings)
        ))

        menu.addItem(.separator())
        menu.addItem(item(
            L10n.string("ui.desktop.menu_bar_lyrics.hide"),
            #selector(hideMenuBarLyrics)
        ))
        return menu
    }

    private func item(
        _ title: String,
        _ action: Selector,
        isEnabled: Bool = true
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.isEnabled = isEnabled
        return item
    }

    @objc private func togglePlayback() {
        model?.player.togglePlayback()
    }

    @objc private func playNext() {
        guard let player = model?.player else { return }
        Task { await player.next() }
    }

    @objc private func playPrevious() {
        guard let player = model?.player else { return }
        Task { await player.previous() }
    }

    @objc private func toggleRomanization() {
        model?.settings.menuBarLyrics.showsRomanization.toggle()
    }

    @objc private func showFloatingLyrics() {
        guard let model else { return }
        DesktopFloatingLyricsPanelController.shared.show(
            model: model,
            showMain: showMain
        )
    }

    @objc private func openMainWindow() {
        showMain()
    }

    @objc private func openSettings() {
        // `showSettingsWindow:` no longer reaches the SwiftUI Settings scene;
        // go through the `openSettings` action handed over by the root view.
        DesktopSettingsRoute.shared.open(.menuBarLyrics)
        showSettings()
    }

    @objc private func hideMenuBarLyrics() {
        model?.settings.menuBarLyrics.isEnabled = false
    }
}

/// Borderless panel that never takes focus; clicks pass through to the
/// status item button underneath.
private final class DesktopMenuBarLyricsOverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
