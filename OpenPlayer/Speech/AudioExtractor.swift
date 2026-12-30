import Foundation

/// Reads the sound of a part of a file as 16 kHz mono samples, many times faster than playback, with
/// a separate mpv instance. So everything the player opens works, Blu-ray folders included.
final class AudioExtractor {
    static let sampleRate = 16_000
    private let lock = NSLock()
    private var isCancelled = false
    private var heldBack = false

    /// Pauses the reading while it is true.
    var isHeldBack: Bool {
        get { lock.withLock { heldBack } }
        set { lock.withLock { heldBack = newValue } }
    }

    struct Failed: Error {}

    /// Stops a running `samples` call soon; later calls fail at once.
    func cancel() { lock.withLock { isCancelled = true } }

    private var cancelled: Bool { lock.withLock { isCancelled } }

    /// 32-bit float samples. `track` is mpv's audio track number, nil for the file's default.
    /// Blocks; call it off the main thread. Empty where the file has no sound (e.g. after its end).
    func samples(of source: String, from start: Double, length: Double, track: Int?) throws -> Data {
        guard !cancelled, let handle = mpv_create() else { throw Failed() }
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("openplayer-sound-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: output) }
        let options: [(String, String)] = [
            ("config", "no"), ("terminal", "no"), ("idle", "yes"), ("vid", "no"), ("sid", "no"),
            ("aid", track.map(String.init) ?? "auto"),
            ("ao", "pcm"), ("ao-pcm-waveheader", "no"), ("ao-pcm-file", output.path),
            ("audio-samplerate", String(Self.sampleRate)), ("audio-channels", "mono"), ("audio-format", "float"),
            ("start", String(start)), ("length", String(length)), ("hr-seek", "yes"),
            ("cache", "no"), ("sub-auto", "no"), ("audio-file-auto", "no"), ("cover-art-auto", "no"),
        ]
        for (name, value) in MPVPlayer.disabledScriptOptions + options { MPVPlayer.setOption(handle, name, value) }
        guard mpv_initialize(handle) >= 0, load(source, in: handle), waitForEnd(of: handle) else {
            mpv_terminate_destroy(handle)
            throw Failed()
        }
        mpv_terminate_destroy(handle) // also completes the file
        return (try? Data(contentsOf: output)) ?? Data()
    }

    private func load(_ source: String, in handle: OpaquePointer) -> Bool {
        var args: [UnsafeMutablePointer<CChar>?] = [strdup("loadfile"), strdup(source), nil]
        defer { args.forEach { free($0) } }
        return args.withUnsafeMutableBufferPointer { buffer in
            buffer.baseAddress!.withMemoryRebound(to: UnsafePointer<CChar>?.self, capacity: buffer.count) {
                mpv_command(handle, $0) >= 0
            }
        }
    }

    private func waitForEnd(of handle: OpaquePointer) -> Bool {
        var isPaused = false
        while !cancelled {
            if isHeldBack != isPaused {
                isPaused.toggle()
                mpv_set_property_string(handle, "pause", isPaused ? "yes" : "no")
            }
            guard let event = mpv_wait_event(handle, 0.2)?.pointee else { continue }
            switch event.event_id {
            case MPV_EVENT_END_FILE:
                let end = event.data?.assumingMemoryBound(to: mpv_event_end_file.self).pointee
                return end?.reason != MPV_END_FILE_REASON_ERROR
            case MPV_EVENT_SHUTDOWN: return false
            default: continue
            }
        }
        return false
    }
}
