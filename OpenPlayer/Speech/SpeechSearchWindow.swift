import AppKit
import OpenPlayerCore
import SwiftUI

/// What the search window shows of the current file.
final class SpeechResults: ObservableObject {
    @Published private(set) var cues: [Transcript.Cue] = []
    @Published private(set) var progress: Double?
    @Published private(set) var isRightToLeft = false
    /// Listened to the end (even if nothing was said).
    @Published private(set) var isComplete = false

    func update(cues: [Transcript.Cue], transcript: Transcript?, progress: Double?) {
        if cues != self.cues { self.cues = cues }
        if progress != self.progress { self.progress = progress }
        isRightToLeft = transcript?.language == "fa"
        isComplete = transcript?.isComplete ?? false
    }
}

/// Finds sentences in the current file and jumps to them.
final class SpeechSearchWindowController: NSWindowController {
    init(results: SpeechResults, onJump: @escaping (Double) -> Void, onGenerate: @escaping () -> Void) {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 460),
            styleMask: [.titled, .closable, .resizable, .utilityWindow],
            backing: .buffered, defer: false
        )
        panel.title = "Search in Speech"
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = true
        panel.isReleasedWhenClosed = false
        panel.contentMinSize = NSSize(width: 280, height: 240)
        super.init(window: panel)
        panel.contentView = NSHostingView(rootView: SpeechSearchView(results: results, onJump: onJump, onGenerate: onGenerate,
                                                                     onClose: { [weak panel] in panel?.orderOut(nil) }))
        if !panel.setFrameUsingName("SpeechSearch") { panel.setFrameOrigin(.zero) }
        panel.setFrameAutosaveName("SpeechSearch")
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    func show(relativeTo playerWindow: NSWindow?) {
        guard let window else { return }
        if window.frame.origin == .zero {
            if let player = playerWindow, let screen = player.screen {
                let x = min(player.frame.maxX + 8, screen.visibleFrame.maxX - window.frame.width)
                window.setFrameTopLeftPoint(NSPoint(x: x, y: player.frame.maxY))
            } else {
                window.center()
            }
        }
        window.makeKeyAndOrderFront(nil)
        NotificationCenter.default.post(name: SpeechSearchView.focus, object: nil)
    }
}

private struct SpeechSearchView: View {
    static let focus = Notification.Name("OpenPlayerSpeechSearchFocus")

    @ObservedObject var results: SpeechResults
    let onJump: (Double) -> Void
    let onGenerate: () -> Void
    let onClose: () -> Void
    @State private var query = ""
    @FocusState private var isSearching: Bool

    var body: some View {
        let found = Transcript.search(query, in: results.cues)
        VStack(spacing: 0) {
            TextField("Search what is said", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($isSearching)
                .onSubmit { if let first = found.first { onJump(first.start) } }
                .padding(10)
            Divider()
            if results.cues.isEmpty {
                VStack(spacing: 12) {
                    Text(emptyMessage).multilineTextAlignment(.center).foregroundStyle(.secondary)
                    if results.progress == nil, !results.isComplete { Button("Generate Subtitles", action: onGenerate) }
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(found) { cue in
                    Button { onJump(cue.start) } label: { row(cue) }.buttonStyle(.plain)
                }
            }
            Divider()
            HStack {
                Text(query.isEmpty ? "\(results.cues.count) lines" : "\(found.count) of \(results.cues.count) lines")
                Spacer()
                if let progress = results.progress { Text("Listening… \(Int(progress * 100))%") } else { Text("Click to jump there") }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .onAppear { isSearching = true }
        .onReceive(NotificationCenter.default.publisher(for: Self.focus)) { _ in isSearching = true }
        .onExitCommand(perform: onClose)
    }

    private var emptyMessage: String {
        if results.progress != nil { return "Listening…\nLines appear here as they are recognized." }
        if results.isComplete { return "No speech was found in this file." }
        return "To search what is said in this file, its subtitles have to be generated first."
    }

    private func row(_ cue: Transcript.Cue) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(TimeFormat.short(cue.start, reference: results.cues.last?.end ?? cue.start))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Text(cue.text)
                .multilineTextAlignment(results.isRightToLeft ? .trailing : .leading)
                .frame(maxWidth: .infinity, alignment: results.isRightToLeft ? .trailing : .leading)
        }
        .contentShape(Rectangle())
    }
}
