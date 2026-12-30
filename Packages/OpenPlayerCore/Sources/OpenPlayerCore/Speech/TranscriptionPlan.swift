import Foundation

/// Which part of the file to listen to next: first what plays now, then what comes after it, and
/// at last the parts before.
public enum TranscriptionPlan {
    /// Short where someone is waiting for the first line, longer elsewhere (fewer restarts), but not
    /// so long that a jump has to wait for much.
    static let firstLength = 60.0
    static let length = 120.0
    /// Gaps shorter than this are rounding, not missing sound.
    static let smallestGap = 0.5

    /// nil when everything is covered. `covered` is sorted and merged.
    public static func next(after position: Double, covered: [Range<Double>], duration: Double) -> Range<Double>? {
        // A moment earlier, so the sentence being spoken isn't cut off.
        let position = max(0, min(position - 2, duration))
        let gaps = self.gaps(covered: covered, duration: duration)
        if let gap = gaps.first(where: { $0.upperBound > position + smallestGap }) {
            let start = max(gap.lowerBound, position)
            let isWaitedFor = start - position < 30
            return start..<min(gap.upperBound, start + (isWaitedFor ? firstLength : length))
        }
        return gaps.first.map { $0.lowerBound..<min($0.upperBound, $0.lowerBound + length) }
    }

    static func gaps(covered: [Range<Double>], duration: Double) -> [Range<Double>] {
        var gaps: [Range<Double>] = []
        var start = 0.0
        for range in covered {
            if range.lowerBound - start > smallestGap { gaps.append(start..<range.lowerBound) }
            start = max(start, range.upperBound)
        }
        if duration - start > smallestGap { gaps.append(start..<duration) }
        return gaps
    }
}
