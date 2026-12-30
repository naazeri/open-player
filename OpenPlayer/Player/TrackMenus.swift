import AppKit
import OpenPlayerCore

/// A submenu that is filled each time it opens, for lists that depend on the current file.
final class LiveMenu: NSMenu, NSMenuDelegate {
    private let fill: (LiveMenu) -> Void
    private var actions: [ObjectIdentifier: () -> Void] = [:]

    init(title: String, fill: @escaping (LiveMenu) -> Void) {
        self.fill = fill
        super.init(title: title)
        autoenablesItems = false
        delegate = self
    }

    required init(coder: NSCoder) { fatalError("not supported") }

    func menuNeedsUpdate(_ menu: NSMenu) {
        removeAllItems()
        actions = [:]
        fill(self)
    }

    /// Otherwise AppKit fills the menu on every ⌘ key press, looking for a match.
    func menuHasKeyEquivalent(_ menu: NSMenu, for event: NSEvent, target: AutoreleasingUnsafeMutablePointer<AnyObject?>,
                              action: UnsafeMutablePointer<Selector?>) -> Bool { false }

    func add(_ title: String, checked: Bool = false, action: @escaping () -> Void) {
        let item = NSMenuItem(title: title, action: #selector(run(_:)), keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        actions[ObjectIdentifier(item)] = action
        addItem(item)
    }

    func addNote(_ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        addItem(item)
    }

    @objc private func run(_ sender: NSMenuItem) { actions[ObjectIdentifier(sender)]?() }

    /// The item that opens this menu.
    func item() -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = self
        return item
    }
}

/// Audio track, subtitle and chapter lists, for the menu bar and the right-click menu.
extension PlayerController {
    func makeAudioTrackMenu() -> NSMenuItem {
        LiveMenu(title: "Audio Track") { [weak self] menu in
            guard let self else { return }
            let tracks = self.tracks("audio")
            if tracks.isEmpty { menu.addNote("No Audio Tracks") }
            for track in tracks {
                menu.add(track.label, checked: track.isSelected) { self.selectTrack("aid", track) }
            }
            menu.addItem(.separator())
            menu.add(PlayerAction.loadAudio.title()) { self.perform(.loadAudio) }
            menu.items.last?.isEnabled = !self.state.isIdle
        }.item()
    }

    func makeSubtitleTrackMenu() -> NSMenuItem {
        LiveMenu(title: "Subtitle Track") { [weak self] menu in
            guard let self else { return }
            let tracks = self.tracks("sub")
            if tracks.isEmpty {
                menu.addNote("No Subtitles")
            } else {
                menu.add("Off", checked: !tracks.contains(where: \.isSelected)) { self.selectTrack("sid", nil) }
            }
            for track in tracks {
                menu.add(track.label, checked: track.isSelected) { self.selectTrack("sid", track) }
            }
            menu.addItem(.separator())
            menu.add(PlayerAction.loadSubtitle.title()) { self.perform(.loadSubtitle) }
            menu.items.last?.isEnabled = !self.state.isIdle
            if SpeechController.isAvailable, !self.speech.hasWords, !self.speech.isWorking {
                menu.add(PlayerAction.generateSubtitles.title()) { self.perform(.generateSubtitles) }
                menu.items.last?.isEnabled = !self.state.isIdle
            }
        }.item()
    }

    func makeSpeechMenu() -> NSMenuItem {
        LiveMenu(title: "Generated Subtitles") { [weak self] in self?.speech.fill($0) }.item()
    }

    func makeChapterMenu() -> NSMenuItem {
        LiveMenu(title: "Chapters") { [weak self] menu in
            guard let self else { return }
            let list = self.state.chapters
            if list.isEmpty { return menu.addNote("No Chapters") }
            let current = list.index(at: self.state.position)
            for (index, chapter) in list.chapters.enumerated() {
                let time = TimeFormat.short(chapter.time, reference: self.state.duration)
                menu.add("\(list.name(index))  (\(time))", checked: index == current) { self.jump(toChapter: index) }
            }
        }.item()
    }
}
