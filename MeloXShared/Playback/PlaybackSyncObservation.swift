import CryptoKit
import Foundation
import Observation

/// Stores only aggregate evidence for the observation explicitly started in Settings.
@MainActor @Observable
final class PlaybackSyncObservation {
    struct Sample: Codable {
        let date: Date
        let total: Int64
    }

    struct Window: Codable {
        let id: UUID
        let login: String
        let started: Date
        var baseline: Sample?
        var latest: Sample?
        var secondsAtLatestRead = 0
        var readError: String?
        var starts = 0
        var durations = 0
        var acceptedStarts = 0
        var acceptedDurations = 0
        var acceptedSeconds = 0
        var failed = 0
        var lastFailure: String?

        var unresolved: Int { starts + durations - acceptedStarts - acceptedDurations - failed }
    }

    private let defaults: UserDefaults
    private static let key = "playbackSyncObservation.v1"
    private var window: Window? {
        didSet {
            if let window {
                defaults.set(try? JSONEncoder().encode(window), forKey: Self.key)
            } else {
                defaults.removeObject(forKey: Self.key)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key) {
            window = try? JSONDecoder().decode(Window.self, from: data)
        }
    }

    private func fingerprint(_ cookie: String) -> String {
        SHA256.hash(data: Data(cookie.trimmingCharacters(in: .whitespacesAndNewlines).utf8))
            .map { String(format: "%02x", $0) }.joined()
    }

    func current(cookie: String) -> Window? {
        guard let window, window.login == fingerprint(cookie) else { return nil }
        return window
    }

    func begin(cookie: String, baseline: Sample?, error: String?) {
        guard !cookie.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        window = Window(id: UUID(), login: fingerprint(cookie), started: baseline?.date ?? Date(),
                        baseline: baseline, latest: baseline, readError: error)
    }

    func refresh(id: UUID, sample: Sample?, error: String?) {
        guard var updated = window, updated.id == id else { return }
        if let sample {
            updated.latest = sample
            updated.secondsAtLatestRead = updated.acceptedSeconds
        }
        updated.readError = error
        window = updated
    }

    func clear(id: UUID) {
        if window?.id == id { window = nil }
    }

    // nil denotes the start event. A duration of zero is still a duration event.
    func queued(cookie: String, seconds: Int?) -> UUID? {
        guard var updated = current(cookie: cookie) else { return nil }
        if seconds == nil { updated.starts += 1 } else { updated.durations += 1 }
        window = updated
        return updated.id
    }

    func resolved(id: UUID?, seconds: Int?, failure: String?) {
        guard var updated = window, updated.id == id else { return }
        if let failure {
            updated.failed += 1
            updated.lastFailure = failure
        } else if let seconds {
            updated.acceptedDurations += 1
            updated.acceptedSeconds += seconds
        } else {
            updated.acceptedStarts += 1
        }
        window = updated
    }
}

extension NeteaseAPI {
    func listeningFootprintTotal() async throws -> Int64 {
        struct Response: Decodable {
            struct Payload: Decodable { let totalDuration: Int64 }
            let code: Int
            let data: Payload?
        }
        let response: Response = try await client.eapi(
            "/api/content/activity/listen/data/total", authenticated: true)
        try validate(responseCode: response.code)
        guard let total = response.data?.totalDuration, total >= 0 else { throw APIError.invalidResponse }
        return total
    }
}
