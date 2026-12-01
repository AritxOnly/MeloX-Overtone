import Intents
import MediaPlayer
import OSLog
import UIKit

@MainActor
final class MeloXAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        guard identifier == DownloadTransferClient.identifier else { completionHandler(); return }
        DownloadTransferClient.shared.handleEvents(completion: completionHandler)
    }

    func application(_ application: UIApplication, handlerFor intent: INIntent) -> Any? {
        guard intent is INPlayMediaIntent else { return nil }
        return PlaybackIntentHandler.shared
    }
}

@MainActor
final class PlaybackIntentHandler: NSObject, @preconcurrency INPlayMediaIntentHandling {
    static let shared = PlaybackIntentHandler()

    private static let queueIdentifier = "overtone:resume-queue"
    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "Overtone",
        category: "PlaybackSuggestions"
    )

    weak var player: PlayerStore?

    static func donateResumeQueue(for song: Song) {
        let queue = INMediaItem(
            identifier: queueIdentifier,
            title: L10n.string("ui.player.continue_playing"),
            type: song.isPodcastProgram ? .podcastPlaylist : .playlist,
            artwork: artwork(for: song),
            artist: nil
        )
        let intent = INPlayMediaIntent(
            mediaItems: nil,
            mediaContainer: queue,
            playShuffled: nil,
            playbackRepeatMode: .unknown,
            resumePlayback: nil,
            playbackQueueLocation: .unknown,
            playbackSpeed: nil,
            mediaSearch: nil
        )
        INInteraction(intent: intent, response: nil).donate { [logger] error in
            if let error {
                logger.error("Playback suggestion donation failed: \(error.localizedDescription, privacy: .private)")
            }
        }
    }

    func confirm(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse {
        guard Self.requestsResumeQueue(intent),
              let song = player?.songForSystemPlayback else {
            return INPlayMediaIntentResponse(code: .failure, userActivity: nil)
        }
        let response = INPlayMediaIntentResponse(code: .ready, userActivity: nil)
        response.nowPlayingInfo = Self.nowPlayingInfo(for: song)
        return response
    }

    func handle(intent: INPlayMediaIntent) async -> INPlayMediaIntentResponse {
        guard Self.requestsResumeQueue(intent),
              await player?.playFromSystem() == true else {
            return INPlayMediaIntentResponse(code: .failure, userActivity: nil)
        }

        let response = INPlayMediaIntentResponse(code: .success, userActivity: nil)
        if let song = player?.currentSong {
            response.nowPlayingInfo = Self.nowPlayingInfo(for: song)
        }
        return response
    }

    private static func nowPlayingInfo(for song: Song) -> [String: Any] {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.artistText,
            MPMediaItemPropertyMediaType: song.isPodcastProgram
                ? MPMediaType.podcast.rawValue : MPMediaType.music.rawValue,
            MPMediaItemPropertyPlaybackDuration: TimeInterval(song.durationMS) / 1_000
        ]
        info[MPMediaItemPropertyAlbumTitle] = song.album?.name
        info[MPMediaItemPropertyPodcastTitle] = song.podcastMetadata?.radioName
        info[MPMediaItemPropertyArtwork] = artwork(for: song)
        return info
    }

    private static func artwork(for song: Song) -> INImage? {
        guard let url = song.album?.artworkURL else { return nil }
        if url.isFileURL { return INImage(url: url) }
        // A suggestion should be available even when the cover isn't cached.
        guard let cached = URLCache.shared.cachedResponse(for: URLRequest(url: url)),
              let thumbnail = ArtworkThumbnailEncoder.jpegData(from: cached.data) else { return nil }
        return INImage(imageData: thumbnail)
    }

    private static func requestsResumeQueue(_ intent: INPlayMediaIntent) -> Bool {
        if let container = intent.mediaContainer {
            return container.identifier == queueIdentifier
        }
        if let items = intent.mediaItems, !items.isEmpty {
            return items.count == 1 && items.first?.identifier == queueIdentifier
        }
        guard let search = intent.mediaSearch else { return true }
        if let identifier = search.mediaIdentifier {
            return identifier == queueIdentifier
        }
        // A general request can resume the queue. A named request needs a matching item.
        return search.mediaName == nil
            && search.artistName == nil
            && search.albumName == nil
            && search.genreNames?.isEmpty != false
            && search.moodNames?.isEmpty != false
            && search.releaseDate == nil
    }
}
