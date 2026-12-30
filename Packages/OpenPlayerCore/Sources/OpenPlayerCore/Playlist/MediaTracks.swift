import Foundation

/// An audio or subtitle track of the current file, as listed in the menus.
public struct MediaTrack: Equatable, Sendable {
    public var id: Int
    public var isSelected: Bool
    public var title: String?
    public var language: String?
    public var codec: String?
    public var channels: Int?
    public var isForced: Bool
    public var isExternal: Bool

    public init(id: Int, isSelected: Bool = false, title: String? = nil, language: String? = nil, codec: String? = nil,
                channels: Int? = nil, isForced: Bool = false, isExternal: Bool = false) {
        self.id = id
        self.isSelected = isSelected
        self.title = title
        self.language = language
        self.codec = codec
        self.channels = channels
        self.isForced = isForced
        self.isExternal = isExternal
    }

    /// "2: English — Commentary (DTS-HD MA 5.1)"
    public var label: String {
        var names: [String] = []
        if let language, !language.isEmpty, language != "und" {
            names.append(Locale(identifier: "en").localizedString(forLanguageCode: language) ?? language)
        }
        if let title, !title.isEmpty, !names.contains(title) { names.append(title) }
        if names.isEmpty { names.append("Track \(id)") }

        var details: [String] = []
        let format = [codec.map(Self.codecName), channels.map(Self.channelName)].compactMap { $0 }.joined(separator: " ")
        if !format.isEmpty { details.append(format) }
        if isForced { details.append("forced") }
        if isExternal { details.append("external") }
        return "\(id): " + names.joined(separator: " — ") + (details.isEmpty ? "" : " (\(details.joined(separator: ", ")))")
    }

    private static func codecName(_ codec: String) -> String {
        let names = ["aac": "AAC", "mp3": "MP3", "ac3": "Dolby Digital", "eac3": "Dolby Digital Plus", "truehd": "Dolby TrueHD",
                     "dts": "DTS", "flac": "FLAC", "opus": "Opus", "vorbis": "Vorbis", "alac": "ALAC", "subrip": "SRT",
                     "ass": "ASS", "ssa": "SSA", "webvtt": "VTT", "mov_text": "Text", "hdmv_pgs_subtitle": "PGS",
                     "dvd_subtitle": "VobSub"]
        return names[codec] ?? (codec.hasPrefix("pcm_") ? "PCM" : codec)
    }

    private static func channelName(_ count: Int) -> String {
        [1: "Mono", 2: "Stereo", 6: "5.1", 7: "6.1", 8: "7.1"][count] ?? "\(count) ch"
    }
}

/// The chapters of the current file (the songs of a concert, the chapters of a film or audiobook).
public struct ChapterList: Equatable, Sendable {
    public struct Chapter: Equatable, Sendable {
        public var time: Double
        public var title: String?

        public init(time: Double, title: String? = nil) {
            self.time = time
            self.title = title
        }
    }

    public let chapters: [Chapter]

    /// A single chapter covers the whole file and helps nobody, so it counts as none.
    public init(_ chapters: [Chapter] = []) {
        self.chapters = chapters.count > 1 ? chapters : []
    }

    public var isEmpty: Bool { chapters.isEmpty }

    /// The chapter playing at `time`. Right after a jump the position can be a hair before its start.
    public func index(at time: Double) -> Int? { chapters.lastIndex { $0.time <= time + 0.25 } }

    /// "Chapter 3", or "3. Interstellar" when it has a name.
    public func name(_ index: Int) -> String {
        guard let title = chapters[index].title, !title.isEmpty else { return "Chapter \(index + 1)" }
        return "\(index + 1). \(title)"
    }

    public func next(after time: Double) -> Int? {
        let next = (index(at: time) ?? -1) + 1
        return next < chapters.count ? next : nil
    }

    /// Like every music player: first back to the start of this one, then to the one before.
    public func previous(before time: Double) -> Int? {
        guard let current = index(at: time) else { return nil }
        return time - chapters[current].time > 3 ? current : max(0, current - 1)
    }
}
