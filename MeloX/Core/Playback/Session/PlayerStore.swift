import Foundation
import Observation
import OSLog

private enum LyricsLiveActivityPublication: Equatable {
    case inactive
    case content(LyricsLiveActivityPublicationSignature)
}

private struct LyricsLiveActivityPublicationSignature: Equatable {
    let songID: Int
    let currentLyricID: LyricLine.ID?
    let nextLyricID: LyricLine.ID?
    let isPlaying: Bool
    let title: String
    let subtitle: String
    let compactText: String
    let compactScrollDistancePoints: Int
    let artworkURL: URL?
    let preferences: LyricsLiveActivityPreferences
    let durationMilliseconds: Int
}

private struct ListenTogetherSavedPlaybackOptions {
    let repeatMode: RepeatMode
    let wasShuffled: Bool
    let autoplayEnabled: Bool
    let autoMixEnabled: Bool
}

@MainActor
@Observable
final class PlayerStore {
    private static let beatAnalysisLogger = Logger(
        subsystem:
            Bundle.main.bundleIdentifier
                ?? "MeloX",
        category: "BeatNet"
    )

    private(set) var currentSong: Song?
    private(set) var isPlaying = false
    private(set) var progress: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var seekRevision = 0
    private(set) var isLoading = false
    private(set) var playbackIssue: PlaybackIssue?
    private(set) var volume: Double = 1
    private(set) var isListenTogetherSessionActive = false
    private(set) var isHeartModeActive = false
    private var roamingSession: UUID?
    @ObservationIgnored private var pendingRoamingAdvance: UUID?
    @ObservationIgnored private var roamingPage: Task<Void, Error>?
    var isPrivateRoaming: Bool { roamingSession != nil }

    private(set) var repeatMode: RepeatMode = .off
    private(set) var isAutoplayEnabled = false
    private(set) var isAutoMixEnabled = false
    private(set) var autoMixTransitionProgress: Double?
    private(set) var autoMixTransitionKind:
        AutoMixTransitionKind?
    private(set) var autoMixIncomingSongName: String?
    private(set) var queueModeIndicator:
        QueuePlaybackModeIndicator?
    private(set) var currentBeatTimeline:
        PlaybackBeatTimeline?
    private(set) var beatAnalysisStatus:
        PlaybackBeatAnalysisStatus = .idle
    private(set) var effectivePlaybackQuality: MusicQuality?
    private(set) var sleepTimer: PlaybackSleepTimer

    var rowMeterLevels: SIMD8<Float>? { engine.rowMeterLevels }

    var currentAudioSpectrum: PlaybackAudioSpectrumSnapshot {
        engine.audioSpectrumSnapshot
    }

    var availablePlaybackQualities: [MusicQuality] {
        guard currentSong != nil else { return [] }
        guard !isResolvingCurrentSongAudioAvailability else { return [] }
        if currentSongAudioAvailability.isKnown {
            return MusicQuality.allCases.filter { quality in
                currentSongAudioAvailability.supports(
                    apiLevel: quality.apiLevel
                ) == true || quality == effectivePlaybackQuality
            }
        }
        return effectivePlaybackQuality.map { [$0] } ?? []
    }

    private var playbackQueue = PlaybackQueue()

    var queue: [Song] { playbackQueue.songs }
    var currentIndex: Int { playbackQueue.currentIndex }
    var isShuffled: Bool { playbackQueue.isShuffled }
    var unplayedQueueIndices: [Int] {
        playbackQueue.upcomingIndices(wraps: false)
    }
    var upcomingQueueIndices: [Int] {
        playbackQueue.upcomingIndices(
            wraps: repeatMode == .all && !isPrivateRoaming
        )
    }
    var queueModeBadgeSystemImage: String? {
        queueModeIndicator?.systemImage
    }
    @ObservationIgnored
    var onListenTogetherTransport: ((ListenTogetherCommandType, Int?) -> Void)?

    @ObservationIgnored
    var onListenTogetherQueueEdit: (() -> Void)?

    var listenTogetherDisplaySongIDs: [Int] {
        queue.map(\.id)
    }
    /// Room playlist reports stay in display order. Shuffle only chooses the
    /// next track on this device; publishing the permutation makes the server
    /// echo a reordered queue back to both sides.
    var listenTogetherRandomSongIDs: [Int] {
        listenTogetherDisplaySongIDs
    }
    /// True while this device is resolving the next listen-together track and
    /// intends to play it. `isPlaying` is still false during that gap.
    var isPreparingListenTogetherAutoplay: Bool {
        isListenTogetherSessionActive
            && currentLoadShouldAutoplay
            && (isLoading || isResolvingSource)
    }
    var listenTogetherReportedPlaying: Bool {
        isPlaying || isPreparingListenTogetherAutoplay
    }
    var isAutoMixTransitioning: Bool {
        autoMixTransitionProgress != nil
    }
    var canPlayNext: Bool {
        isPrivateRoaming || isAutoplayEnabled
            || (
                queue.count > 1
                    && playbackQueue.canMove(
                        by: 1,
                        wraps: repeatMode == .all
                    )
            )
    }

    @ObservationIgnored
    private let api: NeteaseAPI

    private var currentSongAudioAvailability:
        SongAudioAvailability = .unknown

    private var isResolvingCurrentSongAudioAvailability = false

    @ObservationIgnored
    private var detailedPlaybackSongs: [Song.ID: Song] = [:]

    @ObservationIgnored
    private var audioAvailabilityTask: Task<Void, Never>?

    @ObservationIgnored
    private let settings: AppSettings

    @ObservationIgnored
    private let downloads: DownloadStore

    @ObservationIgnored
    private let library: LibraryStore

    @ObservationIgnored
    private let engine: AudioPlaybackEngine

    @ObservationIgnored
    private let beatAnalyzer: AutoMixAudioAnalyzer

    @ObservationIgnored
    private let autoMixCoordinator:
        AutoMixPlaybackCoordinator

    @ObservationIgnored
    private let nowPlayingSession: NowPlayingSession
    var motionArtwork: MotionArtworkSource? { nowPlayingSession.motion.source }

    @ObservationIgnored
    private let lyricsLiveActivityController:
        LyricsLiveActivityController

    @ObservationIgnored
    private let lyricsNotificationController:
        LyricsNotificationController

    @ObservationIgnored
    private let persistence: PlaybackPersistence

    @ObservationIgnored
    private let historyRecorder: PlaybackHistoryRecorder

    @ObservationIgnored
    private var loadGeneration = 0

    @ObservationIgnored
    private var beatAnalysisGeneration = 0

    @ObservationIgnored
    private var beatAnalysisTask:
        Task<Void, Never>?

    @ObservationIgnored
    private var isResolvingSource = false

    @ObservationIgnored
    private var hasRestoredPlayback = false

    @ObservationIgnored
    private(set) var hasReceivedSystemPlayRequest = false

    @ObservationIgnored
    private var mediaSuggestionLoadGeneration: Int?

    @ObservationIgnored
    private var shouldResumeAfterInterruption = false

    @ObservationIgnored
    private var lastPersistedSecond = -1

    @ObservationIgnored
    private var playbackTimelineClock = PlaybackTimelineClock()

    @ObservationIgnored
    private var historySourceID: Int?

    @ObservationIgnored
    private var hasRecordedCurrentStart = false

    @ObservationIgnored
    private var isUsingDownloadedSource = false

    var isWaitingToPlay: Bool { isLoading && currentLoadShouldAutoplay }

    @ObservationIgnored
    private var sourcePrefetch: Task<Void, Never>?
    @ObservationIgnored private var prefetchedSongID: Int?
    @ObservationIgnored private var gaplessPreparation: Task<Void, Never>?

    private var currentLoadShouldAutoplay = false

    /// Engine failures retried for this song before the unavailable alert.
    private var playbackRecoveryAttempts = 0

    @ObservationIgnored
    private var playbackRoute = MusicPlaybackRoute()

    @ObservationIgnored
    private var currentPlaybackSource: PlaybackSource?

    @ObservationIgnored
    private var isLoadingAutoplayRecommendations = false

    @ObservationIgnored
    private var nowPlayingLyricsSongID: Int?

    @ObservationIgnored
    private var nowPlayingLyrics: [LyricLine] = []

    @ObservationIgnored
    private var publishedNowPlayingLyricID: LyricLine.ID?

    @ObservationIgnored
    private var publishedLyricsLiveActivity:
        LyricsLiveActivityPublication?

    @ObservationIgnored
    private var listenTogetherSavedPlaybackOptions:
        ListenTogetherSavedPlaybackOptions?

    /// Set when the user changes shuffle or repeat after the room session
    /// starts, so the initial server snapshot cannot overwrite that choice.
    private var listenTogetherPlayModeTouched = false

    init(
        api: NeteaseAPI,
        library: LibraryStore,
        settings: AppSettings,
        downloads: DownloadStore,
        lyricsNotificationController:
            LyricsNotificationController,
        persistence: PlaybackPersistence? = nil,
        onPlaybackRecorded: @escaping (Song) -> Void = { _ in }
    ) {
        self.api = api
        self.settings = settings
        self.downloads = downloads
        self.library = library
        self.persistence = persistence ?? PlaybackPersistence()
        historyRecorder = PlaybackHistoryRecorder(
            api: api,
            settings: settings,
            onRecorded: onPlaybackRecorded
        )
        let engine = AudioPlaybackEngine(
            equalizerConfiguration: settings.equalizer.configuration
        )
        self.engine = engine
        let beatAnalyzer = AutoMixAudioAnalyzer()
        self.beatAnalyzer = beatAnalyzer
        autoMixCoordinator = AutoMixPlaybackCoordinator(
            api: api,
            downloads: downloads,
            engine: engine,
            analyzer: beatAnalyzer
        )
        nowPlayingSession = NowPlayingSession(library: library, api: api, settings: settings)
        lyricsLiveActivityController = LyricsLiveActivityController()
        self.lyricsNotificationController =
            lyricsNotificationController
        sleepTimer = PlaybackSleepTimer()
        bindEngine()
        bindAutoMixCoordinator()
        bindRemoteCommands()
        AudioPlaybackSessionConfigurator.preferredMixMode =
            settings.alwaysMixesWithOtherApps
            ? .mixWithOthers
            : .exclusive
        applyVolumeControlMode()
        sleepTimer.setExpirationHandler { [weak self] in
            guard let self else { return }
            self.setLocalPlaybackIntent(false)
            self.persistSnapshot()
        }
    }

    func restore() async {
        guard restoreQueueIfNeeded() else { return }
        await loadCurrentSong(autoplay: false, startAt: progress)
    }

    private func restoreQueueIfNeeded() -> Bool {
        guard !hasRestoredPlayback else { return false }
        hasRestoredPlayback = true
        guard queue.isEmpty else { return false }
        #if DEBUG && targetEnvironment(simulator)
        if MeloXDesignPreview.isEnabled {
            playbackQueue.replace(with: MeloXDesignPreview.songs, startingAt: 0)
            currentSong = playbackQueue.currentSong
            duration = 214
            progress = 36
            reanchorPlaybackTimeline(to: progress, rate: 0)
            return false
        }
        #endif
        guard let snapshot = persistence.load(), !snapshot.queue.isEmpty else {
            lyricsLiveActivityController.synchronize(with: nil)
            lyricsNotificationController.clear()
            return false
        }

        playbackQueue.restore(
            songs: snapshot.queue,
            currentIndex: snapshot.currentIndex,
            isShuffled: snapshot.isShuffled,
            shuffledOrder: snapshot.shuffledOrder,
            albumTrackCount: snapshot.albumTrackCount ?? 0
        )
        currentSong = playbackQueue.currentSong
        duration = TimeInterval(currentSong?.durationMS ?? 0) / 1_000
        progress = clampedPlaybackPosition(snapshot.progress)
        reanchorPlaybackTimeline(to: progress, rate: 0)
        repeatMode = RepeatMode(rawValue: snapshot.repeatMode) ?? .off
        volume = min(max(snapshot.volume, 0), 1)
        historySourceID = snapshot.historySourceID
        roamingSession = snapshot.privateRoamingEnabled == true && !settings.cookie.isEmpty ? UUID() : nil
        isHeartModeActive = snapshot.heartModeEnabled ?? false
        isAutoplayEnabled = snapshot.autoplayEnabled ?? false
        isAutoMixEnabled = snapshot.autoMixEnabled ?? false
        updateQueueModeIndicator(
            preferred: snapshot.queueModeIndicator.flatMap(
                QueuePlaybackModeIndicator.init(rawValue:)
            )
        )
        applyVolumeControlMode()

        return true
    }

    func beginListenTogetherSession() {
        guard listenTogetherSavedPlaybackOptions == nil else { return }
        listenTogetherSavedPlaybackOptions =
            ListenTogetherSavedPlaybackOptions(
                repeatMode: repeatMode,
                wasShuffled: isShuffled,
                autoplayEnabled: isAutoplayEnabled,
                autoMixEnabled: isAutoMixEnabled
            )
        isListenTogetherSessionActive = true
        listenTogetherPlayModeTouched = false
        repeatMode = .all
        if isShuffled {
            playbackQueue.toggleShuffle()
        }
        isAutoplayEnabled = false
        isAutoMixEnabled = false
        endPrivateRoaming()
        isHeartModeActive = false
        cancelAutoMixPreparation()
        updateQueueModeIndicator()
        persistSnapshot()
    }

    func endListenTogetherSession() {
        guard let saved = listenTogetherSavedPlaybackOptions else {
            return
        }
        listenTogetherSavedPlaybackOptions = nil
        isListenTogetherSessionActive = false
        listenTogetherPlayModeTouched = false
        repeatMode = saved.repeatMode
        if isShuffled != saved.wasShuffled {
            playbackQueue.toggleShuffle()
        }
        isAutoplayEnabled = saved.autoplayEnabled
        isAutoMixEnabled = saved.autoMixEnabled
        updateQueueModeIndicator()
        persistSnapshot()
        prepareAutoMixIfNeeded()
    }

    func synchronizeListenTogetherPlayback(
        songs: [Song],
        targetSongID: Int,
        progress targetProgress: TimeInterval,
        isPlaying shouldPlay: Bool,
        adoptsRoomPlayMode: Bool,
        playMode: String?
    ) async {
        guard !songs.isEmpty,
              let targetIndex = songs.firstIndex(where: {
                  $0.id == targetSongID
              }) else {
            return
        }

        endPrivateRoaming()
        isHeartModeActive = false
        if adoptsRoomPlayMode, !listenTogetherPlayModeTouched {
            applyListenTogetherPlayMode(playMode)
        }
        let queueChanged = songs.map(\.id) != queue.map(\.id)
        let songChanged = currentSong?.id != targetSongID

        if songChanged {
            recordCurrentPlayback()
        }
        if queueChanged || currentIndex != targetIndex {
            adoptListenTogetherQueue(
                songs: songs,
                targetIndex: targetIndex
            )
        }

        if !songChanged, isResolvingSource {
            currentLoadShouldAutoplay = shouldPlay
            let clamped = clampedPlaybackPosition(targetProgress)
            progress = clamped
            reanchorPlaybackTimeline(to: clamped, rate: 0)
            updateNowPlayingState()
            persistSnapshot()
            return
        }

        if songChanged || !engine.hasCurrentItem {
            hasRecordedCurrentStart = false
            await loadCurrentSong(
                autoplay: shouldPlay,
                startAt: max(targetProgress, 0)
            )
            return
        }

        currentSong = songs[targetIndex]
        nowPlayingSession.setSong(
            songs[targetIndex],
            duration: duration,
            queueIndex: currentIndex,
            queueCount: queue.count,
            lyricsDisplaySettings:
                nowPlayingLyricsDisplaySettings
        )

        if abs(estimatedProgress() - targetProgress) > 0.35 {
            seek(to: targetProgress, reportsToRoom: false)
        }

        currentLoadShouldAutoplay = shouldPlay
        if shouldPlay {
            playbackIssue = nil
            engine.play()
        } else {
            engine.pause()
        }
        updateNowPlayingState()
        persistSnapshot()
    }

    func synchronizeListenTogetherQueue(songs: [Song]) {
        guard let currentSong,
              let index = songs.firstIndex(where: { $0.id == currentSong.id }),
              songs.map(\.id) != queue.map(\.id) else { return }
        adoptListenTogetherQueue(songs: songs, targetIndex: index)
        nowPlayingSession.setSong(
            currentSong,
            duration: duration,
            queueIndex: currentIndex,
            queueCount: queue.count,
            lyricsDisplaySettings: nowPlayingLyricsDisplaySettings
        )
        updateNowPlayingState()
        persistSnapshot()
    }

    private func adoptListenTogetherQueue(
        songs: [Song],
        targetIndex: Int
    ) {
        let queueChanged = songs.map(\.id) != queue.map(\.id)
        if queueChanged {
            cancelAutoMixPreparation()
            playbackQueue.replace(
                with: songs,
                startingAt: targetIndex
            )
            historySourceID = nil
        } else if currentIndex != targetIndex {
            _ = playbackQueue.select(index: targetIndex)
        }
    }

    private func applyListenTogetherPlayMode(_ playMode: String?) {
        guard isListenTogetherSessionActive,
              let mode = playMode?.uppercased() else {
            return
        }
        if mode.contains("SINGLE") {
            repeatMode = .one
        } else if mode.contains("LOOP") {
            repeatMode = .all
        } else {
            repeatMode = .off
        }
        updateQueueModeIndicator()
    }

    func play(
        _ song: Song,
        in songs: [Song]? = nil,
        sourceID: Int? = nil,
        isFullAlbum: Bool = false,
        startAt: TimeInterval = 0
    ) async {
        let formerQueueIDs = listenTogetherDisplaySongIDs
        recordCurrentPlayback()
        if songs != nil || !queue.contains(where: { $0.id == song.id }) { endPrivateRoaming() }
        isHeartModeActive = false
        if let songs, !songs.isEmpty {
            let index = songs.firstIndex(where: { $0.id == song.id }) ?? 0
            playbackQueue.replace(with: songs, startingAt: index, isFullAlbum: isFullAlbum)
            historySourceID = sourceID
        } else if let existingIndex = queue.firstIndex(where: { $0.id == song.id }) {
            _ = playbackQueue.select(index: existingIndex)
        } else {
            playbackQueue.replace(with: [song], startingAt: 0)
            historySourceID = sourceID
        }
        hasRecordedCurrentStart = false
        let maximumPosition = TimeInterval(song.durationMS) / 1_000
        let playbackPosition = maximumPosition > 0
            ? max(0, min(startAt, maximumPosition))
            : max(0, startAt)
        mediaSuggestionLoadGeneration = loadGeneration + 1
        await loadCurrentSong(
            autoplay: true,
            startAt: playbackPosition,
            reportsToRoom: true,
            queueChanged: formerQueueIDs != listenTogetherDisplaySongIDs
        )
    }

    func playAll(_ songs: [Song], shuffled: Bool = false, sourceID: Int? = nil, isFullAlbum: Bool = false) async {
        await replaceQueueAndPlay(
            songs,
            sourceID: sourceID,
            activatesHeartMode: false,
            shuffled: shuffled,
            donatesMediaSuggestion: true,
            isFullAlbum: isFullAlbum
        )
    }

    func startPrivateRoaming(with songs: [Song]) async {
        var seen = Set<Int>()
        await replaceQueueAndPlay(
            songs.filter { seen.insert($0.id).inserted }, sourceID: nil,
            activatesHeartMode: false, privateRoaming: true,
            shuffled: false, donatesMediaSuggestion: true
        )
    }

    private func endPrivateRoaming() {
        roamingPage?.cancel()
        roamingPage = nil
        roamingSession = nil
    }

    func loadRoamingPage() async throws {
        guard let session = roamingSession else { return }
        if let roamingPage { return try await roamingPage.value }
        let cookie = settings.cookie
        guard !cookie.isEmpty else { throw APIError.notLoggedIn }
        let task = Task { @MainActor in
            defer { if roamingSession == session { roamingPage = nil } }
            // The radio endpoint serves small batches and can repeat the previous batch.
            for _ in 0..<3 {
                let batch = try await api.personalFM()
                try Task.checkCancellation()
                guard roamingSession == session, cookie == settings.cookie else { throw CancellationError() }
                var known = Set(queue.map(\.id))
                let newSongs = batch.filter { known.insert($0.id).inserted }
                if !newSongs.isEmpty {
                    playbackQueue.append(contentsOf: newSongs)
                    persistSnapshot()
                    return
                }
            }
            throw APIError.server(statusCode: 200, message: L10n.string("ui.home.error.no_playable_recommendations"))
        }
        roamingPage = task
        try await task.value
    }

    func playHeartMode(
        playlistID: Int,
        seedSongID: Int
    ) async throws {
        let songs = try await api.intelligenceModeSongs(
            seedSongID: seedSongID,
            playlistID: playlistID
        )
        try Task.checkCancellation()
        await replaceQueueAndPlay(
            songs,
            sourceID: playlistID,
            activatesHeartMode: true
        )
    }

    func disableHeartMode() {
        guard isHeartModeActive else { return }
        isHeartModeActive = false
        persistSnapshot()
    }

    private func replaceQueueAndPlay(
        _ songs: [Song],
        sourceID: Int?,
        activatesHeartMode: Bool,
        privateRoaming: Bool = false,
        shuffled: Bool? = nil,
        donatesMediaSuggestion: Bool = false,
        isFullAlbum: Bool = false
    ) async {
        guard !songs.isEmpty else { return }
        recordCurrentPlayback()
        let queueChanged = songs.map(\.id) != listenTogetherDisplaySongIDs
        let firstIndex = shuffled == true ? songs.indices.randomElement() ?? 0 : 0
        playbackQueue.replace(with: songs, startingAt: firstIndex, shuffled: shuffled, isFullAlbum: isFullAlbum)
        if let shuffled {
            if isListenTogetherSessionActive { listenTogetherPlayModeTouched = true }
            if repeatMode == .one { repeatMode = .off }
            updateQueueModeIndicator(preferred: shuffled ? .shuffle : nil)
        }
        historySourceID = sourceID
        endPrivateRoaming()
        if privateRoaming && !isListenTogetherSessionActive { roamingSession = UUID() }
        isHeartModeActive = activatesHeartMode
        hasRecordedCurrentStart = false
        if donatesMediaSuggestion {
            mediaSuggestionLoadGeneration = loadGeneration + 1
        }
        await loadCurrentSong(autoplay: true, reportsToRoom: true, queueChanged: queueChanged)
    }

    func togglePlayback() {
        guard currentSong != nil else { return }
        if isLoading || engine.hasCurrentItem {
            let shouldPlay = isLoading
                ? (!isListenTogetherSessionActive || !currentLoadShouldAutoplay)
                : !isPlaying
            if shouldPlay {
                mediaSuggestionLoadGeneration = loadGeneration
            }
            setLocalPlaybackIntent(shouldPlay)
        } else {
            Task { @MainActor [weak self] in
                guard let self, !self.isLoading else { return }
                self.mediaSuggestionLoadGeneration = self.loadGeneration + 1
                await self.retry()
            }
        }
    }

    private func setLocalPlaybackIntent(_ shouldPlay: Bool) {
        if !shouldPlay { pendingRoamingAdvance = nil }
        currentLoadShouldAutoplay = shouldPlay
        if shouldPlay {
            playbackIssue = nil
            engine.play()
        } else {
            mediaSuggestionLoadGeneration = nil
            engine.pause()
            persistSnapshot()
        }
        updateNowPlayingState()
        onListenTogetherTransport?(shouldPlay ? .play : .pause, currentSong?.id)
    }

    private var systemPlaybackFallback: [Song] {
        library.recentSongs.isEmpty ? downloads.downloadedSongs : library.recentSongs
    }

    /// Siri can request a preview before the UI restores the queue.
    var songForSystemPlayback: Song? {
        if let song = currentSong ?? playbackQueue.currentSong { return song }
        if !hasRestoredPlayback, let snapshot = persistence.load(), !snapshot.queue.isEmpty {
            let index = min(max(snapshot.currentIndex, 0), snapshot.queue.count - 1)
            return snapshot.queue[index]
        }
        return systemPlaybackFallback.first
    }

    @discardableResult
    func playFromSystem() async -> Bool {
        if restoreQueueIfNeeded() {
            hasReceivedSystemPlayRequest = true
            await loadCurrentSong(autoplay: true, startAt: progress)
        } else if currentSong != nil {
            hasReceivedSystemPlayRequest = true
            if isPlaying { return true }
            if engine.hasCurrentItem || isLoading {
                setLocalPlaybackIntent(true)
            } else {
                await retry()
            }
        } else if playbackQueue.currentSong != nil {
            hasReceivedSystemPlayRequest = true
            await loadCurrentSong(autoplay: true, reportsToRoom: true)
        } else {
            let songs = systemPlaybackFallback
            guard !songs.isEmpty else { return false }
            hasReceivedSystemPlayRequest = true
            await replaceQueueAndPlay(songs, sourceID: nil, activatesHeartMode: false)
        }
        return isPlaying || isWaitingToPlay
    }

    func retry() async {
        guard currentSong != nil else { return }
        await loadCurrentSong(
            autoplay: true,
            startAt: estimatedProgress(),
            reportsToRoom: true
        )
    }

    func dismissPlaybackIssue() {
        playbackIssue = nil
    }

    func selectPlaybackQuality(_ quality: MusicQuality, forCellularData: Bool? = nil) {
        let targetsCellularData = forCellularData ?? api.isCellularData
        let currentQuality = targetsCellularData
            ? settings.cellularQuality
            : settings.quality
        guard currentQuality != quality else { return }
        let shouldAutoplay = isPlaying
            || (isLoading && currentLoadShouldAutoplay)
        let resumePosition = engine.currentPlaybackTime
            ?? estimatedProgress()
        let songID = currentSong?.id
        if targetsCellularData {
            settings.cellularQuality = quality
        } else {
            settings.quality = quality
        }
        guard targetsCellularData == api.isCellularData, let songID else { return }
        seekRevision += 1
        let qualityChangeRevision = seekRevision
        Task { @MainActor [weak self] in
            guard let self,
                  self.currentSong?.id == songID else { return }
            let startPosition =
                self.seekRevision == qualityChangeRevision
                ? resumePosition
                : self.estimatedProgress()
            await self.loadCurrentSong(
                autoplay: shouldAutoplay,
                startAt: startPosition
            )
        }
    }

    func next() async {
        await moveToNext(recordingCurrentPlayback: true)
    }

    private func moveToNext(recordingCurrentPlayback: Bool) async {
        guard !queue.isEmpty else { return }
        if isPrivateRoaming, unplayedQueueIndices.isEmpty {
            let advance = UUID()
            pendingRoamingAdvance = advance
            defer { if pendingRoamingAdvance == advance { pendingRoamingAdvance = nil } }
            let session = roamingSession
            let generation = loadGeneration
            let revision = seekRevision
            let index = currentIndex
            func isCurrentAdvance() -> Bool {
                pendingRoamingAdvance == advance && session == roamingSession
                    && generation == loadGeneration && index == currentIndex && revision == seekRevision
            }
            do { try await loadRoamingPage() }
            catch is CancellationError { return }
            catch {
                if isCurrentAdvance(), let song = currentSong {
                    if !recordingCurrentPlayback { stopAtQueueEnd() }
                    playbackIssue = PlaybackIssue(song: song, error: error)
                }
                return
            }
            guard isCurrentAdvance() else { return }
        } else if !playbackQueue.canMove(
            by: 1,
            wraps: repeatMode == .all
        ), isAutoplayEnabled {
            await appendAutoplayRecommendationsIfNeeded()
        }
        if recordingCurrentPlayback {
            recordCurrentPlayback()
        }
        guard playbackQueue.canMove(
            by: 1,
            wraps: repeatMode == .all
        ) else {
            stopAtQueueEnd()
            return
        }
        guard playbackQueue.move(by: 1, wraps: repeatMode == .all) else {
            stopAtQueueEnd()
            return
        }
        hasRecordedCurrentStart = false
        await loadCurrentSong(autoplay: true, reportsToRoom: true)
    }

    func previous() async {
        guard !queue.isEmpty else { return }
        if settings.previousRestartsCurrentSong, progress > 5 {
            seek(to: 0)
            return
        }
        guard playbackQueue.canMove(by: -1, wraps: repeatMode == .all) else {
            seek(to: 0)
            return
        }
        recordCurrentPlayback()
        guard playbackQueue.move(by: -1, wraps: repeatMode == .all) else { return }
        hasRecordedCurrentStart = false
        await loadCurrentSong(autoplay: true, reportsToRoom: true)
    }

    func playFromQueue(at index: Int) async {
        guard queue.indices.contains(index) else { return }
        recordCurrentPlayback()
        guard playbackQueue.select(index: index) else { return }
        hasRecordedCurrentStart = false
        mediaSuggestionLoadGeneration = loadGeneration + 1
        await loadCurrentSong(autoplay: true, reportsToRoom: true)
    }

    func addToPlaybackQueue(_ song: Song) {
        cancelAutoMixPreparation()
        playbackQueue.append(song)
        onListenTogetherQueueEdit?()
        persistSnapshot()
        prepareAutoMixIfNeeded()
    }

    func playNext(_ song: Song) async {
        guard currentSong != nil, !queue.isEmpty else {
            await play(song)
            return
        }

        cancelAutoMixPreparation()
        playbackQueue.insertNext(song)
        onListenTogetherQueueEdit?()
        persistSnapshot()
        prepareAutoMixIfNeeded()
    }

    func removeQueuedSong(at index: Int, matching songID: Int) {
        guard queue.indices.contains(index), queue[index].id == songID, index != currentIndex else { return }
        cancelAutoMixPreparation()
        playbackQueue.remove(at: index)
        onListenTogetherQueueEdit?()
        persistSnapshot()
        prepareAutoMixIfNeeded()
    }

    func promoteQueuedSong(at index: Int, matching song: Song) async {
        guard queue.indices.contains(index), queue[index].id == song.id else { return }
        if let position = upcomingQueueIndices.firstIndex(of: index) {
            moveUpcomingQueueItems(fromOffsets: IndexSet(integer: position), toOffset: 0)
        } else {
            await playNext(song)
        }
    }

    func moveUpcomingQueueItems(
        fromOffsets source: IndexSet,
        toOffset destination: Int
    ) {
        cancelAutoMixPreparation()
        let previousIDs = listenTogetherDisplaySongIDs
        playbackQueue.moveUpcomingSongs(
            fromOffsets: source,
            toOffset: destination,
            wraps: repeatMode == .all
        )
        if listenTogetherDisplaySongIDs != previousIDs {
            onListenTogetherQueueEdit?()
        }
        persistSnapshot()
        prepareAutoMixIfNeeded()
    }

    func seek(to seconds: TimeInterval, reportsToRoom: Bool = true) {
        let clamped = clampedPlaybackPosition(seconds)
        cancelAutoMixPreparation()
        progress = clamped
        reanchorPlaybackTimeline(to: clamped, rate: 0)
        seekRevision += 1
        engine.seek(to: clamped)
        if reportsToRoom {
            onListenTogetherTransport?(.progress, currentSong?.id)
        }
        updateNowPlayingState(
            forceNowPlayingLyrics: true,
            forceLyricsLiveActivity: true
        )
        persistSnapshot()
    }

    func setNowPlayingLyrics(_ lyrics: [LyricLine], for songID: Int?) {
        guard let songID, currentSong?.id == songID else { return }
        nowPlayingLyricsSongID = songID
        nowPlayingLyrics = lyrics
        updateNowPlayingLyricMetadata()
        updateLyricsLiveActivity()
        updateLyricsNotification()
    }

    func applySystemNowPlayingLyricsPreference() {
        updateNowPlayingLyricMetadata(force: true)
    }

    func applyLyricsLiveActivityPreference() {
        updateLyricsLiveActivity(force: true)
    }

    func applyLyricsNotificationPreference() {
        updateLyricsNotification(force: true)
    }

    func refreshLyricsNotification() {
        updateLyricsNotification()
    }

    func presentLyricsNotificationPreview() {
        let song = currentSong
        let lyrics = currentSongLyrics
        lyricsNotificationController.presentPreview(
            song: song,
            lyrics: lyrics,
            playbackTime:
                estimatedProgress()
                    + settings.effectiveLyricsAdvanceTime(
                        for: lyrics
                    )
        )
    }

    func refreshLyricsLiveActivity() {
        updateLyricsLiveActivity(force: true)
    }

    func estimatedProgress(at date: Date = Date()) -> TimeInterval {
        playbackTimelineClock.position(
            at: date,
            duration: playbackDurationLimit
        )
    }

    private var playbackDurationLimit: TimeInterval {
        if duration.isFinite, duration > 0 {
            return duration
        }
        return TimeInterval(currentSong?.durationMS ?? 0) / 1_000
    }

    private func clampedPlaybackPosition(
        _ position: TimeInterval
    ) -> TimeInterval {
        let normalized = position.isFinite
            ? max(position, 0)
            : 0
        let maximum = playbackDurationLimit
        guard maximum.isFinite, maximum > 0 else {
            return normalized
        }
        return min(normalized, maximum)
    }

    private func reanchorPlaybackTimeline(
        to position: TimeInterval,
        rate: Double,
        at date: Date = Date()
    ) {
        playbackTimelineClock.reanchor(
            to: position,
            rate: rate,
            at: date
        )
    }

    func beatDebugSnapshot(
        at date: Date = Date()
    ) -> PlaybackBeatDebugSnapshot? {
        currentBeatTimeline?.debugSnapshot(
            at: estimatedProgress(at: date)
        )
    }

    func clearCurrentSongBeatAnalysis() {
        resetBeatAnalysis()
    }

    func clearPlaybackAnalysisCache() async {
        cancelAutoMixPreparation()
        resetBeatAnalysis()
        await beatAnalyzer.clearCache()
        scheduleBeatAnalysisIfNeeded()
        prepareAutoMixIfNeeded()
    }

    @discardableResult
    func analyzeCurrentSongBeats() async -> PlaybackBeatTimeline? {
        guard let song = currentSong,
              !song.isPodcastProgram,
              let source = currentPlaybackSource else {
            currentBeatTimeline = nil
            beatAnalysisStatus = .idle
            return nil
        }
        if let currentBeatTimeline {
            return currentBeatTimeline
        }
        if case .analyzing = beatAnalysisStatus {
            return nil
        }

        beatAnalysisGeneration += 1
        let generation = beatAnalysisGeneration
        let songID = song.id
        beatAnalysisStatus = .analyzing
        let request = AutoMixAnalysisRequest(
            songID: songID,
            source: source,
            duration: max(
                duration,
                TimeInterval(song.durationMS) / 1_000
            ),
            isDownloaded: isUsingDownloadedSource
        )

        do {
            let analysis = try await beatAnalyzer.analyzeFullTrack(
                request
            )
            try Task.checkCancellation()
            guard generation == beatAnalysisGeneration,
                  currentSong?.id == songID,
                  currentPlaybackSource == source else {
                return nil
            }
            guard let timeline = PlaybackBeatTimeline(
                analysis: analysis
            ) else {
                throw AutoMixAnalysisError
                    .invalidModelOutput
            }
            currentBeatTimeline = timeline
            beatAnalysisStatus = .ready(
                bpm: timeline.bpm,
                confidence: timeline.confidence
            )
            return timeline
        } catch is CancellationError {
            guard generation == beatAnalysisGeneration else {
                return nil
            }
            restoreBeatAnalysisStatus()
            return nil
        } catch {
            guard generation == beatAnalysisGeneration,
                  currentSong?.id == songID,
                  currentPlaybackSource == source else {
                return nil
            }
            beatAnalysisStatus = .failed(
                message: error.localizedDescription
            )
            Self.beatAnalysisLogger.error(
                "Beat analysis failed for song \(songID, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
            return nil
        }
    }

    private func resetBeatAnalysis() {
        beatAnalysisTask?.cancel()
        beatAnalysisTask = nil
        beatAnalysisGeneration += 1
        currentBeatTimeline = nil
        beatAnalysisStatus = .idle
    }

    private func scheduleBeatAnalysisIfNeeded() {
        guard settings.playerBackgroundStyle
            == .flowingLight,
            settings
                .playerBackgroundBeatEffectsEnabled,
            currentSong?.isPodcastProgram == false,
            currentPlaybackSource != nil,
            currentBeatTimeline == nil else {
            return
        }
        if case .analyzing = beatAnalysisStatus {
            return
        }

        beatAnalysisTask?.cancel()
        beatAnalysisTask = Task {
            [weak self] in
            await self?.analyzeCurrentSongBeats()
        }
    }

    private func restoreBeatAnalysisStatus() {
        if let currentBeatTimeline {
            beatAnalysisStatus = .ready(
                bpm: currentBeatTimeline.bpm,
                confidence:
                    currentBeatTimeline.confidence
            )
        } else {
            beatAnalysisStatus = .idle
        }
    }

    func setVolume(_ value: Double) {
        volume = min(max(value, 0), 1)
        applyVolumeControlMode()
        persistSnapshot()
    }

    func applyVolumeControlMode() {
        let effectiveVolume = settings.playerVolumeControlMode == .independent
            ? volume
            : 1
        engine.setVolume(effectiveVolume)
    }

    func applyEqualizerSettings() {
        engine.setEqualizerConfiguration(settings.equalizer.configuration)
    }

    func cycleRepeatMode() {
        if isListenTogetherSessionActive {
            listenTogetherPlayModeTouched = true
        }
        cancelAutoMixPreparation()
        switch repeatMode {
        case .off:
            repeatMode = .all
            queueModeIndicator = .repeatAll
        case .all:
            repeatMode = .one
            queueModeIndicator = .repeatOne
        case .one:
            repeatMode = .off
            updateQueueModeIndicator()
        }
        persistSnapshot()
    }

    func toggleShuffle() {
        if isListenTogetherSessionActive {
            listenTogetherPlayModeTouched = true
        }
        cancelAutoMixPreparation()
        playbackQueue.toggleShuffle()
        if isShuffled {
            queueModeIndicator = .shuffle
        } else {
            updateQueueModeIndicator()
        }
        persistSnapshot()
    }

    func toggleAutoplay() {
        guard !isListenTogetherSessionActive else { return }
        isAutoplayEnabled.toggle()
        if isAutoplayEnabled {
            queueModeIndicator = .autoplay
        } else {
            updateQueueModeIndicator()
        }
        persistSnapshot()
        guard isAutoplayEnabled else { return }

        Task { @MainActor [weak self] in
            await self?.appendAutoplayRecommendationsIfNeeded()
        }
    }

    func toggleAutoMix() {
        guard !isListenTogetherSessionActive else { return }
        setAutoMixEnabled(!isAutoMixEnabled)
    }

    func setAutoMixEnabled(_ isEnabled: Bool) {
        guard !isListenTogetherSessionActive else { return }
        guard isAutoMixEnabled != isEnabled else { return }
        cancelAutoMixPreparation()
        isAutoMixEnabled = isEnabled
        if isEnabled {
            queueModeIndicator = .autoMix
        } else {
            updateQueueModeIndicator()
        }
        persistSnapshot()
        if isEnabled {
            prepareAutoMixIfNeeded()
        }
    }

    func resetAutoMixPreference() {
        if let saved = listenTogetherSavedPlaybackOptions {
            listenTogetherSavedPlaybackOptions =
                ListenTogetherSavedPlaybackOptions(
                    repeatMode: saved.repeatMode,
                    wasShuffled: saved.wasShuffled,
                    autoplayEnabled: saved.autoplayEnabled,
                    autoMixEnabled: false
                )
            isAutoMixEnabled = false
            cancelAutoMixPreparation()
            persistSnapshot()
            return
        }

        setAutoMixEnabled(false)
    }

    func applyAutoMixSettings() {
        cancelAutoMixPreparation()
        persistSnapshot()
        guard isAutoMixEnabled else { return }
        prepareAutoMixIfNeeded()
    }

    private func loadCurrentSong(
        autoplay: Bool,
        startAt: TimeInterval = 0,
        reportsToRoom: Bool = false,
        queueChanged: Bool = false,
        recoveringFrom: Error? = nil
    ) async {
        guard let song = playbackQueue.currentSong else { return }
        let formerSongID = currentSong?.id
        if song.id != formerSongID {
            playbackRecoveryAttempts = 0
        }
        if recoveringFrom == nil { playbackRoute = MusicPlaybackRoute() }
        let route = playbackRoute
        cancelAutoMixPreparation()
        loadGeneration += 1
        let generation = loadGeneration
        // Publish play intent before unload and before `currentSong` changes.
        // Listen-together observes both, and the new item is not playing yet.
        currentLoadShouldAutoplay = autoplay
        isResolvingSource = true
        isLoading = true
        // Unloading can publish the outgoing deck's final clock sample.
        // Finish those callbacks before initializing the incoming song's timeline.
        engine.unload()
        currentSong = song
        let cachedDetailedSong = detailedPlaybackSongs[song.id]
        resolveCurrentSongAudioAvailability(
            for: song,
            generation: generation
        )
        resetBeatAnalysis()
        duration = TimeInterval(song.durationMS) / 1_000
        let playbackStartPosition = clampedPlaybackPosition(startAt)
        progress = playbackStartPosition
        reanchorPlaybackTimeline(
            to: playbackStartPosition,
            rate: 0
        )
        isPlaying = false
        isUsingDownloadedSource = false
        currentPlaybackSource = nil
        effectivePlaybackQuality = nil
        playbackIssue = nil
        if nowPlayingLyricsSongID != song.id {
            nowPlayingLyricsSongID = nil
            nowPlayingLyrics = []
            publishedNowPlayingLyricID = nil
        }
        nowPlayingSession.setSong(
            song,
            duration: duration,
            queueIndex: currentIndex,
            queueCount: queue.count,
            lyricsDisplaySettings: nowPlayingLyricsDisplaySettings
        )
        updateNowPlayingState()
        persistSnapshot()
        if reportsToRoom {
            onListenTogetherTransport?(.goTo, formerSongID)
        }
        if queueChanged {
            onListenTogetherQueueEdit?()
        }

        do {
            let routingSong = song.isrc == nil ? (cachedDetailedSong ?? song) : song
            let source = try await route.resolve(
                routingSong, api: api, recoveringFrom: recoveringFrom,
                isCurrent: { generation == self.loadGeneration }
            ) {
                if let ref = song.musicSource {
                    return try await MusicSourceLibrary.shared.resolve(ref)
                } else if LocalMusicLibrary.identifiers.contains(song.id) {
                    return try await LocalMusicLibrary.shared.source(for: song.id)
                } else {
                    return try await playbackSourceRetryingTransientFailure(
                        for: song,
                        cachedDetailedSong: cachedDetailedSong,
                        generation: generation
                    )
                }
            }
            guard generation == loadGeneration, currentSong?.id == song.id else { return }
            isResolvingSource = false
            currentPlaybackSource = source
            effectivePlaybackQuality = source.quality
            let shouldAutoplay = currentLoadShouldAutoplay
            let resolvedStartPosition = estimatedProgress()
            await engine.load(
                source,
                startAt: resolvedStartPosition,
                autoplay: shouldAutoplay
            )
        } catch is CancellationError {
            return
        } catch {
            guard generation == loadGeneration, currentSong?.id == song.id else { return }
            isResolvingSource = false
            isLoading = false
            isPlaying = false
            playbackIssue = PlaybackIssue(song: song, error: error)
            updateNowPlayingState()
            persistSnapshot()
        }
    }

    /// `/api/song/enhance/player/url/v1` sometimes returns HTTP 200 with a null
    /// URL on the first try. The app treats that as a copyright/region error.
    /// Retry only this song, before showing the alert or starting audio.
    private func playbackSourceRetryingTransientFailure(
        for song: Song,
        cachedDetailedSong: Song?,
        generation: Int
    ) async throws -> PlaybackSource {
        let attempts = 3
        var lastError: Error?
        for attempt in 0..<attempts {
            if attempt > 0 {
                try await Task.sleep(for: .milliseconds(400 * attempt))
            }
            guard generation == loadGeneration, currentSong?.id == song.id else {
                throw CancellationError()
            }
            do {
                if let downloadedSource = downloads.localPlaybackSource(songID: song.id) {
                    isUsingDownloadedSource = true
                    return downloadedSource
                }
                isUsingDownloadedSource = false
                if let cachedDetailedSong {
                    return try await api.playbackSource(for: cachedDetailedSong)
                }
                return try await api.playbackSource(id: song.id)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = error
                guard Self.isRetryablePlaybackSourceError(error) else {
                    throw error
                }
            }
        }
        throw lastError ?? APIError.noPlayableSource
    }

    private static func isRetryablePlaybackSourceError(_ error: Error) -> Bool {
        if let apiError = error as? APIError {
            switch apiError {
            case .noPlayableSource, .emptyResponse, .invalidResponse:
                return true
            case .server(let statusCode, _) where statusCode >= 500:
                return true
            case .server, .requestEncoding, .notLoggedIn:
                return false
            }
        }
        return error is URLError
    }

    private func handlePlaybackEnded() async {
        recordCurrentPlayback(completed: true)
        if repeatMode == .one {
            hasRecordedCurrentStart = false
            seek(to: 0)
            engine.play()
            return
        }
        await moveToNext(recordingCurrentPlayback: false)
    }

    private func handleEngineFailure(_ error: Error) async {
        if isResolvingSource {
            return
        }
        if let playbackError = error as? AudioPlaybackError,
           case .itemFailed = playbackError,
           isUsingDownloadedSource,
           let song = currentSong {
            let resumePosition = estimatedProgress()
            let shouldAutoplay = currentLoadShouldAutoplay
            isUsingDownloadedSource = false
            downloads.discardInvalidDownload(songID: song.id)
            await loadCurrentSong(
                autoplay: shouldAutoplay,
                startAt: resumePosition
            )
            return
        }

        if let playbackError = error as? AudioPlaybackError,
           case .itemFailed = playbackError,
           !playbackRoute.usedAlternative,
           currentSong?.musicSource == nil, currentSong?.id ?? 0 > 0,
           playbackRecoveryAttempts < 2,
           let currentSong {
            let generation = loadGeneration
            playbackRecoveryAttempts += 1
            await api.invalidatePlaybackSource(id: currentSong.id)
            guard generation == loadGeneration else { return }
            let resumePosition = estimatedProgress()
            let shouldAutoplay = currentLoadShouldAutoplay
            await loadCurrentSong(
                autoplay: shouldAutoplay,
                startAt: resumePosition
            )
            return
        }

        if let playbackError = error as? AudioPlaybackError, case .itemFailed = playbackError,
           let song = currentSong, playbackRoute.canRecover(song) {
            await loadCurrentSong(autoplay: currentLoadShouldAutoplay, startAt: estimatedProgress(), recoveringFrom: error)
            return
        }

        if let song = currentSong {
            playbackIssue = PlaybackIssue(song: song, error: error)
        }
        isLoading = false
        isPlaying = false
        updateNowPlayingState()

        if let playbackError = error as? AudioPlaybackError,
           case .itemFailed = playbackError {
            engine.unload()
        }
        persistSnapshot()
    }

    private func stopAtQueueEnd() {
        cancelAutoMixPreparation()
        engine.pause()
        engine.seek(to: 0)
        progress = 0
        reanchorPlaybackTimeline(to: 0, rate: 0)
        seekRevision += 1
        isPlaying = false
        isLoading = false
        currentLoadShouldAutoplay = false
        onListenTogetherTransport?(.pause, currentSong?.id)
        updateNowPlayingState()
        persistSnapshot()
    }

    private func bindEngine() {
        settings.airPlayLyricsLatency = engine.airPlayOutputLatency
        engine.onAirPlayOutputLatencyChanged = { [weak self] latency in
            self?.settings.airPlayLyricsLatency = latency
        }
        engine.onStateChanged = { [weak self] state in
            guard let self else { return }
            switch state {
            case .idle:
                self.isPlaying = false
                if !self.isResolvingSource {
                    self.isLoading = false
                }
            case .loading:
                self.isPlaying = false
                self.isLoading = true
            case .paused:
                self.isPlaying = false
                if self.engine.expectsPlaybackToContinue {
                    self.isLoading = true
                    self.currentLoadShouldAutoplay = true
                } else {
                    self.isLoading = false
                }
            case .playing:
                self.settings.airPlayLyricsLatency = self.engine.airPlayOutputLatency
                self.isPlaying = true
                self.isLoading = false
                self.currentLoadShouldAutoplay = true
                self.playbackRecoveryAttempts = 0
                self.playbackIssue = nil
                if self.mediaSuggestionLoadGeneration == self.loadGeneration,
                   let song = self.currentSong {
                    self.mediaSuggestionLoadGeneration = nil
                    PlaybackIntentHandler.donateResumeQueue(for: song)
                }
                self.recordCurrentPlaybackStartIfNeeded()
                self.scheduleBeatAnalysisIfNeeded()
                self.prepareAutoMixIfNeeded()
            }
            self.updateNowPlayingState()
        }
        engine.onPlaybackClockChanged = { [weak self] sample in
            self?.handlePlaybackClockSample(sample)
        }
        engine.onDurationChanged = { [weak self] value in
            guard let self else { return }
            self.duration = value
            self.updateNowPlayingState()
        }
        engine.onQueuedTrackStarted = { [weak self] context in
            self?.gaplessPreparation = nil
            self?.completePreparedTransition(context: context)
        }
        engine.onPlaybackEnded = { [weak self] in
            guard let self else { return }
            let generation = self.loadGeneration
            Task { @MainActor in
                guard generation == self.loadGeneration else { return }
                await self.handlePlaybackEnded()
            }
        }
        engine.onFailure = { [weak self] error in
            guard let self else { return }
            let generation = self.loadGeneration
            Task { @MainActor in
                guard generation == self.loadGeneration else { return }
                await self.handleEngineFailure(error)
            }
        }
        engine.onInterruptionBegan = { [weak self] event in
            self?.handleAudioInterruptionBegan(event)
        }
        engine.onInterruptionEnded = { [weak self] shouldResume in
            self?.handleAudioInterruptionEnded(shouldResume: shouldResume)
        }
        engine.onOutputDeviceDisconnected = { [weak self] in
            self?.shouldResumeAfterInterruption = false
        }
    }

    func applyBackgroundAudioMixPolicy() {
        AudioPlaybackSessionConfigurator.preferredMixMode =
            settings.alwaysMixesWithOtherApps
            ? .mixWithOthers
            : .exclusive
        let shouldContinue =
            isPlaying || engine.expectsPlaybackToContinue
        if engine.hasCurrentItem, shouldContinue {
            engine.resumeInPlace()
        }
        updateNowPlayingState()
    }

    private func handleAudioInterruptionBegan(
        _ event: AudioSessionInterruptionBegan
    ) {
        if AudioPlaybackSessionConfigurator.isApplyingConfiguration,
           !event.routeDisconnected, !event.wasSuspended {
            return
        }
        shouldResumeAfterInterruption =
            !event.routeDisconnected && isPlaying
        engine.pause()
    }

    private func handleAudioInterruptionEnded(shouldResume: Bool) {
        if shouldResume, shouldResumeAfterInterruption {
            engine.play()
        }
        shouldResumeAfterInterruption = false
    }

    private func handlePlaybackClockSample(
        _ sample: AudioPlaybackClockSample
    ) {
        let measuredProgress = clampedPlaybackPosition(
            sample.position
        )
        progress = measuredProgress
        reanchorPlaybackTimeline(
            to: measuredProgress,
            rate: sample.rate,
            at: sample.sampledAt
        )
        updateNowPlayingLyricMetadata()
        updateLyricsLiveActivity()
        updateLyricsNotification()
        let second = Int(measuredProgress)
        if second != lastPersistedSecond {
            lastPersistedSecond = second
            persistSnapshot()
        }
        prepareAutoMixIfNeeded()
    }

    private func bindAutoMixCoordinator() {
        autoMixCoordinator.onTransitionBegan = {
            [weak self] context, plan in
            guard let self,
                  context.outgoingSongID
                    == self.currentSong?.id else {
                return
            }
            self.autoMixTransitionKind = plan.kind
            self.autoMixIncomingSongName =
                context.incomingSong.name
            self.autoMixTransitionProgress = 0
        }
        autoMixCoordinator.onTransitionProgress = {
            [weak self] progress in
            guard let self,
                  self.autoMixTransitionProgress != nil else {
                return
            }
            self.autoMixTransitionProgress = progress
        }
        autoMixCoordinator.onTransitionCompleted = {
            [weak self] context in
            self?.completePreparedTransition(
                context: context
            )
        }
    }

    private func bindRemoteCommands() {
        nowPlayingSession.onPlay = { [weak self] in
            await self?.playFromSystem()
        }
        nowPlayingSession.onTogglePlayPause = { [weak self] in
            guard let self else { return }
            if self.isPlaying || self.isWaitingToPlay {
                self.setLocalPlaybackIntent(false)
            } else {
                await self.playFromSystem()
            }
        }
        nowPlayingSession.onPause = { [weak self] in
            self?.setLocalPlaybackIntent(false)
        }
        nowPlayingSession.onNext = { [weak self] in
            Task { @MainActor in await self?.next() }
        }
        nowPlayingSession.onPrevious = { [weak self] in
            Task { @MainActor in await self?.previous() }
        }
        nowPlayingSession.onSeek = { [weak self] position in
            self?.seek(to: position)
        }
    }

    private func updateNowPlayingState(
        forceNowPlayingLyrics: Bool = false,
        forceLyricsLiveActivity: Bool = false
    ) {
        updateNowPlayingLyricMetadata(
            force: forceNowPlayingLyrics
        )
        updateLyricsLiveActivity(force: forceLyricsLiveActivity)
        updateLyricsNotification()
        nowPlayingSession.updatePlayback(
            position: progress,
            duration: duration,
            isPlaying: isPlaying,
            isWaitingToPlay: isWaitingToPlay
        )
    }

    private func updateNowPlayingLyricMetadata(
        force: Bool = false
    ) {
        guard let song = currentSong else { return }
        let lyrics = currentSongLyrics
        let advanceTime = settings.effectiveLyricsAdvanceTime(
            for: lyrics
        )
        let highlightedLyricID = settings.systemNowPlayingLyricsEnabled
            ? LyricPlaybackTimeline.position(
                at: estimatedProgress() + advanceTime,
                in: lyrics
            ).highlightedLyricID
            : nil
        guard force
                || highlightedLyricID
                    != publishedNowPlayingLyricID else {
            return
        }

        let currentLyric = highlightedLyricID.flatMap { lyricID in
            lyrics.first(where: { $0.id == lyricID })
        }
        publishedNowPlayingLyricID = highlightedLyricID
        nowPlayingSession.updateCurrentLyric(
            currentLyric?.text,
            for: song,
            lyricsDisplaySettings: nowPlayingLyricsDisplaySettings
        )
    }

    private func updateLyricsLiveActivity(force: Bool = false) {
        guard let song = currentSong,
              shouldPresentLyricsLiveActivity else {
            publishLyricsLiveActivity(
                .inactive,
                snapshot: nil,
                force: force
            )
            return
        }
        guard settings.lyricsLiveActivityEnabled else {
            publishLyricsLiveActivity(
                .inactive,
                snapshot: nil,
                force: force
            )
            return
        }

        let lyrics = currentSongLyrics
        let adjustedProgress = estimatedProgress()
            + settings.effectiveLyricsAdvanceTime(for: lyrics)
        let position = LyricPlaybackTimeline.position(
            at: adjustedProgress,
            in: lyrics
        )
        let currentLyricIndex = position.highlightedLyricID.flatMap {
            lyricID in
            lyrics.firstIndex(where: { $0.id == lyricID })
        }
        let currentLyric = currentLyricIndex.map { lyrics[$0] }
        let nextLyric: LyricLine? = if let currentLyricIndex {
            lyrics.indices.contains(currentLyricIndex + 1)
                ? lyrics[currentLyricIndex + 1]
                : nil
        } else {
            lyrics.first
        }
        let preferences = LyricsLiveActivityPreferences(
            settings: settings
        )
        let displayText = LyricsLiveActivityFormatter.text(
            songTitle: song.name,
            songArtist: song.artistText,
            currentLyric: currentLyric?.text,
            preferences: preferences
        )
        let artworkURL = preferences.showsArtwork
            ? song.album?.artworkURL
            : nil
        let compactScrollDistance =
            lyricsLiveActivityCompactScrollDistance(
                text: displayText.compact,
                currentLyric: currentLyric,
                nextTransitionTime: position.nextTransitionTime,
                adjustedProgress: adjustedProgress,
                preferences: preferences
            )
        let signature = LyricsLiveActivityPublicationSignature(
            songID: song.id,
            currentLyricID: currentLyric?.id,
            nextLyricID: preferences.showsNextLyric
                ? nextLyric?.id
                : nil,
            isPlaying: isPlaying,
            title: displayText.title,
            subtitle: displayText.subtitle,
            compactText: displayText.compact,
            compactScrollDistancePoints:
                Int(compactScrollDistance.rounded()),
            artworkURL: artworkURL,
            preferences: preferences,
            durationMilliseconds: Int((duration * 1_000).rounded())
        )
        let snapshot = LyricsLiveActivitySnapshot(
            songID: song.id,
            title: displayText.title,
            subtitle: displayText.subtitle,
            compactText: displayText.compact,
            compactScrollDistance: compactScrollDistance,
            nextLyric: preferences.showsNextLyric
                ? nextLyric?.text
                : nil,
            artworkURL: artworkURL,
            presentation: preferences.presentation,
            isPlaying: isPlaying,
            playbackPosition: estimatedProgress(),
            duration: duration,
            staleDate: nil
        )
        publishLyricsLiveActivity(
            .content(signature),
            snapshot: snapshot,
            force: force
        )
    }

    private func updateLyricsNotification(force: Bool = false) {
        let lyrics = currentSongLyrics
        lyricsNotificationController.update(
            song: currentSong,
            lyrics: lyrics,
            playbackTime:
                estimatedProgress()
                    + settings.effectiveLyricsAdvanceTime(
                        for: lyrics
                    ),
            isPlaying: isPlaying,
            force: force
        )
    }

    private var currentSongLyrics: [LyricLine] {
        guard let songID = currentSong?.id,
              nowPlayingLyricsSongID == songID else {
            return []
        }
        return nowPlayingLyrics
    }

    private var shouldPresentLyricsLiveActivity: Bool {
        isPlaying || (isLoading && currentLoadShouldAutoplay)
    }

    private func publishLyricsLiveActivity(
        _ publication: LyricsLiveActivityPublication,
        snapshot: LyricsLiveActivitySnapshot?,
        force: Bool
    ) {
        guard force || publication != publishedLyricsLiveActivity else {
            return
        }
        publishedLyricsLiveActivity = publication
        lyricsLiveActivityController.synchronize(with: snapshot)
    }

    private func lyricsLiveActivityCompactScrollDistance(
        text: String,
        currentLyric: LyricLine?,
        nextTransitionTime: TimeInterval?,
        adjustedProgress: TimeInterval,
        preferences: LyricsLiveActivityPreferences
    ) -> Double {
        let pointSize = preferences.compactTextSize.pointSize
        guard preferences.scrollsCompactText,
              LyricsLiveActivityCompactLayout.requiresScrolling(
                text: text,
                pointSize: pointSize
              )
        else {
            return 0
        }

        guard let currentLyric else { return 0 }
        let startTime = currentLyric.time
        let elapsed = max(adjustedProgress - startTime, 0)
        let scrollDistance =
            LyricsLiveActivityCompactLayout
                .scrollDistanceToRevealEnd(
                    text: text,
                    pointSize: pointSize
                )
        guard scrollDistance > 0 else { return 0 }

        let configuredPause = max(
            preferences.scrollPause,
            0
        )
        let lineEndTime = nextTransitionTime
            ?? currentLyric.duration.map {
                currentLyric.time + $0
            }
        let timing: (pause: TimeInterval, speed: Double) = {
            guard let lineEndTime else {
                return (
                    configuredPause,
                    max(preferences.scrollSpeed, 1)
                )
            }

            let lineDuration = max(
                lineEndTime - currentLyric.time,
                0.25
            )
            let pause = min(
                configuredPause,
                lineDuration * 0.2
            )
            // ActivityKit updates are delivered asynchronously. Keep the
            // completed tail visible long enough for the last page to arrive
            // before the lyric transition.
            let endingHold = min(
                1.25,
                lineDuration * 0.25
            )
            let availableTravelTime = max(
                lineDuration - pause - endingHold,
                0.25
            )
            let requiredSpeed =
                scrollDistance / availableTravelTime
            return (
                pause,
                max(
                    max(preferences.scrollSpeed, requiredSpeed),
                    1
                )
            )
        }()

        let travelDistance = min(
            max(elapsed - timing.pause, 0) * timing.speed,
            scrollDistance
        )
        return travelDistance.rounded()
    }

    private var nowPlayingLyricsDisplaySettings:
        NowPlayingLyricsDisplaySettings {
        NowPlayingLyricsDisplaySettings(
            isEnabled:
                settings.systemNowPlayingLyricsEnabled
                && currentSong?.isPodcastProgram != true,
            titleFormat: settings.systemNowPlayingLyricsTitleFormat,
            subtitleFormat: settings.systemNowPlayingLyricsSubtitleFormat
        )
    }

    private func recordCurrentPlayback(completed: Bool = false) {
        guard hasRecordedCurrentStart,
              let currentSong, currentSong.id > 0,
              !currentSong.isPodcastProgram else {
            return
        }
        historyRecorder.recordPlaybackDuration(
            song: currentSong,
            sourceID: historySourceID,
            playbackTime: estimatedProgress(),
            completed: completed
        )
    }

    private func recordCurrentPlaybackStartIfNeeded() {
        guard !hasRecordedCurrentStart, let currentSong else { return }
        hasRecordedCurrentStart = true
        guard currentSong.id > 0, !currentSong.isPodcastProgram else { return }
        historyRecorder.recordRecentPlayback(
            song: currentSong,
            sourceID: historySourceID
        )
        downloads.recordPlayback(currentSong)
    }

    private func persistSnapshot() {
        guard !queue.isEmpty else {
            persistence.clear()
            return
        }
        persistence.save(
            PlaybackSnapshot(
                queue: queue,
                currentIndex: currentIndex,
                progress: progress,
                repeatMode: repeatMode.rawValue,
                isShuffled: isShuffled,
                shuffledOrder: playbackQueue.persistedShuffleOrder,
                albumTrackCount: playbackQueue.albumTrackCount,
                volume: volume,
                historySourceID: historySourceID,
                heartModeEnabled: isHeartModeActive,
                privateRoamingEnabled: isPrivateRoaming,
                autoplayEnabled: isAutoplayEnabled,
                autoMixEnabled: isAutoMixEnabled,
                queueModeIndicator: queueModeIndicator?.rawValue
            )
        )
    }

    private func updateQueueModeIndicator(
        preferred: QueuePlaybackModeIndicator? = nil
    ) {
        if let preferred, isModeActive(preferred) {
            queueModeIndicator = preferred
            return
        }

        if repeatMode == .one {
            queueModeIndicator = .repeatOne
        } else if repeatMode == .all {
            queueModeIndicator = .repeatAll
        } else if isShuffled {
            queueModeIndicator = .shuffle
        } else if isAutoplayEnabled {
            queueModeIndicator = .autoplay
        } else if isAutoMixEnabled {
            queueModeIndicator = .autoMix
        } else {
            queueModeIndicator = nil
        }
    }

    private func isModeActive(
        _ mode: QueuePlaybackModeIndicator
    ) -> Bool {
        switch mode {
        case .shuffle:
            isShuffled
        case .repeatAll:
            repeatMode == .all
        case .repeatOne:
            repeatMode == .one
        case .autoplay:
            isAutoplayEnabled
        case .autoMix:
            isAutoMixEnabled
        }
    }

    private func appendAutoplayRecommendationsIfNeeded() async {
        guard isAutoplayEnabled, !isPrivateRoaming,
              !isLoadingAutoplayRecommendations,
              playbackQueue.upcomingIndices(wraps: false).isEmpty,
              let currentSong, currentSong.id > 0,
              !currentSong.isPodcastProgram else {
            return
        }

        isLoadingAutoplayRecommendations = true
        defer { isLoadingAutoplayRecommendations = false }

        do {
            let recommendations = try await api.similarSongs(
                id: currentSong.id
            )
            guard isAutoplayEnabled, !isPrivateRoaming, self.currentSong?.id == currentSong.id,
                  playbackQueue.upcomingIndices(wraps: false).isEmpty else { return }
            let existingSongIDs = Set(queue.map(\.id))
            let newSongs = recommendations.filter {
                !existingSongIDs.contains($0.id)
            }
            guard !newSongs.isEmpty else { return }
            // A repeat-all handoff to the first album track may already be queued.
            cancelAutoMixPreparation()
            playbackQueue.append(
                contentsOf: Array(newSongs.prefix(25))
            )
            persistSnapshot()
            prepareAutoMixIfNeeded()
        } catch is CancellationError {
            return
        } catch {
            return
        }
    }

    private var shouldMixNextTransition: Bool {
        isAutoMixEnabled && !playbackQueue.preservesAlbumTransition
    }

    private func prepareAutoMixIfNeeded() {
        guard isPlaying, !isListenTogetherSessionActive, repeatMode != .one else { return }
        let nextSong = upcomingQueueIndices.first.flatMap {
            queue.indices.contains($0)
                ? queue[$0]
                : nil
        }
        if let nextSong, nextSong.id > 0, prefetchedSongID != nextSong.id, !api.isCellularData,
           !nextSong.isPodcastProgram, !downloads.contains(songID: nextSong.id) {
            sourcePrefetch?.cancel()
            prefetchedSongID = nextSong.id
            sourcePrefetch = Task(priority: .utility) { [api] in
                _ = try? await api.playbackSource(for: nextSong)
            }
        }
        if !shouldMixNextTransition {
            guard gaplessPreparation == nil, duration > 0,
                  duration - estimatedProgress() <= (api.isCellularData ? 45 : 90),
                  let currentSong, let nextSong, nextSong.id > 0,
                  !currentSong.isPodcastProgram, !nextSong.isPodcastProgram else { return }
            gaplessPreparation = Task { @MainActor [weak self] in
                guard let self else { return }
                let local = downloads.localPlaybackSource(songID: nextSong.id)
                let source: PlaybackSource
                if let local {
                    source = local
                } else {
                    guard let remote = try? await api.playbackSource(for: nextSong) else { return }
                    source = remote
                }
                guard !Task.isCancelled, !shouldMixNextTransition, !isListenTogetherSessionActive,
                      repeatMode != .one, self.currentSong?.id == currentSong.id,
                      upcomingQueueIndices.first.map({ queue[$0].id }) == nextSong.id else { return }
                await engine.enqueue(PreparedAutoMixContext(
                    outgoingSongID: currentSong.id, incomingSong: nextSong,
                    source: source, sourceIsDownloaded: local != nil
                ))
            }
            return
        }
        autoMixCoordinator.prepareIfNeeded(
            isEnabled:
                currentSong?.isPodcastProgram != true
                && nextSong?.isPodcastProgram != true,
            isPlaying: isPlaying,
            repeatsCurrentSong: repeatMode == .one,
            outgoingSong: currentSong,
            outgoingSource: currentPlaybackSource,
            outgoingSourceIsDownloaded:
                isUsingDownloadedSource,
            outgoingDuration: duration,
            outgoingProgress: estimatedProgress(),
            incomingSong: nextSong,
            configuration: settings.autoMix.configuration
        )
    }

    private func cancelAutoMixPreparation() {
        autoMixTransitionProgress = nil
        autoMixTransitionKind = nil
        autoMixIncomingSongName = nil
        engine.cancelQueuedEntry()
        autoMixCoordinator.cancel()
        sourcePrefetch?.cancel()
        sourcePrefetch = nil
        prefetchedSongID = nil
        gaplessPreparation?.cancel()
        gaplessPreparation = nil
    }

    private func completePreparedTransition(
        context: PreparedAutoMixContext
    ) {
        guard context.outgoingSongID == currentSong?.id else {
            cancelAutoMixPreparation()
            return
        }

        recordCurrentPlayback(completed: true)
        guard playbackQueue.move(
            by: 1,
            wraps: repeatMode == .all
        ),
              playbackQueue.currentSong?.id
                == context.incomingSong.id else {
            cancelAutoMixPreparation()
            return
        }

        loadGeneration += 1
        let generation = loadGeneration
        currentSong = context.incomingSong
        duration = TimeInterval(context.incomingSong.durationMS) / 1_000
        progress = clampedPlaybackPosition(engine.currentPlaybackTime ?? 0)
        reanchorPlaybackTimeline(to: progress, rate: isPlaying ? 1 : 0)
        playbackRecoveryAttempts = 0
        resolveCurrentSongAudioAvailability(
            for: context.incomingSong,
            generation: generation
        )
        resetBeatAnalysis()
        playbackRoute = MusicPlaybackRoute()
        currentPlaybackSource = context.source
        effectivePlaybackQuality = context.source.quality
        isUsingDownloadedSource =
            context.sourceIsDownloaded
        currentLoadShouldAutoplay = true
        isResolvingSource = false
        isLoading = engine.state == .loading
        isPlaying = engine.state == .playing
        playbackIssue = nil
        hasRecordedCurrentStart = false
        lastPersistedSecond = Int(progress)
        nowPlayingLyricsSongID = nil
        nowPlayingLyrics = []
        publishedNowPlayingLyricID = nil
        publishedLyricsLiveActivity = nil

        autoMixTransitionProgress = nil
        autoMixTransitionKind = nil
        autoMixIncomingSongName = nil

        nowPlayingSession.setSong(
            context.incomingSong,
            duration: duration,
            queueIndex: currentIndex,
            queueCount: queue.count,
            lyricsDisplaySettings:
                nowPlayingLyricsDisplaySettings
        )
        if isPlaying {
            recordCurrentPlaybackStartIfNeeded()
        }
        updateNowPlayingState(
            forceNowPlayingLyrics: true,
            forceLyricsLiveActivity: true
        )
        persistSnapshot()
        scheduleBeatAnalysisIfNeeded()
        prepareAutoMixIfNeeded()
    }

    private func resolveCurrentSongAudioAvailability(
        for song: Song,
        generation: Int
    ) {
        audioAvailabilityTask?.cancel()
        guard song.id > 0 else {
            currentSongAudioAvailability = song.audioAvailability
            isResolvingCurrentSongAudioAvailability = false
            return
        }
        if let detailedSong = detailedPlaybackSongs[song.id] {
            currentSongAudioAvailability =
                detailedSong.audioAvailability
            isResolvingCurrentSongAudioAvailability = false
            audioAvailabilityTask = nil
            return
        }

        currentSongAudioAvailability = song.audioAvailability
        isResolvingCurrentSongAudioAvailability = true
        audioAvailabilityTask = Task { @MainActor [weak self] in
            guard let api = self?.api else { return }
            let detailedSong: Song?
            do {
                detailedSong = try await api.songDetails(
                    ids: [song.id]
                ).first
            } catch is CancellationError {
                return
            } catch {
                detailedSong = nil
            }
            guard let self,
                  !Task.isCancelled,
                  generation == loadGeneration,
                  currentSong?.id == song.id else { return }
            if let detailedSong {
                detailedPlaybackSongs[song.id] = detailedSong
                currentSongAudioAvailability =
                    detailedSong.audioAvailability
            }
            isResolvingCurrentSongAudioAvailability = false
            audioAvailabilityTask = nil
        }
    }
}
