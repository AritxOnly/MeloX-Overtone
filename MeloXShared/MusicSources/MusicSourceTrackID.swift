import CryptoKit
import Foundation

nonisolated struct MusicSourceTrackID: Codable, Hashable {
    let packageID: String
    let trackID: String

    // Retain the catalog namespace even if the original package is later removed.
    let providerID: String?

    init(packageID: String, trackID: String, providerID: String? = nil) {
        self.packageID = packageID
        self.trackID = trackID
        self.providerID = providerID
    }

    var songID: Int {
        let digest = SHA256.hash(data: Data((packageID + "\u{0}" + trackID).utf8))
        let prefix = digest.prefix(7).reduce(0) { ($0 << 8) | Int($1) }
        return -1 - prefix
    }
}
