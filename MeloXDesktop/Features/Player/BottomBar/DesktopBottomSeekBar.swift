import SwiftUI

struct DesktopBottomSeekBar: View {
    @Environment(DesktopAppModel.self) private var model
    @State private var scrub = PlaybackScrub()
    let isExpanded: Bool

    var body: some View {
        let duration = max(model.player.duration, 1)
        let slider = Slider(value: scrub.binding(for: model.player, maximum: duration),
                            in: 0...duration,
                            onEditingChanged: { scrub.editing($0, player: model.player) })
            .controlSize(.mini)
            .tint(.secondary)
            .accessibilityLabel("ui.desktop.player.playback_progress")
        if #available(macOS 26, *) {
            slider.sliderThumbVisibility(isExpanded ? .visible : .hidden)
        } else {
            slider
        }
    }
}
