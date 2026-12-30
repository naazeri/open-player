import Foundation

/// One recognised word, with times in seconds of the file.
public struct SpokenWord: Codable, Equatable, Sendable {
    /// Includes punctuation. Text starting with a line break marks a new paragraph.
    public var text: String
    public var start: Double
    public var end: Double
    /// Written without a space before it.
    public var join: Bool

    public init(text: String, start: Double, end: Double, join: Bool = false) {
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }

    var isBreak: Bool { text.allSatisfy(\.isWhitespace) }
}

/// What is said in a file. Filled section by section while the file plays.
public struct Transcript: Codable, Equatable, Sendable {
    public struct Cue: Equatable, Sendable, Identifiable {
        public var id: Double { start }
        public var start: Double
        public var end: Double
        public var text: String
    }

    public private(set) var words: [SpokenWord] = []
    /// The finished parts of the file, sorted and merged.
    public private(set) var covered: [Range<Double>] = []
    public let duration: Double
    /// "fa" or "en", once known.
    public var language: String?

    public init(duration: Double, language: String? = nil) {
        self.duration = duration
        self.language = language
    }

    public var progress: Double {
        duration > 0 ? min(1, covered.reduce(0) { $0 + $1.upperBound - $1.lowerBound } / duration) : 0
    }

    public var isComplete: Bool { TranscriptionPlan.next(after: 0, covered: covered, duration: duration) == nil }

    /// Adds a finished section. `newWords` may reach beyond it: sections are heard with a little
    /// sound around them, so words at the edges aren't cut, and only words starting inside count.
    public mutating func add(_ newWords: [SpokenWord], for section: Range<Double>) {
        words.removeAll { section.contains($0.start) }
        var inside = newWords.filter { section.contains($0.start) }
        let index = words.firstIndex { $0.start >= section.upperBound } ?? words.count
        // The same word can land on both sides of an edge when it was timed a little differently.
        if index > 0, let first = inside.first, first.text == words[index - 1].text, first.start - words[index - 1].start < 0.5 {
            inside.removeFirst()
        }
        words.insert(contentsOf: inside, at: index)

        var ranges = covered + [section]
        ranges.sort { $0.lowerBound < $1.lowerBound }
        covered = ranges.reduce(into: []) { merged, range in
            if let last = merged.last, range.lowerBound <= last.upperBound + 0.01 {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
    }

    // MARK: Subtitles and text

    /// Subtitle lines: a new one after a sentence, a pause, about 70 letters or 6 seconds.
    public var cues: [Cue] {
        var groups: [[SpokenWord]] = []
        for word in words where !word.isBreak {
            if let group = groups.last, let first = group.first, let last = group.last, !word.join {
                let length = group.reduce(0) { $0 + $1.text.count + 1 }
                let isSentenceEnd = last.text.last.map { ".?!؟".contains($0) } ?? false
                if !(isSentenceEnd || word.start - last.end > 1 || word.end - first.start > 6 || length + word.text.count > 70) {
                    groups[groups.count - 1].append(word)
                    continue
                }
            } else if !groups.isEmpty {
                groups[groups.count - 1].append(word)
                continue
            }
            groups.append([word])
        }
        var cues = groups.map { Cue(start: $0[0].start, end: $0[$0.count - 1].end, text: Self.join($0)) }
        // Leave short lines up long enough to read, but never over the next one.
        for i in cues.indices {
            let wanted = max(cues[i].end + 0.3, cues[i].start + 1.2)
            cues[i].end = i + 1 < cues.count ? max(min(wanted, cues[i + 1].start), cues[i].start + 0.05) : wanted
        }
        return cues
    }

    public static func srt(_ cues: [Cue]) -> String {
        cues.enumerated().map { "\($0.offset + 1)\n\(srtTime($0.element.start)) --> \(srtTime($0.element.end))\n\($0.element.text)\n" }
            .joined(separator: "\n")
    }

    /// Plain text in paragraphs.
    public var text: String {
        words.split(whereSeparator: \.isBreak).map { Self.join(Array($0)) }.joined(separator: "\n\n")
    }

    private static func join(_ words: [SpokenWord]) -> String {
        words.reduce(into: "") { $0 += ($0.isEmpty || $1.join ? "" : " ") + $1.text.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func srtTime(_ seconds: Double) -> String {
        let ms = Int((max(0, seconds) * 1000).rounded())
        return String(format: "%02d:%02d:%02d,%03d", ms / 3_600_000, ms / 60_000 % 60, ms / 1000 % 60, ms % 1000)
    }

    // MARK: Search

    /// The lines containing `query`; all of them for an empty one.
    public static func search(_ query: String, in cues: [Cue]) -> [Cue] {
        let wanted = searchable(query)
        return wanted.isEmpty ? cues : cues.filter { searchable($0.text).contains(wanted) }
    }

    /// Letters people type differently count as the same: ي/ی, ك/ک, with or without half-space or accents.
    static func searchable(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        let letters = folded.unicodeScalars.compactMap { scalar -> Character? in
            switch scalar {
            case "ي", "ى": return "ی"
            case "ك": return "ک"
            case "أ", "إ", "آ": return "ا"
            case "\u{200C}", "\u{0640}", "\u{064B}"..."\u{0652}": return nil
            default: return Character(scalar)
            }
        }
        return String(letters).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
