import SwiftUI

struct DesktopNowPlayingProgress: View {
    @Environment(DesktopAppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var scrub = PlaybackScrub()
    @State private var inactiveProgress: TimeInterval = 0

    let tint: Color
    let isActive: Bool
    var scale: CGFloat = 1

    private var contentScale: CGFloat {
        max(scale, 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            progressSlider

            HStack {
                Text(format(elapsedSecond))
                    .contentTransition(
                        .numericText(value: Double(elapsedSecond))
                    )
                    .transaction { transaction in
                        guard let numericTextAnimation else { return }
                        transaction.animation = numericTextAnimation
                    }

                Spacer()

                Text("−\(format(remainingSecond))")
                    .contentTransition(
                        .numericText(value: Double(remainingSecond))
                    )
                    .transaction { transaction in
                        guard let numericTextAnimation else { return }
                        transaction.animation = numericTextAnimation
                    }
            }
            .font(
                .system(size: 10 * contentScale)
                    .monospacedDigit()
            )
            .foregroundStyle(tint.opacity(0.82))
            .padding(.top, 3 * contentScale)
        }
        .onChange(of: isActive, initial: true) { _, isActive in
            guard !isActive else { return }
            inactiveProgress = model.player.progress
        }
    }

    private var progressSlider: some View {
        Slider(value: scrub.binding(for: model.player, maximum: maximumProgress),
               in: 0...maximumProgress,
               onEditingChanged: { scrub.editing($0, player: model.player) })
            .controlSize(.regular)
            .tint(tint)
            .accessibilityLabel("ui.desktop.player.playback_progress")
            .accessibilityValue("\(format(elapsedSecond)) / \(format(totalSecond))")
    }

    private var displayedProgress: TimeInterval {
        min(
            max(
                isActive ? scrub.position(for: model.player) : inactiveProgress,
                0
            ),
            max(model.player.duration, 0)
        )
    }

    private var maximumProgress: TimeInterval {
        max(model.player.duration, 1)
    }

    private var elapsedSecond: Int {
        max(Int(displayedProgress), 0)
    }

    private var remainingSecond: Int {
        max(Int(max(model.player.duration - displayedProgress, 0)), 0)
    }

    private var totalSecond: Int {
        max(Int(max(model.player.duration, 0)), 0)
    }

    private var numericTextAnimation: Animation? {
        guard !reduceMotion, scrub.preview != nil else { return nil }
        return .smooth(duration: 0.18)
    }

    private func format(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
