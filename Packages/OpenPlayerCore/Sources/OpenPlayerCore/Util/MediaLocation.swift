import Foundation

/// Media is either a file on disk or a stream (a link). Both are stored as text in the database
/// and settings: files as their path, which starts with "/", and streams as the whole link.
public enum MediaLocation {
    static let streamSchemes: Set<String> = ["http", "https", "rtsp"]

    /// The media behind a stored path or link.
    public static func url(key: String) -> URL { stream(from: key) ?? URL(fileURLWithPath: key) }

    /// A playable link in text the user typed, pasted or dropped, or nil.
    public static func stream(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(where: \.isNewline), let url = URL(string: percentEncoded(trimmed)), url.isStream,
              let host = url.host(), !host.isEmpty else { return nil }
        return url
    }

    /// Encodes spaces, Persian letters etc. after the server name. `URL` does that itself, but then
    /// also encodes the "%" of what was already encoded, which breaks half-encoded links.
    private static func percentEncoded(_ link: String) -> String {
        guard let scheme = link.range(of: "://"),
              let path = link[scheme.upperBound...].firstIndex(where: { "/?#".contains($0) }) else { return link }
        let bytes = Array(link[path...].utf8)
        var result = String(link[..<path])
        for (i, byte) in bytes.enumerated() {
            let isEscape = byte == UInt8(ascii: "%") && i + 2 < bytes.count
                && [bytes[i + 1], bytes[i + 2]].allSatisfy { Character(Unicode.Scalar($0)).isHexDigit }
            if isEscape || linkCharacters.contains(byte) {
                result.unicodeScalars.append(Unicode.Scalar(byte))
            } else {
                result += String(format: "%%%02X", byte)
            }
        }
        return result
    }

    private static let linkCharacters = Set(
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~:/?#@!$&'()*+,;=".utf8)
}

public extension URL {
    var isStream: Bool { scheme.map { MediaLocation.streamSchemes.contains($0.lowercased()) } ?? false }

    /// A Blu-ray folder (see `BluRayFolder`); no other folder is ever played as an item.
    var isDisc: Bool { isFileURL && hasDirectoryPath }

    /// What the database and mpv use for this media (see `MediaLocation`).
    var mediaKey: String { isStream ? absoluteString : standardizedFileURL.path }

    /// File name for titles and lists; the server name when a link has none.
    var mediaName: String {
        let name = lastPathComponent
        guard isStream, !MediaTypes.isMedia(self) else { return name }
        // Download scripts carry the file in a parameter: "/?s=11&f=films/2025/Name.mp4".
        let values = URLComponents(url: self, resolvingAgainstBaseURL: false)?.queryItems?.compactMap(\.value) ?? []
        let files = values.map { ($0 as NSString).lastPathComponent }
        if let file = files.first(where: { MediaTypes.isMedia(URL(fileURLWithPath: $0)) }) { return file }
        return name.isEmpty || name == "/" ? host() ?? absoluteString : name
    }

    var mediaTitle: String {
        let name = mediaName
        guard !isDisc, !isStream || MediaTypes.isMedia(URL(fileURLWithPath: name)) else { return name }
        return (name as NSString).deletingPathExtension
    }
}
