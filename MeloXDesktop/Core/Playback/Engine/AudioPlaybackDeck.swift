@preconcurrency import AVFoundation
@preconcurrency import AudioStreaming

@MainActor
final class AudioPlaybackDeck: NSObject, @preconcurrency AudioPlayerDelegate {
    private static let audioSession = SampleBufferAudioSession()

    var onStateChanged: (() -> Void)?
    var onSeekCompleted: (() -> Void)?
    var onEnded: (() -> Void)?
    var onFailure: ((Error) -> Void)?

    private(set) var state: AudioPlaybackState = .idle
    private(set) var itemIdentifier: Int?
    private(set) var itemID: UUID?
    private(set) var error: Error?
    private(set) var channelCount: AVAudioChannelCount = 2
    private static let outputQueue = DispatchQueue(label: "Overtone.audio.output-creation", qos: .userInitiated)
    private var outputWork: DispatchWorkItem?
    private var outputTimeout: Task<Void, Never>?
    private var outputContinuation: CheckedContinuation<AudioStreaming.AudioPlayer?, Never>?
    private var player: AudioStreaming.AudioPlayer?
    private var spatializationFormats: AVAudioSpatializationFormats = .monoStereoAndMultichannel
    private var loadContinuation: CheckedContinuation<Bool, Never>?
    private var source: PlaybackSource?
    private var finishedPosition: TimeInterval?
    private var outputFormat: AVAudioFormat?
    private var queuedEntry: (id: AudioEntryId, context: PreparedAutoMixContext)?
    var onQueuedTrackStarted: ((PreparedAutoMixContext) -> Void)?
    private var currentEntryID: AudioEntryId?
    private var initialSeek: TimeInterval?
    private var isSeeking = false
    private var wantsPlayback = false
    private var playbackRate: Float = 1
    private var outputVolume: Float = 1
    private let equalizer: AudioEqualizerProcessor

    #if os(iOS)
    private let spectrum = SharedPlaybackAudioSpectrum()
    var spectrumSnapshot: PlaybackAudioSpectrumSnapshot { spectrum.snapshot() }
    #endif

    init(equalizerConfiguration: AudioEqualizerConfiguration) {
        equalizer = AudioEqualizerProcessor(configuration: equalizerConfiguration)
    }

    var hasCurrentItem: Bool { itemID != nil }
    var isReady: Bool { state == .playing || state == .paused }
    var currentPlaybackTime: TimeInterval? {
        guard let player, !isSeeking, initialSeek == nil else { return nil }
        return finishedPosition ?? max(player.progress, 0)
    }
    var playbackDuration: TimeInterval? {
        guard let duration = player?.duration, duration > 0 else { return nil }
        return duration
    }
    var rate: Float {
        get { state == .playing ? playbackRate : 0 }
        set {
            if newValue == 0 { pause() }
            else {
                playbackRate = newValue
                player?.rate = newValue
                play()
            }
        }
    }
    var volume: Float {
        get { outputVolume }
        set {
            outputVolume = newValue
            if isReady { player?.volume = newValue }
        }
    }

    func load(_ source: PlaybackSource, identifier: Int? = nil,
              startAt: TimeInterval = 0, autoplay: Bool = false) async -> Bool {
        clear()
        let id = UUID()
        itemID = id
        itemIdentifier = identifier
        self.source = source
        wantsPlayback = autoplay
        initialSeek = max(startAt, 0)
        isSeeking = true
        transition(to: .loading)
        let format = await AudioPlaybackFormat.load(from: source.url)
        guard itemID == id, !Task.isCancelled else { return false }
        let bufferDuration = max(source.preferredForwardBufferDuration, 8)
        let prepared = await createOutput(format: format, bufferDuration: bufferDuration, id: id)
        guard itemID == id, !Task.isCancelled else { return false }
        guard let player = prepared else {
            let issue = AudioPlaybackError.outputUnavailable
            error = issue
            isSeeking = false
            wantsPlayback = false
            transition(to: .paused)
            onFailure?(issue)
            return false
        }
        self.player = player
        outputFormat = format
        channelCount = format?.channelCount ?? 2
        player.volume = 0
        player.delegate = self
        player.setSpatializationFormats(spatializationFormats)
        equalizer.attach(to: player)
        #if os(iOS)
        let analyzer = PlaybackAudioSpectrumAnalyzer(sharedSpectrum: spectrum)
        player.frameFiltering.add(entry: "melox.spectrum") { buffer, _ in
            analyzer.process(buffer: buffer)
        }
        #endif
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                loadContinuation = continuation
                player.play(url: source.url, headers: source.headers)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                if let self, self.itemID == id { self.clear() }
            }
        }
    }

    // HAL opens the system output synchronously. A stalled driver must not block
    // the main window or allow an older request to start a replacement track.
    private func createOutput(format: AVAudioFormat?, bufferDuration: TimeInterval, id: UUID) async -> AudioStreaming.AudioPlayer? {
        await withCheckedContinuation { continuation in
            outputContinuation = continuation
            let session = Self.audioSession
            let work = DispatchWorkItem { [weak self] in
                let player = AudioStreaming.AudioPlayer(
                    configuration: AudioPlayerConfiguration(
                        bufferSizeInSeconds: bufferDuration,
                        secondsRequiredToStartPlaying: 0.3,
                        gracePeriodAfterSeekInSeconds: 0.1
                    ),
                    outputFormat: format, sampleBufferSession: session
                )
                Task { @MainActor [weak self] in
                    guard let self, self.itemID == id else { return }
                    self.finishOutputRequest(player)
                }
            }
            outputWork = work
            Self.outputQueue.async(execute: work)
            outputTimeout = Task { [weak self] in
                do { try await Task.sleep(for: .seconds(15)) } catch { return }
                guard let self, self.itemID == id else { return }
                self.finishOutputRequest(nil)
            }
        }
    }

    private func finishOutputRequest(_ player: AudioStreaming.AudioPlayer?) {
        outputWork?.cancel()
        outputWork = nil
        outputTimeout?.cancel()
        outputTimeout = nil
        outputContinuation?.resume(returning: player)
        outputContinuation = nil
    }

    func play() {
        wantsPlayback = true
        if player?.state == .stopped { seek(to: 0) }
        player?.setPresentationEnabled(!isSeeking)
        player?.resume()
        if isReady { transition(to: .playing) }
    }

    func play(atRate rate: Float) { self.rate = rate }

    func pause() {
        wantsPlayback = false
        player?.setPresentationEnabled(false)
        // A muted seek keeps decoding until it can settle at the requested sample.
        if !isSeeking {
            player?.pause()
            if hasCurrentItem { transition(to: .paused) }
        }
    }

    func seek(to seconds: TimeInterval) {
        guard let player else { initialSeek = max(seconds, 0); return }
        isSeeking = true
        finishedPosition = nil
        player.setPresentationEnabled(false)
        player.volume = 0
        transition(to: .loading)
        if player.state == .stopped, let source {
            initialSeek = max(seconds, 0)
            currentEntryID = nil
            player.play(url: source.url, headers: source.headers)
            return
        }
        player.seek(to: max(seconds, 0))
        player.resume()
    }

    func enqueue(_ context: PreparedAutoMixContext) async {
        guard context.source.headers.isEmpty, let player, let itemID else { return }
        // The render graph keeps its output format across a queued boundary.
        // Rebuild normally when the successor needs a different channel layout
        // or a higher output sample rate.
        let nextFormat = await AudioPlaybackFormat.load(from: context.source.url)
        guard !Task.isCancelled, self.itemID == itemID, queuedEntry == nil,
              let nextFormat, nextFormat.channelCount == channelCount,
              // AVAsset can report stereo with either an implicit or an explicit layout.
              channelCount <= 2 || nextFormat.channelLayout == outputFormat?.channelLayout,
              nextFormat.sampleRate <= (outputFormat?.sampleRate ?? 44_100),
              player.state != .stopped, player.state != .error else { return }
        queuedEntry = (player.enqueue(url: context.source.url), context)
    }

    func cancelQueuedEntry() {
        guard let queuedEntry, let player, let source else { return }
        self.queuedEntry = nil
        guard !player.removeUpcoming(queuedEntry.id) else { return }
        // The ring buffer already contains the successor. Rebuild from the
        // outgoing position so an edited queue cannot play stale samples.
        initialSeek = player.progress
        currentEntryID = nil
        isSeeking = true
        player.volume = 0
        transition(to: .loading)
        player.play(url: source.url, headers: source.headers)
    }

    func setEqualizerConfiguration(_ configuration: AudioEqualizerConfiguration) {
        if let player { player.withOutputLock { equalizer.update(configuration: configuration) } }
        else { equalizer.update(configuration: configuration) }
    }
    func setAutoMixEqualizer(lowGain: Float, midGain: Float, highGain: Float) {
        player?.withOutputLock { equalizer.setAutoMixGains(low: lowGain, mid: midGain, high: highGain) }
    }
    func resetAutoMixEqualizer() { setAutoMixEqualizer(lowGain: 0, midGain: 0, highGain: 0) }
    func setSpatializationFormats(_ formats: AVAudioSpatializationFormats) {
        spatializationFormats = formats
        player?.setSpatializationFormats(formats)
    }

    func clear() {
        finishOutputRequest(nil)
        queuedEntry = nil
        outputFormat = nil
        itemID = nil
        itemIdentifier = nil
        source = nil
        finishedPosition = nil
        currentEntryID = nil
        player?.delegate = nil
        player?.stop()
        player = nil
        initialSeek = nil
        isSeeking = false
        wantsPlayback = false
        playbackRate = 1
        error = nil
        resetAutoMixEqualizer()
        loadContinuation?.resume(returning: false)
        loadContinuation = nil
        transition(to: .idle)
    }

    private func transition(to newState: AudioPlaybackState) {
        guard state != newState else { return }
        state = newState
        onStateChanged?()
    }

    func audioPlayerDidStartPlaying(player: AudioStreaming.AudioPlayer, with entryId: AudioEntryId) {
        guard player === self.player else { return }
        if let queuedEntry, queuedEntry.id == entryId {
            self.queuedEntry = nil
            currentEntryID = entryId
            itemIdentifier = queuedEntry.context.incomingSong.id
            source = queuedEntry.context.source
            finishedPosition = nil
            onQueuedTrackStarted?(queuedEntry.context)
            return
        }
        guard entryId.id == source?.url.absoluteString else { return }
        currentEntryID = entryId
        guard let target = initialSeek else { return }
        initialSeek = nil
        player.seek(to: target)
    }

    func audioPlayerStateChanged(player: AudioStreaming.AudioPlayer,
                                 with newState: AudioPlayerState, previous: AudioPlayerState) {
        guard player === self.player else { return }
        switch newState {
        case .playing:
            guard initialSeek == nil, !player.isSeeking, player.state == .playing else { return }
            let completedSeek = isSeeking
            isSeeking = false
            if !wantsPlayback { player.pause() }
            player.volume = outputVolume
            player.setPresentationEnabled(wantsPlayback)
            transition(to: wantsPlayback ? .playing : .paused)
            loadContinuation?.resume(returning: true)
            loadContinuation = nil
            if completedSeek { onSeekCompleted?() }
        case .bufferring, .running:
            transition(to: .loading)
        case .paused:
            if !isSeeking { transition(to: .paused) }
        case .ready, .stopped, .error, .disposed:
            break
        }
    }

    func audioPlayerDidFinishPlaying(player: AudioStreaming.AudioPlayer, entryId: AudioEntryId,
                                     stopReason: AudioPlayerStopReason, progress: Double, duration: Double) {
        guard player === self.player, currentEntryID == entryId, stopReason == .eof else { return }
        guard queuedEntry == nil else { return }
        finishedPosition = progress
        isSeeking = false
        wantsPlayback = false
        loadContinuation?.resume(returning: false)
        loadContinuation = nil
        transition(to: .paused)
        onEnded?()
    }
    func audioPlayerUnexpectedError(player: AudioStreaming.AudioPlayer, error: AudioPlayerError) {
        guard player === self.player else { return }
        if let queuedEntry, player.readingEntryID == queuedEntry.id {
            cancelQueuedEntry()
            return
        }
        let playbackError: Error
        switch error {
        case .audioSystemError(.sampleBufferOutput), .audioSystemError(.playerStartError), .audioSystemError(.engineFailure):
            playbackError = AudioPlaybackError.outputFailed(error)
        default:
            playbackError = error
        }
        self.error = playbackError
        isSeeking = false
        wantsPlayback = false
        transition(to: .paused)
        loadContinuation?.resume(returning: false)
        loadContinuation = nil
        onFailure?(playbackError)
    }
    func audioPlayerDidFinishBuffering(player: AudioStreaming.AudioPlayer, with entryId: AudioEntryId) {}
    func audioPlayerDidCancel(player: AudioStreaming.AudioPlayer, queuedItems: [AudioEntryId]) {}
    func audioPlayerDidReadMetadata(player: AudioStreaming.AudioPlayer, metadata: [String: String]) {}
}
