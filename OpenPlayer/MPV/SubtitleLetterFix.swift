import Foundation
import OpenPlayerCore

/// Shows Arabic ي/ك in Persian subtitles as ی/ک. mpv has no option for replacing subtitle text,
/// but it hands every text subtitle (embedded or external) to libass one event at a time; that
/// call is routed through here. If a future mpv no longer calls libass this way, nothing is
/// installed and subtitles simply show as they are.
enum SubtitleLetterFix {
    private typealias NewTrack = @convention(c) (UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
    private typealias ProcessChunk = @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?, CInt, CLongLong, CLongLong) -> Void

    private static let lock = NSLock() // mpv calls from its own threads
    private static var enabled = true
    private static var tracks: [UnsafeMutableRawPointer: PersianLetters] = [:]
    private static let originalNewTrack: NewTrack? = libass("ass_new_track")
    private static let originalProcessChunk: ProcessChunk? = libass("ass_process_chunk")

    /// Read when a subtitle track is created, so a change applies from the next file.
    static var isEnabled: Bool {
        get { lock.withLock { enabled } }
        set { lock.withLock { enabled = newValue } }
    }

    /// Called before the first file opens, not at launch; takes well under a millisecond.
    static func install() { _ = installed }

    private static let installed: Bool = {
        guard originalNewTrack != nil, originalProcessChunk != nil else { return false }
        let newTrack: NewTrack = { library in
            let track = SubtitleLetterFix.originalNewTrack?(library)
            // Addresses get reused: a new track starts without the old one's language votes.
            if let track {
                SubtitleLetterFix.lock.withLock {
                    SubtitleLetterFix.tracks[track] = SubtitleLetterFix.enabled ? PersianLetters() : nil
                }
            }
            return track
        }
        let processChunk: ProcessChunk = { track, data, size, start, duration in
            guard let track, let data, size > 0,
                  let text = SubtitleLetterFix.convert(UnsafeRawBufferPointer(start: data, count: Int(size)), track: track) else {
                SubtitleLetterFix.originalProcessChunk?(track, data, size, start, duration)
                return
            }
            text.withUnsafeBytes {
                SubtitleLetterFix.originalProcessChunk?(track, $0.bindMemory(to: CChar.self).baseAddress, size, start, duration)
            }
        }
        let library = "libmpv.2.dylib"
        let ok = op_rebind_import(library, "ass_new_track", unsafeBitCast(newTrack, to: UnsafeRawPointer.self))
            && op_rebind_import(library, "ass_process_chunk", unsafeBitCast(processChunk, to: UnsafeRawPointer.self))
        if !ok { NSLog("Subtitle letter fix not available with this mpv") }
        return ok
    }()

    private static func convert(_ text: UnsafeRawBufferPointer, track: UnsafeMutableRawPointer) -> [UInt8]? {
        lock.withLock { tracks[track]?.convertEvent(text) }
    }

    private static func libass<T>(_ name: String) -> T? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: T.self) } // RTLD_DEFAULT
    }
}
