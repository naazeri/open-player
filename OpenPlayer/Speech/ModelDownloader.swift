import AppKit
import OpenPlayerCore

/// Asks before downloading the speech model, then shows the progress with a Cancel button.
final class ModelDownloader: NSObject, URLSessionDownloadDelegate {
    private let folder: URL
    /// Files wait here until all have arrived and been checked, so nothing half-finished is ever used.
    private let staging: URL
    private weak var window: NSWindow?
    private var completion: ((Bool) -> Void)?
    private var session: URLSession?
    private var remaining = SpeechModel.files
    private var received: Int64 = 0 // of finished files
    private var dialog: NSAlert?
    private let bar = NSProgressIndicator()
    private let label = NSTextField(labelWithString: "")

    init(folder: URL, window: NSWindow?) {
        self.folder = folder
        staging = folder.deletingLastPathComponent().appendingPathComponent("Download", isDirectory: true)
        self.window = window
    }

    private static let sizes: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    /// `completion(true)` once the model is installed; false when it was declined, cancelled or failed.
    func start(completion: @escaping (Bool) -> Void) {
        self.completion = completion
        let alert = NSAlert()
        alert.messageText = "Download the speech model?"
        alert.informativeText = """
            To make subtitles, Open Player needs a speech recognition model for Persian and English \
            (\(Self.sizes.string(fromByteCount: SpeechModel.totalSize)), downloaded once from Hugging Face).

            Everything then happens on this Mac; no sound is sent anywhere.
            """
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Cancel")
        show(alert) { [weak self] response in
            guard let self else { return }
            if response == .alertFirstButtonReturn { self.download() } else { self.finish(false) }
        }
    }

    private func download() {
        try? FileManager.default.removeItem(at: staging)
        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        } catch {
            return fail(error.localizedDescription)
        }
        let alert = NSAlert()
        alert.messageText = "Downloading the speech model…"
        alert.addButton(withTitle: "Cancel")
        bar.isIndeterminate = false
        bar.maxValue = Double(SpeechModel.totalSize)
        bar.frame = NSRect(x: 0, y: 22, width: 280, height: 20)
        label.frame = NSRect(x: 0, y: 0, width: 280, height: 18)
        label.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        label.textColor = .secondaryLabelColor
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 44))
        view.addSubview(bar)
        view.addSubview(label)
        alert.accessoryView = view
        dialog = alert
        report(0)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        next()
        show(alert) { [weak self] _ in
            // Also runs when the finished download closes the dialog; then there is nothing left to cancel.
            guard let self, self.session != nil else { return }
            self.endSession()
            self.finish(false)
        }
    }

    private func next() {
        guard let file = remaining.first else { return install() }
        session?.downloadTask(with: file.url).resume()
    }

    private func report(_ current: Int64) {
        let done = received + current
        bar.doubleValue = Double(done)
        label.stringValue = "\(Self.sizes.string(fromByteCount: done)) of \(Self.sizes.string(fromByteCount: SpeechModel.totalSize))"
    }

    private func install() {
        do {
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.moveItem(at: staging, to: folder)
        } catch {
            return fail(error.localizedDescription)
        }
        endSession()
        closeDialog()
        finish(true)
    }

    private func fail(_ reason: String) {
        endSession()
        closeDialog()
        let alert = NSAlert()
        alert.messageText = "The speech model couldn't be downloaded"
        alert.informativeText = reason
        alert.alertStyle = .warning
        show(alert) { [weak self] _ in self?.finish(false) }
    }

    private func endSession() {
        session?.invalidateAndCancel()
        session = nil
        try? FileManager.default.removeItem(at: staging)
    }

    private func finish(_ installed: Bool) {
        completion?(installed)
        completion = nil
    }

    // MARK: Dialogs

    private func show(_ alert: NSAlert, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        if let window, window.isVisible {
            alert.beginSheetModal(for: window, completionHandler: completion)
        } else {
            // Not runModal: the progress has to keep moving.
            DispatchQueue.main.async { completion(alert.runModal()) }
        }
    }

    private func closeDialog() {
        guard let sheet = dialog?.window else { return }
        dialog = nil
        if let parent = sheet.sheetParent { parent.endSheet(sheet) } else { NSApp.abortModal() }
        sheet.orderOut(nil)
    }

    // MARK: URLSessionDownloadDelegate (on the main queue)

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        report(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard self.session === session, let file = remaining.first else { return }
        guard (downloadTask.response as? HTTPURLResponse)?.statusCode == 200, SpeechModel.isIntact(location, file) else {
            return fail("A file arrived damaged or isn't available. Try again later.")
        }
        do {
            try FileManager.default.moveItem(at: location, to: staging.appendingPathComponent(file.name))
        } catch {
            return fail(error.localizedDescription)
        }
        received += file.size
        remaining.removeFirst()
        report(0)
        next()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard self.session === session, let error else { return }
        fail(error.localizedDescription)
    }
}
