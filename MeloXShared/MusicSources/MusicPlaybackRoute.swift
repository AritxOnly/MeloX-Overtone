import Foundation

/// Tracks alternatives already tried for the current queue item, including engine failures.
@MainActor
final class MusicPlaybackRoute {
    private var attempted = Set<String>()
    private(set) var usedAlternative = false

    static func recordingCode(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            .replacingOccurrences(of: "-", with: "")
        guard code.range(of: #"^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$"#, options: .regularExpression) != nil else { return nil }
        return code
    }

    private func candidates(for song: Song, library: MusicSourceLibrary) -> [String] {
        guard !song.isPodcastProgram, song.id > 0 || song.musicSource != nil else { return [] }
        let original = song.musicSource?.packageID ?? MusicSourceOrder.netease
        return library.searchOrder.ids.filter {
            $0 != original && !attempted.contains($0) && $0 != MusicSourceOrder.iTunesPreviews
        }
    }

    func canRecover(_ song: Song) -> Bool {
        !candidates(for: song, library: .shared).isEmpty
    }

    func resolve(_ song: Song, api: NeteaseAPI, recoveringFrom: Error?,
                 isCurrent: () -> Bool, original: () async throws -> PlaybackSource) async throws -> PlaybackSource {
        let originalError: Error
        if let recoveringFrom {
            originalError = recoveringFrom
        } else {
            do { return try await original() }
            catch is CancellationError { throw CancellationError() }
            catch { originalError = error }
        }
        try checkCurrent(isCurrent)
        let library = MusicSourceLibrary.shared
        let ids = candidates(for: song, library: library)
        guard !ids.isEmpty else { throw originalError }
        let ref = song.musicSource
        let namespace = ref?.providerID ?? library.packages.first(where: { $0.id == ref?.packageID })?.manifest.providerId
        var isrc = Self.recordingCode(song.isrc)
        if isrc == nil, ref == nil {
            let details = try? await api.songDetails(ids: [song.id])
            isrc = Self.recordingCode(details?.first(where: { $0.id == song.id })?.isrc)
        }
        let query = ([song.name] + song.artists.map(\.name)).joined(separator: " ")
        for id in ids {
            try checkCurrent(isCurrent)
            attempted.insert(id)
            do {
                let source: PlaybackSource
                if let ref, let namespace, !namespace.isEmpty,
                   library.enabled.contains(where: { $0.id == id && $0.manifest.providerId == namespace }) {
                    let alternative = MusicSourceTrackID(packageID: id, trackID: ref.trackID, providerID: namespace)
                    source = try await library.resolve(alternative)
                } else if let isrc, let match = try await matchingRecording(isrc, query: query, in: id, api: api, isCurrent: isCurrent) {
                    if let alternative = match.musicSource {
                        source = try await library.resolve(alternative)
                    } else {
                        source = try await api.playbackSource(for: match)
                    }
                } else {
                    continue
                }
                try checkCurrent(isCurrent)
                usedAlternative = true
                return source
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try checkCurrent(isCurrent)
            }
        }
        throw originalError
    }

    private func matchingRecording(_ isrc: String, query: String, in id: String, api: NeteaseAPI,
                                   isCurrent: () -> Bool) async throws -> Song? {
        let songs = try await MusicSourceLibrary.shared.songs(matching: query, in: id, limit: 20, api: api)
        try checkCurrent(isCurrent)
        if let match = songs.first(where: { Self.recordingCode($0.isrc) == isrc }) { return match }
        guard id == MusicSourceOrder.netease else { return nil }
        let missing = songs.filter { $0.id > 0 && Self.recordingCode($0.isrc) == nil }.map(\.id)
        guard !missing.isEmpty else { return nil }
        let details = try await api.songDetails(ids: missing)
        try checkCurrent(isCurrent)
        return details.first { missing.contains($0.id) && Self.recordingCode($0.isrc) == isrc }
    }

    private func checkCurrent(_ isCurrent: () -> Bool) throws {
        try Task.checkCancellation()
        guard isCurrent() else { throw CancellationError() }
    }
}
