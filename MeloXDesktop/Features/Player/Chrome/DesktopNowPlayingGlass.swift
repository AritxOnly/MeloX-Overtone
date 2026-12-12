import SwiftUI

struct DesktopNowPlayingGlassCapsule: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(
                .clear.interactive(),
                in: .capsule
            )
        } else {
            content
                .overlay {
                    Capsule()
                        .stroke(.white.opacity(0.32), lineWidth: 0.75)
                        .allowsHitTesting(false)
                }
        }
    }
}

/// Sizes the glass disc from the same layout scale as its glyph. A fixed
/// diameter would let the icon grow past the disc once a full-screen window
/// raises `elementScale` above 1.
struct DesktopNowPlayingCircularGlass: ViewModifier {
    var scale: CGFloat = 1

    func body(content: Content) -> some View {
        content
            .frame(width: 28 * scale, height: 28 * scale)
            .foregroundStyle(.white)
            .background(.white.opacity(0.12), in: .circle)
            .overlay {
                Circle()
                    .stroke(.white.opacity(0.10), lineWidth: 0.5)
            }
            .contentShape(.circle)
    }
}
