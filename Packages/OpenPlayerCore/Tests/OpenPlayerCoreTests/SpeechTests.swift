import XCTest
@testable import OpenPlayerCore

final class SpeechTests: XCTestCase {
    private func words(_ text: String, from start: Double, step: Double = 0.5) -> [SpokenWord] {
        text.split(separator: " ").enumerated().map {
            SpokenWord(text: String($0.element), start: start + Double($0.offset) * step, end: start + Double($0.offset) * step + step * 0.8)
        }
    }

    func testSectionsJoinWithoutDuplicates() {
        var transcript = Transcript(duration: 120)
        // Out of order, as after a jump; both sections heard "border" at their edge.
        transcript.add(words("border second part.", from: 60.1), for: 60..<120)
        transcript.add(words("first part", from: 10) + [SpokenWord(text: "border", start: 59.9, end: 60.3)], for: 0..<60)
        XCTAssertEqual(transcript.words.map(\.text), ["first", "part", "border", "border", "second", "part."])
        var ordered = Transcript(duration: 120)
        ordered.add([SpokenWord(text: "border", start: 59.9, end: 60.3), SpokenWord(text: "outside", start: 60.5, end: 61)], for: 0..<60)
        ordered.add(words("border second", from: 60.1), for: 60..<120)
        XCTAssertEqual(ordered.words.map(\.text), ["border", "second"])
        XCTAssertEqual(ordered.covered, [0..<120])
        XCTAssertTrue(ordered.isComplete)
        XCTAssertEqual(ordered.progress, 1)
        // Listening again replaces instead of adding.
        ordered.add(words("new", from: 5), for: 0..<120)
        XCTAssertEqual(ordered.words.map(\.text), ["new"])
    }

    func testCuesAndSRT() {
        var transcript = Transcript(duration: 100)
        transcript.add(words("سلام دوستان. این جمله دوم است", from: 1) + [SpokenWord(text: "بعد", start: 20, end: 20.04)], for: 0..<100)
        let cues = transcript.cues
        XCTAssertEqual(cues.map(\.text), ["سلام دوستان.", "این جمله دوم است", "بعد"])
        XCTAssertEqual(cues[0].end, 2, accuracy: 0.001) // stops where the next begins
        XCTAssertEqual(cues[2].end, 21.2, accuracy: 0.001) // long enough to read
        XCTAssertTrue(Transcript.srt(cues).hasPrefix("1\n00:00:01,000 --> 00:00:02,000\nسلام دوستان.\n\n2\n"))
        var long = Transcript(duration: 100)
        long.add(words(String(repeating: "word ", count: 60), from: 0, step: 0.2), for: 0..<100)
        XCTAssertTrue(long.cues.allSatisfy { $0.text.count <= 70 && $0.end - $0.start <= 6.5 })
        XCTAssertEqual(long.cues.map(\.text).joined(separator: " ").split(separator: " ").count, 60)
    }

    func testTextParagraphs() {
        var transcript = Transcript(duration: 10)
        transcript.add(words("One two.", from: 0) + [SpokenWord(text: "\n\n", start: 1, end: 1, join: true)] + words("Three.", from: 2), for: 0..<10)
        XCTAssertEqual(transcript.text, "One two.\n\nThree.")
        XCTAssertEqual(transcript.cues.count, 2)
    }

    func testSearch() {
        let cues = ["کتاب‌های خوب", "Hello World", "علی رفت"].enumerated().map { Transcript.Cue(start: Double($0.offset), end: 1, text: $0.element) }
        XCTAssertEqual(Transcript.search("كتابهاي", in: cues).map(\.start), [0])
        XCTAssertEqual(Transcript.search("world", in: cues).map(\.start), [1])
        XCTAssertEqual(Transcript.search("علي", in: cues).map(\.start), [2])
        XCTAssertEqual(Transcript.search(" ", in: cues).count, 3)
        XCTAssertTrue(Transcript.search("نیست", in: cues).isEmpty)
    }

    func testPlanFollowsPlayback() {
        func next(_ position: Double, _ covered: [Range<Double>]) -> Range<Double>? {
            TranscriptionPlan.next(after: position, covered: covered, duration: 1000)
        }
        XCTAssertEqual(next(0, []), 0..<60)
        XCTAssertEqual(next(500, []), 498..<558)
        XCTAssertEqual(next(500, [498..<558]), 558..<678) // ahead: longer
        XCTAssertEqual(next(500, [498..<1000]), 0..<120) // then the part before
        XCTAssertEqual(next(500, [0..<400, 498..<1000]), 400..<498)
        XCTAssertEqual(next(100, [498..<1000]), 98..<158) // after a jump back
        XCTAssertEqual(next(480, [498..<1000]), 478..<498)
        XCTAssertNil(next(10, [0..<999.8]))
        XCTAssertEqual(next(999, []), 997..<1000)
        // Always finishes, wherever it starts.
        var transcript = Transcript(duration: 5000)
        var steps = 0
        while let section = TranscriptionPlan.next(after: 1234, covered: transcript.covered, duration: 5000), steps < 200 {
            transcript.add([], for: section)
            steps += 1
        }
        XCTAssertTrue(transcript.isComplete)
        XCTAssertLessThan(steps, 50)
    }

    func testModelFiles() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        XCTAssertFalse(SpeechModel.isInstalled(in: folder))
        let file = folder.appendingPathComponent("a")
        try Data("abc".utf8).write(to: file)
        let hash = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        XCTAssertTrue(SpeechModel.isIntact(file, .init(name: "a", size: 3, sha256: hash)))
        XCTAssertFalse(SpeechModel.isIntact(file, SpeechModel.files[0]))
    }
}
