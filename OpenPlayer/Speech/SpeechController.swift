import AppKit
import CryptoKit
import OpenPlayerCore

/// Makes subtitles from what is said in the current file, always because the user asked for it.
/// Works through the file section by section, starting where it plays (see `TranscriptionPlan`).
/// Main thread only; the listening happens in a `SpeechJob`.
final class SpeechController {
    /// One sound track of one file.
    struct Source: Equatable {
        var media: String
        /// The file the sound is in: the media itself, or an external audio file.
        var path: String
        /// mpv's audio track number; nil for an external audio file.
        var track: Int?
    }

    static let folder = AppPaths.supportDirectory.appendingPathComponent("Speech", isDirectory: true)
    static let modelFolder = folder.appendingPathComponent("Model", isDirectory: true)
    static let transcriptFolder = folder.appendingPathComponent("Transcripts", isDirectory: true)
    static let isAvailable = SpeechEngine.isAvailable

    /// For the search window.
    let results = SpeechResults()
    /// Something the button or the menus show has changed.
    var onChange: (() -> Void)?

    private let mpv: MPVPlayer
    private weak var player: PlayerController?
    private var source: Source?
    private(set) var transcript: Transcript? { didSet { cachedCues = nil } }
    /// Splitting a long film into lines takes a while, and several things need them.
    private var cachedCues: [Transcript.Cue]?
    private var cues: [Transcript.Cue] {
        if let cachedCues { return cachedCues }
        let cues = transcript?.cues ?? []
        cachedCues = cues
        return cues
    }
    private var job: SpeechJob?
    private var bufferTimer: Timer?
    private var downloader: ModelDownloader?
    private var searchWindow: SpeechSearchWindowController?
    /// The subtitle file mpv shows, rewritten as more of the file is done.
    private var subtitleFile: URL?

    init(mpv: MPVPlayer, player: PlayerController) {
        self.mpv = mpv
        self.player = player
    }

    var isWorking: Bool { job != nil }
    /// nil when nothing is being made.
    var progress: Double? { isWorking ? transcript?.progress ?? 0 : nil }
    var hasWords: Bool { transcript?.words.isEmpty == false }
    var isShown: Bool { shownTrack()?.isSelected ?? false }

    // MARK: Starting and stopping

    /// The button and Alt+G: starts, or shows what was made earlier. Returns false when it is time
    /// for the menu instead.
    func start() -> Bool {
        guard !isWorking else { return false }
        guard let source = currentSource() else { return true }
        prepare(source)
        if let transcript, hasWords, shownTrack() == nil {
            show()
            if !transcript.isComplete { generate(language: transcript.language) }
            return true
        }
        if transcript?.isComplete == true { return false }
        generate(language: transcript?.language)
        return true
    }

    /// `language` nil recognises it. `again` drops what was made before.
    func generate(language: String?, again: Bool = false) {
        guard let source = currentSource(), let player else { return }
        guard player.state.duration > 0 else { return mpv.showText("The length of this file isn't known yet") }
        guard SpeechModel.isInstalled(in: Self.modelFolder) else {
            guard downloader == nil else { return }
            downloader = ModelDownloader(folder: Self.modelFolder, window: player.windowController.window)
            downloader?.start { [weak self] installed in
                guard let self else { return }
                self.downloader = nil
                // Another file may be playing by now.
                if installed, self.currentSource() == source { self.generate(language: language, again: again) }
            }
            return
        }
        cancel()
        prepare(source)
        if again || transcript == nil {
            transcript = Transcript(duration: player.state.duration, language: language)
            if again { removeTrack() }
        }
        job = SpeechJob(source: source, models: Self.modelFolder, language: language ?? transcript?.language)
        bufferTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.yieldToPlayback() }
        mpv.showText("Making subtitles…", durationMs: 2000)
        next()
        changed()
    }

    /// Stops and keeps what is done so far.
    func cancel() {
        guard let job else { return }
        job.cancel()
        self.job = nil
        bufferTimer?.invalidate()
        bufferTimer = nil
        save()
        changed()
    }

    /// Another file is opened, or playback ends.
    func reset() {
        cancel()
        source = nil
        transcript = nil
        if let subtitleFile { try? FileManager.default.removeItem(at: subtitleFile.deletingLastPathComponent()) }
        subtitleFile = nil
        changed()
    }

    private func next() {
        guard let job, let transcript, let player else { return }
        guard let section = TranscriptionPlan.next(after: player.state.position, covered: transcript.covered,
                                                   duration: transcript.duration) else { return finish() }
        job.listen(to: section, duration: transcript.duration) { [weak self] result in
            guard let self, self.job === job else { return } // cancelled meanwhile
            switch result {
            case .success(let heard):
                self.transcript?.add(heard.words, for: section)
                if let language = heard.language { self.transcript?.language = language }
                if !heard.words.isEmpty { self.show(keepingChoice: true) }
                self.next()
                self.changed()
            case .failure(SpeechEngine.Failure.unsupportedLanguage(let code)):
                self.cancel()
                self.askForLanguage(insteadOf: code)
            case .failure:
                self.cancel()
                player.showError("The subtitles couldn't be finished.\nThe sound of this file couldn't be read, or the speech recognition stopped.")
            }
        }
    }

    private func finish() {
        cancel()
        mpv.showText(hasWords ? "Subtitles ready" : "No speech was found in this file", durationMs: 2500)
    }

    private func askForLanguage(insteadOf code: String) {
        guard let player else { return }
        let name = Locale(identifier: "en").localizedString(forLanguageCode: code) ?? code
        let alert = NSAlert()
        alert.messageText = "This sounds like \(name)"
        alert.informativeText = "Subtitles can be made from Persian and English speech. If the file is in one of them, choose it."
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Persian")
        alert.addButton(withTitle: "English")
        player.runSheet(alert) { [weak self] response in
            if response == .alertSecondButtonReturn { self?.generate(language: "fa", again: true) }
            if response == .alertThirdButtonReturn { self?.generate(language: "en", again: true) }
        }
    }

    /// Reading a big film from a slow drive twice at once can starve playback, which comes first.
    private func yieldToPlayback() {
        guard let job, let player else { return }
        let isPlaying = !player.state.isPaused && !player.state.isIdle
        // Idle: everything it wants, or the rest of the file, is already in memory.
        let isFull = mpv.getFlag("demuxer-cache-idle") ?? true
        let ahead = mpv.getDouble("demuxer-cache-duration") ?? 0
        job.isHeldBack = isPlaying && !isFull && ahead < (job.isHeldBack ? 15 : 8)
    }

    // MARK: The current file

    /// nil after telling the user why there is nothing to listen to.
    private func currentSource() -> Source? {
        guard let player, !player.state.isIdle, let url = player.playlist.currentURL else { return nil }
        guard !url.isStream else {
            mpv.showText("Subtitles can't be generated for internet links,\nonly for files on this Mac", durationMs: 3000)
            return nil
        }
        guard let track = mpv.getInt("current-tracks/audio/id") else {
            mpv.showText("This file has no sound")
            return nil
        }
        if mpv.getFlag("current-tracks/audio/external") == true, let path = mpv.getString("current-tracks/audio/external-filename") {
            return Source(media: url.mediaKey, path: path, track: nil)
        }
        return Source(media: url.mediaKey, path: url.mediaKey, track: Int(track))
    }

    /// Switches to `source`, with what was made of it earlier.
    private func prepare(_ source: Source) {
        guard source != self.source else { return }
        removeTrack()
        self.source = source
        transcript = (try? Data(contentsOf: Self.file(for: source))).flatMap { try? JSONDecoder().decode(Transcript.self, from: $0) }
        changed()
    }

    private func save() {
        guard let source, let transcript, !transcript.covered.isEmpty else { return }
        try? FileManager.default.createDirectory(at: Self.transcriptFolder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(transcript).write(to: Self.file(for: source), options: .atomic)
    }

    /// Named after the file's path, size and date, so a changed file starts over.
    private static func file(for source: Source) -> URL {
        let attributes = try? FileManager.default.attributesOfItem(atPath: source.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? 0
        let date = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
        let key = "\(source.path)|\(source.track ?? 0)|\(size)|\(Int(date))"
        let name = SHA256.hash(data: Data(key.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined()
        return transcriptFolder.appendingPathComponent(name + ".json")
    }

    private func changed() {
        results.update(cues: cues, transcript: transcript, progress: progress)
        onChange?()
    }

    // MARK: Showing

    /// Shows the subtitles. `keepingChoice`: only updates them if the user has since turned them
    /// off or chosen others.
    func show(keepingChoice: Bool = false) {
        guard let transcript, hasWords else { return }
        let file = subtitleFile ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("openplayer-subtitles-\(UUID().uuidString)/generated.srt")
        let old = shownTrack()
        subtitleFile = file
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(Transcript.srt(cues).utf8).write(to: file, options: .atomic)
        } catch {
            return mpv.showText("Couldn't write the subtitles: \(error.localizedDescription)")
        }
        // Not `sub-reload`, which always selects the track and forgets its title.
        let isSelected = !keepingChoice || old?.isSelected ?? true
        mpv.command(["sub-add", file.path, isSelected ? "select" : "auto", "Generated", transcript.language ?? ""])
        if let old { mpv.command(["sub-remove", String(old.id)]) }
        if isSelected, !keepingChoice || old == nil { mpv.setFlag("sub-visibility", true) }
        onChange?()
    }

    func hide() {
        mpv.setString("sid", "no")
        mpv.showText("Subtitles: Off")
        onChange?()
    }

    private func removeTrack() {
        if let track = shownTrack() { mpv.command(["sub-remove", String(track.id)]) }
    }

    private func shownTrack() -> (id: Int64, isSelected: Bool)? {
        guard let path = subtitleFile?.path else { return nil }
        for i in 0..<(mpv.getInt("track-list/count") ?? 0) where mpv.getString("track-list/\(i)/external-filename") == path {
            guard let id = mpv.getInt("track-list/\(i)/id") else { continue }
            return (id, mpv.getFlag("track-list/\(i)/selected") ?? false)
        }
        return nil
    }

    // MARK: Storage (Settings)

    /// Size on disk, 0 when there is nothing.
    static func size(of folder: URL) -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    // MARK: Search and saving

    func showSearch() {
        guard let player else { return }
        // Text made earlier is there at once; otherwise the window offers to make it.
        if !isWorking, !player.state.isIdle, let source = currentSource() { prepare(source) }
        if searchWindow == nil {
            searchWindow = SpeechSearchWindowController(
                results: results,
                onJump: { [weak self] time in self?.mpv.command(["seek", String(time), "absolute+exact"]) },
                onGenerate: { [weak self] in _ = self?.start() }
            )
        }
        searchWindow?.show(relativeTo: player.windowController.window)
    }

    func closeSearch() { searchWindow?.window?.orderOut(nil) }

    func save(asText: Bool) {
        guard let transcript, let source, let window = player?.windowController.window else { return }
        let media = URL(fileURLWithPath: source.media)
        let text = asText ? transcript.text + "\n" : Transcript.srt(cues)
        let panel = NSSavePanel()
        panel.directoryURL = media.deletingLastPathComponent()
        panel.nameFieldStringValue = media.deletingPathExtension().lastPathComponent + (asText ? ".txt" : ".srt")
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try Data(text.utf8).write(to: url, options: .atomic)
                self?.mpv.showText("Saved \(url.lastPathComponent)", durationMs: 2000)
            } catch {
                self?.player?.showError("“\(url.lastPathComponent)” couldn't be saved.\n\(error.localizedDescription)")
            }
        }
    }

    // MARK: Menu

    func fill(_ menu: LiveMenu) {
        if let progress {
            menu.addNote("Making subtitles… \(Int(progress * 100))%")
            menu.add("Cancel") { [weak self] in self?.cancel() }
            menu.addItem(.separator())
        } else if transcript?.isComplete != true {
            menu.add(transcript == nil ? PlayerAction.generateSubtitles.title() : "Continue Generating") { [weak self] in
                guard let self else { return }
                if self.start() == false { self.generate(language: self.transcript?.language) }
            }
        }
        let isIdle = player?.state.isIdle ?? true
        if isIdle { menu.items.last?.isEnabled = false }
        if hasWords {
            if isShown { menu.add("Hide Generated Subtitles") { [weak self] in self?.hide() } }
            else { menu.add("Show Generated Subtitles") { [weak self] in self?.show() } }
        }
        menu.add(PlayerAction.searchSpeech.title()) { [weak self] in self?.showSearch() }
        menu.items.last?.isEnabled = !isIdle
        if hasWords, !isWorking {
            menu.addItem(.separator())
            menu.add("Save Subtitles (.srt)…") { [weak self] in self?.save(asText: false) }
            menu.add("Save Transcript (.txt)…") { [weak self] in self?.save(asText: true) }
        }
        menu.addItem(.separator())
        let again = LiveMenu(title: transcript == nil ? "Generate in" : "Generate Again in") { [weak self] menu in
            for (title, code) in [("Persian", "fa"), ("English", "en"), ("Detect Language", nil)] as [(String, String?)] {
                menu.add(title) { self?.generate(language: code, again: true) }
            }
        }.item()
        again.isEnabled = !isIdle
        menu.addItem(again)
    }
}

/// Listens to sections of one sound track, one after another on its own queue.
private final class SpeechJob {
    typealias Heard = (words: [SpokenWord], language: String?)

    private let source: SpeechController.Source
    private let models: URL
    private let language: String?
    private let queue = DispatchQueue(label: "openplayer.speech", qos: .userInitiated)
    private let extractor = AudioExtractor()
    private let lock = NSLock()
    private var isCancelled = false // with `lock`
    private var engine: SpeechEngine? // with `lock`

    /// Sound around a section, so words at its edges aren't cut (`Transcript.add` sorts them out).
    private static let margin = 1.0

    init(source: SpeechController.Source, models: URL, language: String?) {
        self.source = source
        self.models = models
        self.language = language
    }

    var isHeldBack: Bool {
        get { extractor.isHeldBack }
        set { extractor.isHeldBack = newValue }
    }

    func cancel() {
        extractor.cancel()
        lock.withLock {
            isCancelled = true
            engine?.stop()
        }
    }

    /// `completion` runs on the main thread, also after `cancel`.
    func listen(to section: Range<Double>, duration: Double, completion: @escaping (Result<Heard, Error>) -> Void) {
        queue.async {
            let result = Result { try self.words(in: section, duration: duration) }
            DispatchQueue.main.async { completion(result) }
        }
    }

    private func words(in section: Range<Double>, duration: Double) throws -> Heard {
        let engine = try runningEngine()
        let start = max(0, section.lowerBound - Self.margin)
        let end = min(duration, section.upperBound + Self.margin)
        let samples = try extractor.samples(of: source.path, from: start, length: end - start, track: source.track)
        let words = try engine.words(in: samples).map { word in
            SpokenWord(text: word.text, start: word.start + start, end: word.end + start, join: word.join)
        }
        return (words, engine.language)
    }

    private func runningEngine() throws -> SpeechEngine {
        try lock.withLock {
            if isCancelled { throw SpeechEngine.Failure.stopped }
            if let engine { return engine }
            let new = try SpeechEngine(models: models, language: language)
            engine = new
            return new
        }
    }
}
