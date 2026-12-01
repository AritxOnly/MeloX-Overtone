import Foundation

struct MusicSourceOrder: Hashable {
    // Package manifests require nonempty IDs. The empty ID denotes the built-in catalog.
    static let netease = ""
    static let iTunesPreviews = "org.melox.itunes-previews"
    let ids: [String]

    init(preferred: String, enabled: [String]) {
        let first = enabled.contains(preferred) ? preferred : Self.netease
        var seen = Set<String>()
        // Offer the preview-only catalog last unless the listener explicitly chose it.
        let fullCatalogs = enabled.filter { $0 != Self.iTunesPreviews }
        let previews = enabled.contains(Self.iTunesPreviews) ? [Self.iTunesPreviews] : []
        ids = ([first, Self.netease] + fullCatalogs + previews).filter { seen.insert($0).inserted }
    }

    @MainActor
    func searchSongs(
        limit: Int, onPartial: (@MainActor ([Song]) -> Void)? = nil,
        using search: @escaping @MainActor (String) async throws -> [Song]
    ) async throws -> [Song] {
        guard limit > 0 else { return [] }
        var remaining = ids[...]
        var firstError: Error?
        // A selected plugin supplements the built-in catalog. Either can populate the list first.
        if let preferred = remaining.first, preferred != Self.netease {
            let catalogs = Array(remaining.prefix(2))
            remaining = remaining.dropFirst(catalogs.count)
            var matches: [String: [Song]] = [:]
            var visible: [Song] = []
            try await withThrowingTaskGroup(of: (String, Result<[Song], Error>).self) { group in
                for id in catalogs {
                    group.addTask { @MainActor in
                        do { return (id, .success(try await search(id))) }
                        catch { return (id, .failure(error)) }
                    }
                }
                for try await (id, result) in group {
                    try Task.checkCancellation()
                    switch result {
                    case .success(let songs) where !songs.isEmpty:
                        matches[id] = songs
                        visible = combinedSongs(catalogs.compactMap { matches[$0] }, limit: limit)
                        onPartial?(visible)
                    case .success: break
                    case .failure(is CancellationError): throw CancellationError()
                    case .failure(let error): firstError = firstError ?? error
                    }
                }
            }
            try Task.checkCancellation()
            if !visible.isEmpty { return visible }
        }
        for id in remaining {
            try Task.checkCancellation()
            do {
                let songs = try await search(id)
                try Task.checkCancellation()
                if !songs.isEmpty {
                    let visible = Array(songs.prefix(limit))
                    onPartial?(visible)
                    return visible
                }
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try Task.checkCancellation()
                if firstError == nil { firstError = error }
            }
        }
        if let firstError { throw firstError }
        return []
    }

    @MainActor
    private func combinedSongs(_ catalogs: [[Song]], limit: Int) -> [Song] {
        var songs: [Song] = []
        var ids = Set<Int>()
        var recordings = Set<String>()
        for index in 0..<(catalogs.map(\.count).max() ?? 0) {
            for catalog in catalogs where catalog.indices.contains(index) {
                let song = catalog[index]
                guard ids.insert(song.id).inserted else { continue }
                if let code = MusicPlaybackRoute.recordingCode(song.isrc),
                   !recordings.insert(code).inserted { continue }
                songs.append(song)
                if songs.count == limit { return songs }
            }
        }
        return songs
    }
}
