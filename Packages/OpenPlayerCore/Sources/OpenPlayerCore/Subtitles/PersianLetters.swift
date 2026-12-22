import Foundation

/// Persian subtitles are often typed with the Arabic ي and ك. Replaces those letters with the
/// Persian ones, but only in text that looks Persian: real Arabic subtitles stay as they are.
/// Keep one instance per subtitle track, since a single line is often too short to tell.
public struct PersianLetters {
    private var persian = 0
    private var arabic = 0

    public init() {}

    /// The same for a subtitle event as libass receives it ("order,layer,style,name,…,text"):
    /// only the text changes, since the style has to match the name the file defines.
    public mutating func convertEvent(_ utf8: UnsafeRawBufferPointer) -> [UInt8]? {
        var commas = 0
        guard let comma = utf8.firstIndex(where: {
            if $0 == UInt8(ascii: ",") { commas += 1 }
            return commas == 8
        }) else { return nil }
        let head = utf8[...comma]
        return convert(UnsafeRawBufferPointer(rebasing: utf8[(comma + 1)...])).map { Array(head) + $0 }
    }

    /// The same text with Persian letters, or nil when nothing has to change. The replacements
    /// have the same length in UTF-8, so offsets stay valid. Tags in {…} (font names) are kept.
    public mutating func convert(_ utf8: UnsafeRawBufferPointer) -> [UInt8]? {
        // Arabic script starts at U+0600, i.e. lead bytes D8…DB.
        guard utf8.contains(where: { $0 >= 0xD8 && $0 <= 0xDB }) else { return nil }
        score(String(decoding: utf8, as: UTF8.self))
        guard persian > arabic else { return nil }

        var bytes = [UInt8](utf8)
        var changed = false
        var inTag = false
        var i = 0
        while i + 1 < bytes.count {
            if bytes[i] == UInt8(ascii: "{") { inTag = true }
            if bytes[i] == UInt8(ascii: "}") { inTag = false }
            if bytes[i] == 0xD9, !inTag {
                switch bytes[i + 1] {
                case 0x8A, 0x89: (bytes[i], bytes[i + 1], changed) = (0xDB, 0x8C, true) // ي ى → ی
                case 0x83: (bytes[i], bytes[i + 1], changed) = (0xDA, 0xA9, true) // ك → ک
                case 0xA0...0xA9: (bytes[i], bytes[i + 1], changed) = (0xDB, bytes[i + 1] + 0x10, true) // ٤ → ۴
                default: break
                }
                i += 1
            }
            i += 1
        }
        return changed ? bytes : nil
    }

    public mutating func convert(_ text: String) -> String {
        let converted = Array(text.utf8).withUnsafeBytes { convert($0) }
        return converted.map { String(decoding: $0, as: UTF8.self) } ?? text
    }

    private static let persianLetters = Set("پچژگیک۰۱۲۳۴۵۶۷۸۹".unicodeScalars)
    private static let persianWords: Set<String> = [
        "از", "را", "است", "اين", "اون", "براي", "شما", "كه", "كرد", "كنم", "كني", "كنيد", "مي", "نمي", "بود", "هستم", "هستي", "خيلي",
        "به", "با", "نه", "بله", "هم", "تو", "خوب", "بايد", "دير", "كمي", "ها", "هاي", "دارم", "داري", "دارد", "شد", "شده", "يه",
    ]
    private static let arabicWords: Set<String> = [
        "في", "على", "إلى", "هذا", "هذه", "ذلك", "التي", "الذي", "أن", "إن", "ماذا", "أنا", "أنت", "ليس", "كان", "لكن", "هل", "لقد",
        "يا", "لا", "نعم", "اسمي", "إنه", "أنه", "لماذا", "كيف", "أين", "سوف", "هناك",
    ]

    /// Every word votes at most once, so one Persian name in an Arabic track doesn't flip it.
    private mutating func score(_ text: String) {
        let words = text.unicodeScalars.split { !($0.value >= 0x0620 && $0.value <= 0x06FF) }
        for word in words {
            let string = String(String.UnicodeScalarView(word))
            if word.contains(where: Self.persianLetters.contains) || Self.persianWords.contains(string) {
                persian += 1
            } else if Self.arabicWords.contains(string) || word.last == "\u{0629}" || (word.count > 4 && string.hasPrefix("ال")) {
                arabic += 1
            }
        }
    }
}
