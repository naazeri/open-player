import Foundation
import OpenPlayerCore

/// The speech recognition program in the app bundle (Speech/open-player-listen), running only while
/// subtitles are being made. All calls block; use them from one background queue.
final class SpeechEngine {
    enum Failure: Error {
        case stopped
        /// The language that is spoken instead, e.g. "de".
        case unsupportedLanguage(String)
    }

    static var program: URL { Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/open-player-listen") }
    static var isAvailable: Bool { FileManager.default.isExecutableFile(atPath: program.path) }

    /// Known after the first section with speech, or from the start when it was given.
    private(set) var language: String?
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var unread = Data()

    /// `language` is "fa", "en", or nil to recognise it.
    init(models: URL, language: String?) throws {
        self.language = language
        process.executableURL = Self.program
        process.arguments = [models.path, language ?? "auto"]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.qualityOfService = .userInitiated
        // Otherwise writing after the program stopped would end the whole app.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
    }

    /// Ends a running `words` call. Safe from any thread.
    func stop() { if process.isRunning { process.terminate() } }

    /// The words in `samples` (see `AudioExtractor`), with times from its start.
    func words(in samples: Data) throws -> [SpokenWord] {
        let blockSize = 30 * AudioExtractor.sampleRate * 4
        for start in stride(from: 0, to: samples.count, by: blockSize) {
            let block = samples[(samples.startIndex + start)..<min(samples.startIndex + start + blockSize, samples.endIndex)]
            try send(UInt32(block.count / 4))
            try input.fileHandleForWriting.write(contentsOf: block.prefix(block.count / 4 * 4))
        }
        try send(0)

        var words: [SpokenWord] = []
        while true {
            let message = try readMessage()
            if let other = message.unsupported { throw Failure.unsupportedLanguage(other) }
            if let known = message.language { language = known }
            words += message.words?.map { SpokenWord(text: $0.text, start: $0.start, end: $0.end, join: $0.join) } ?? []
            if message.done == true { return words }
        }
    }

    private struct Message: Decodable {
        struct Word: Decodable {
            var text: String
            var start, end: Double
            var join: Bool
        }
        var words: [Word]?
        var language, unsupported: String?
        var done: Bool?
    }

    private func send(_ count: UInt32) throws {
        try input.fileHandleForWriting.write(contentsOf: withUnsafeBytes(of: count.littleEndian) { Data($0) })
    }

    private func readMessage() throws -> Message {
        while true {
            if let end = unread.firstIndex(of: UInt8(ascii: "\n")) {
                let line = Data(unread[unread.startIndex..<end])
                unread = Data(unread[unread.index(after: end)...])
                return try JSONDecoder().decode(Message.self, from: line)
            }
            let more = output.fileHandleForReading.availableData
            guard !more.isEmpty else { throw Failure.stopped }
            unread += more
        }
    }
}
