import Foundation
import Observation
import UIKit

nonisolated struct DownloadStorageRepairResult: Sendable {
    static let empty = DownloadStorageRepairResult(
        removedMissingRecordCount: 0,
        removedUntrackedByteCount: 0
    )

    let removedMissingRecordCount: Int
    let removedUntrackedByteCount: Int64

    var repairedAnything: Bool {
        removedMissingRecordCount > 0
            || removedUntrackedByteCount > 0
    }
}

@MainActor
@Observable
final class DownloadStore {
    private(set) var downloads: [DownloadedSong]
    // Song rows observe membership only. Byte progress changes on every delegate callback.
    private var downloadedSongIDs: Set<Int>
    private var downloadingSongIDs: Set<Int> = []
    private(set) var activeDownloads: [Int: ActiveSongDownload] = [:]
    private(set) var errorMessage: String?

    private(set) var hasActiveDownloads = false
    private(set) var completedInBatch = 0
    private var activeFractionSum = 0.0
    private var downloadsWithKnownLength = 0

    var batchSize: Int { completedInBatch + downloadingSongIDs.count }

    // Each song is one unit, including queued songs whose size is still unknown.
    var batchFractionCompleted: Double? {
        guard batchSize > 0, downloadsWithKnownLength > 0 || completedInBatch > 0 else { return nil }
        return min(1, max(0, (Double(completedInBatch) + activeFractionSum) / Double(batchSize)))
    }

    var activeSongs: [Int: Song] {
        activeDownloads.mapValues(\.song)
    }

    var downloadedSongs: [Song] {
        downloads.map(\.song)
    }

    var totalByteCount: Int64 {
        downloads.reduce(0) { $0 + $1.byteCount }
    }

    @ObservationIgnored
    private let api: NeteaseAPI

    @ObservationIgnored
    private let settings: AppSettings

    @ObservationIgnored
    private let storage: DownloadStorage

    @ObservationIgnored
    private let transferClient: DownloadTransferClient

    @ObservationIgnored
    private let database: DownloadDatabase?

    @ObservationIgnored
    private var resolving: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var pending: [UUID: PendingSongDownload] = [:]
    @ObservationIgnored private var waiting: [UUID] = []
    @ObservationIgnored private var pendingProgress: [UUID: (received: Int64, expected: Int64)] = [:]
    @ObservationIgnored private var progressFlush: Task<Void, Never>?
    @ObservationIgnored private var restored = false
    @ObservationIgnored private var preparationTime: UIBackgroundTaskIdentifier = .invalid

    init(
        api: NeteaseAPI,
        settings: AppSettings,
        storage: DownloadStorage? = nil,
        transferClient: DownloadTransferClient? = nil,
        database: DownloadDatabase? = nil
    ) {
        let storage = storage ?? DownloadStorage()
        self.api = api
        self.settings = settings
        self.storage = storage
        self.transferClient = transferClient ?? .shared

        var resolvedDatabase: DownloadDatabase?
        var resolvedDownloads: [DownloadedSong] = []
        var initialErrorMessage: String?
        do {
            let openedDatabase: DownloadDatabase
            if let database {
                openedDatabase = database
            } else {
                openedDatabase = try DownloadDatabase()
            }

            let storedDownloads = try openedDatabase.fetchDownloads()
            resolvedDownloads = storedDownloads.filter {
                storage.containsFile(named: $0.fileName)
            }
            let missingSongIDs = Set(storedDownloads.map(\.id))
                .subtracting(resolvedDownloads.map(\.id))
            for songID in missingSongIDs {
                try openedDatabase.removeDownload(songID: songID)
            }
            resolvedDatabase = openedDatabase
        } catch {
            initialErrorMessage = L10n.format("ui.error.download.open_database_failed", error.localizedDescription)
        }

        self.database = resolvedDatabase
        downloads = resolvedDownloads
        downloadedSongIDs = Set(resolvedDownloads.map(\.id))
        errorMessage = initialErrorMessage
        self.transferClient.store = self
        guard let resolvedDatabase else { return }
        do {
            let scope = PageContentCache.scope(for: settings.cookie)
            for job in try resolvedDatabase.pendingDownloads() {
                if AppFeatureAvailability.downloads, job.accountScope == scope, !contains(songID: job.song.id) {
                    register(job)
                } else {
                    try resolvedDatabase.removePending(job.id)
                }
            }
            Task {
                let attached = await self.transferClient.reconnect()
                waiting.removeAll { attached.contains($0) }
                restored = true
                prepareWaitingDownloads()
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func contains(songID: Int) -> Bool {
        downloadedSongIDs.contains(songID)
    }

    func isDownloading(songID: Int) -> Bool {
        downloadingSongIDs.contains(songID)
    }

    func downloadableSongIDs(in collection: Set<Int>) -> Set<Int> {
        collection.subtracting(downloadedSongIDs).subtracting(downloadingSongIDs)
    }

    func localPlaybackSource(songID: Int) -> PlaybackSource? {
        guard let download = downloads.first(where: { $0.id == songID }) else {
            return nil
        }
        guard storage.containsFile(named: download.fileName) else {
            removeMissingDownload(songID: songID)
            return nil
        }
        return PlaybackSource(
            url: storage.fileURL(fileName: download.fileName),
            bitrate: download.bitrate,
            format: download.format,
            quality: download.quality
        )
    }

    func start(_ song: Song, quality: MusicQuality) {
        start([song], quality: quality)
    }

    func start(_ songs: [Song], quality: MusicQuality) {
        guard AppFeatureAvailability.downloads,
              settings.isContentFeatureEnabled(.downloads) else {
            return
        }
        guard let database else { errorMessage = DownloadDatabaseError.unavailable.localizedDescription; return }
        var seen = downloadingSongIDs.union(downloadedSongIDs)
        let scope = PageContentCache.scope(for: settings.cookie)
        let jobs = songs.filter { seen.insert($0.id).inserted }.map {
            PendingSongDownload(id: UUID(), song: $0, quality: quality, accountScope: scope)
        }
        guard !jobs.isEmpty else { return }
        do {
            try database.savePending(jobs)
            errorMessage = nil
            for job in jobs { register(job) }
            prepareWaitingDownloads()
        } catch { errorMessage = error.localizedDescription }
    }

    private func register(_ job: PendingSongDownload) {
        pending[job.id] = job
        waiting.append(job.id)
        downloadingSongIDs.insert(job.song.id)
        if !hasActiveDownloads { hasActiveDownloads = true }
        activeDownloads[job.song.id] = ActiveSongDownload(song: job.song, quality: job.quality,
                                                         receivedByteCount: 0, expectedByteCount: nil)
    }

    func recordPlayback(_ song: Song) {
        guard AppFeatureAvailability.downloads,
              settings.isContentFeatureEnabled(.downloads) else {
            return
        }
        do {
            guard let database else { return }
            let count = try database.recordPlayback(songID: song.id)
            guard settings.automaticallyCachesFrequentlyPlayedSongs,
                  count >= settings.automaticCachePlaybackThreshold,
                  !contains(songID: song.id),
                  !isDownloading(songID: song.id) else {
                return
            }
            start(song, quality: settings.automaticCacheQuality)
        } catch {
            errorMessage = L10n.format("ui.error.download.record_play_count_failed", error.localizedDescription)
        }
    }

    func cancel(songID: Int) {
        guard let job = pending.values.first(where: { $0.song.id == songID }) else { return }
        do {
            try database?.removePending(job.id)
            forget(job)
            resolving[job.id]?.cancel()
            transferClient.cancel(id: job.id)
        } catch { errorMessage = error.localizedDescription }
    }

    func remove(songID: Int) {
        cancel(songID: songID)
        guard let index = downloads.firstIndex(where: { $0.id == songID }) else { return }
        let download = downloads[index]
        do {
            guard let database else { throw DownloadDatabaseError.unavailable }
            try database.removeDownload(songID: songID)
            downloads.remove(at: index)
            downloadedSongIDs.remove(songID)
            try storage.removeFile(named: download.fileName)
        } catch {
            errorMessage = L10n.format("ui.error.download.delete_song_failed", error.localizedDescription)
        }
    }

    func discardInvalidDownload(songID: Int) {
        cancel(songID: songID)
        guard let index = downloads.firstIndex(where: { $0.id == songID }) else { return }
        let download = downloads.remove(at: index)
        downloadedSongIDs.remove(songID)

        var failures: [String] = []
        do {
            guard let database else { throw DownloadDatabaseError.unavailable }
            try database.removeDownload(songID: songID)
        } catch {
            failures.append(error.localizedDescription)
        }
        do {
            try storage.removeFile(named: download.fileName)
        } catch {
            failures.append(error.localizedDescription)
        }

        if !failures.isEmpty {
            errorMessage = L10n.format(
                "ui.error.download.partial_cache_cleanup",
                failures.joined(separator: L10n.string("ui.common.list_separator"))
            )
        }
    }

    func removeAll() {
        do {
            guard let database else { throw DownloadDatabaseError.unavailable }
            try database.removeAllDownloads()
            for id in pending.keys {
                resolving[id]?.cancel()
                transferClient.cancel(id: id)
            }
            pending.removeAll()
            waiting.removeAll()
            activeDownloads.removeAll()
            downloadingSongIDs.removeAll()
            resetBatchProgress()
            downloads.removeAll()
            downloadedSongIDs.removeAll()
            try storage.removeAllFiles()
        } catch {
            errorMessage = L10n.format("ui.error.download.clear_failed", error.localizedDescription)
        }
    }

    @discardableResult
    func repairStorage() -> DownloadStorageRepairResult {
        errorMessage = nil
        do {
            guard let database else {
                throw DownloadDatabaseError.unavailable
            }

            let missingDownloads = downloads.filter {
                !storage.containsFile(named: $0.fileName)
            }
            let missingSongIDs = Set(
                missingDownloads.map(\.id)
            )
            try database.removeDownloads(
                songIDs: missingSongIDs
            )
            if !missingDownloads.isEmpty {
                downloadedSongIDs.subtract(missingSongIDs)
                downloads.removeAll {
                    missingSongIDs.contains($0.id)
                }
            }

            let removedByteCount =
                try storage.removeUntrackedFiles(
                    keeping: Set(
                        downloads.map(\.fileName)
                    )
                )
            return DownloadStorageRepairResult(
                removedMissingRecordCount:
                    missingDownloads.count,
                removedUntrackedByteCount:
                    removedByteCount
            )
        } catch {
            errorMessage =
                L10n.format("ui.error.download.repair_failed", error.localizedDescription)
            return .empty
        }
    }

    func resetAutomaticCacheHistory() {
        errorMessage = nil
        do {
            guard let database else {
                throw DownloadDatabaseError.unavailable
            }
            try database.clearPlaybackCounts()
        } catch {
            errorMessage =
                L10n.format("ui.error.download.reset_cache_count_failed", error.localizedDescription)
        }
    }

    func optimizeStorageDatabase() {
        errorMessage = nil
        do {
            guard let database else {
                throw DownloadDatabaseError.unavailable
            }
            try database.optimizeStorage()
        } catch {
            errorMessage =
                L10n.format("ui.error.download.optimize_database_failed", error.localizedDescription)
        }
    }

    func clearError() {
        errorMessage = nil
    }

    func isPending(_ id: UUID) -> Bool { pending[id] != nil }

    func updateProgress(id: UUID, received: Int64, expected: Int64) {
        guard pending[id] != nil else { return }
        pendingProgress[id] = (received, expected)
        guard progressFlush == nil else { return }
        progressFlush = Task {
            do { try await Task.sleep(for: .milliseconds(200)) }
            catch { return }
            for (id, counts) in pendingProgress {
                guard let songID = pending[id]?.song.id else { continue }
                applyProgress(songID: songID, received: counts.received, expected: counts.expected)
            }
            pendingProgress.removeAll(keepingCapacity: true)
            progressFlush = nil
        }
    }

    private func applyProgress(songID: Int, received: Int64, expected: Int64) {
        guard var active = activeDownloads[songID] else { return }
        let prior = active.fractionCompleted
        active.receivedByteCount = received
        active.expectedByteCount = expected > 0 ? expected : nil
        let next = active.fractionCompleted
        activeDownloads[songID] = active
        if prior != next {
            activeFractionSum += (next ?? 0) - (prior ?? 0)
            if prior == nil { downloadsWithKnownLength += 1 }
            if next == nil { downloadsWithKnownLength -= 1 }
        }
    }

    private func resetBatchProgress() {
        hasActiveDownloads = false
        progressFlush?.cancel()
        progressFlush = nil
        pendingProgress.removeAll()
        activeFractionSum = 0
        downloadsWithKnownLength = 0
        completedInBatch = 0
    }

    func finish(id: UUID, file: URL, response: URLResponse?) {
        guard var job = pending[id] else { return }
        do {
            if let http = response as? HTTPURLResponse, [401, 403].contains(http.statusCode),
               !job.renewedSource {
                job.renewedSource = true
                job.source = nil
                try database?.savePending([job])
                pending[id] = job
                pendingProgress[id] = nil
                applyProgress(songID: job.song.id, received: 0, expected: 0)
                if !waiting.contains(id) { waiting.append(id) }
                prepareWaitingDownloads()
                return
            }
            guard let database, let source = job.source,
                  let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
                  AppFeatureAvailability.downloads,
                  job.accountScope == PageContentCache.scope(for: settings.cookie)
            else { throw DownloadError.invalidResponse }
            let installed = try storage.installDownloadedFile(from: file, songID: job.song.id,
                                                              format: source.format, sourceURL: source.url)
            let download = DownloadedSong(song: job.song, fileName: installed.fileName,
                                          byteCount: installed.byteCount, bitrate: source.bitrate,
                                          format: source.format, quality: source.quality ?? job.quality,
                                          downloadedAt: Date())
            do { try database.save(download, completing: id) }
            catch {
                try? storage.removeFile(named: installed.fileName)
                throw error
            }
            downloads.insert(download, at: 0)
            downloadedSongIDs.insert(download.id)
            completedInBatch += 1
            forget(job)
        } catch { fail(id: id, error: error) }
    }

    func fail(id: UUID, error: Error) {
        guard let job = pending[id] else { return }
        do { try database?.removePending(id) }
        catch { errorMessage = error.localizedDescription; return }
        forget(job)
        errorMessage = L10n.format("ui.error.download.song_failed", job.song.name, error.localizedDescription)
    }

    private func forget(_ job: PendingSongDownload) {
        pending[job.id] = nil
        pendingProgress[job.id] = nil
        if let fraction = activeDownloads.removeValue(forKey: job.song.id)?.fractionCompleted {
            activeFractionSum -= fraction
            downloadsWithKnownLength -= 1
        }
        downloadingSongIDs.remove(job.song.id)
        if downloadingSongIDs.isEmpty { resetBatchProgress() }
        waiting.removeAll { $0 == job.id }
    }

    private func prepareWaitingDownloads() {
        guard restored else { return }
        // Only URL resolution needs app execution time. Once submitted, iOS owns the transfer.
        if !waiting.isEmpty, preparationTime == .invalid {
            preparationTime = UIApplication.shared.beginBackgroundTask(withName: "Resolve song downloads") { [weak self] in
                self?.endPreparationTime()
            }
        }
        while resolving.count < 3, !waiting.isEmpty {
            let id = waiting.removeFirst()
            guard var job = pending[id] else { continue }
            resolving[id] = Task {
                defer {
                    resolving[id] = nil
                    prepareWaitingDownloads()
                }
                do {
                    guard job.accountScope == PageContentCache.scope(for: settings.cookie) else {
                        throw APIError.notLoggedIn
                    }
                    let source = try await api.downloadSource(for: job.song, quality: job.quality)
                    try Task.checkCancellation()
                    guard pending[id] != nil else { return }
                    guard job.accountScope == PageContentCache.scope(for: settings.cookie) else { throw APIError.notLoggedIn }
                    job.source = source
                    try database?.savePending([job])
                    pending[id] = job
                    transferClient.start(id: id, url: source.url)
                } catch { fail(id: id, error: error) }
            }
        }
        if resolving.isEmpty { endPreparationTime() }
    }

    private func endPreparationTime() {
        guard preparationTime != .invalid else { return }
        UIApplication.shared.endBackgroundTask(preparationTime)
        preparationTime = .invalid
    }

    private func removeMissingDownload(songID: Int) {
        downloads.removeAll { $0.id == songID }
        downloadedSongIDs.remove(songID)
        do {
            guard let database else { throw DownloadDatabaseError.unavailable }
            try database.removeDownload(songID: songID)
        } catch {
            errorMessage = L10n.format("ui.error.download.update_record_failed", error.localizedDescription)
        }
    }

}
