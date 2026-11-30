import Foundation

struct PlaybackSource: Codable, Equatable, Sendable {
    let url: URL
    let headers: [String: String]
    let bitrate: Int?
    let format: String?
    let folderAccess: LocalMusicFolderAccess?
    let quality: MusicQuality?

    nonisolated init(
        url: URL,
        bitrate: Int?,
        format: String?,
        quality: MusicQuality? = nil,
        headers: [String: String] = [:],
        folderAccess: LocalMusicFolderAccess? = nil
    ) {
        self.folderAccess = folderAccess
        self.headers = headers
        self.url = url
        self.bitrate = bitrate
        self.format = format
        self.quality = quality
    }

    // Folder grants belong to the active playback session.
    private enum CodingKeys: String, CodingKey {
        case url, headers, bitrate, format, quality
    }

    nonisolated init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            url: try values.decode(URL.self, forKey: .url),
            bitrate: try values.decodeIfPresent(Int.self, forKey: .bitrate),
            format: try values.decodeIfPresent(String.self, forKey: .format),
            quality: try values.decodeIfPresent(MusicQuality.self, forKey: .quality),
            headers: try values.decodeIfPresent([String: String].self, forKey: .headers) ?? [:]
        )
    }

    var preferredForwardBufferDuration: TimeInterval {
        guard !url.isFileURL else { return 0 }
        if quality?.prefersExtendedBuffering == true
            || (bitrate ?? 0) >= 1_000_000 {
            return 24
        }
        return 16
    }
}
