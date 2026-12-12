import AppKit
import AVFoundation
import SwiftUI

struct DesktopMotionArtwork: NSViewRepresentable {
    let url: URL
    let playing: Bool
    let readinessChanged: (Bool) -> Void

    final class Surface: NSView {
        let video = AVPlayerLayer()
        private let queue = AVQueuePlayer()
        private var loop: AVPlayerLooper?
        private var source: URL?
        private var observation: NSKeyValueObservation?

        func observeReadiness(_ changed: @escaping (Bool) -> Void) {
            observation = video.observe(\.isReadyForDisplay, options: [.new]) { layer, _ in
                let ready = layer.isReadyForDisplay
                DispatchQueue.main.async { changed(ready) }
            }
        }

        override init(frame: NSRect) {
            super.init(frame: frame)
            wantsLayer = true
            queue.isMuted = true
            queue.preventsDisplaySleepDuringVideoPlayback = false
            video.player = queue
            video.videoGravity = .resizeAspectFill
            layer?.addSublayer(video)
        }

        required init?(coder: NSCoder) { nil }

        override func layout() {
            super.layout()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            video.frame = bounds
            CATransaction.commit()
        }

        func update(url: URL, playing: Bool) {
            if source != url {
                stop()
                source = url
                loop = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
            }
            if playing { queue.play() } else { queue.pause() }
        }

        func stop() {
            queue.pause()
            loop?.disableLooping()
            loop = nil
            queue.removeAllItems()
            source = nil
        }
    }

    func makeNSView(context: Context) -> Surface {
        let surface = Surface(frame: .zero)
        surface.observeReadiness(readinessChanged)
        return surface
    }
    func updateNSView(_ view: Surface, context: Context) { view.update(url: url, playing: playing) }
    static func dismantleNSView(_ view: Surface, coordinator: ()) { view.stop() }
}
