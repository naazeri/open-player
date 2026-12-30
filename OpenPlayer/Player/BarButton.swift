import AppKit

/// A control bar button: the whole square around the icon is clickable, and lights up while the
/// mouse is over it.
final class BarButton: NSButton {
    static let size = NSSize(width: 32, height: 34)
    private static let restingTint = NSColor.white.withAlphaComponent(0.85)
    private var isHovered = false { didSet { if isHovered != oldValue { updateLook() } } }

    private let progressLayer = CALayer()

    /// A thin line that grows along the bottom of the button; nil for none.
    var progress: Double? {
        didSet {
            guard progress != oldValue else { return }
            progressLayer.isHidden = progress == nil
            progressLayer.frame = CGRect(x: 6, y: isFlipped ? Self.size.height - 5 : 2.5, width: (Self.size.width - 12) * max(0.08, min(1, progress ?? 0)), height: 2.5)
        }
    }

    init(image: NSImage, tooltip: String) {
        super.init(frame: .zero)
        self.image = image
        isBordered = false
        bezelStyle = .regularSquare
        imagePosition = .imageOnly
        refusesFirstResponder = true
        toolTip = tooltip
        symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
        wantsLayer = true
        layer?.cornerRadius = 8
        progressLayer.backgroundColor = NSColor.controlAccentColor.cgColor
        progressLayer.cornerRadius = 1.25
        progressLayer.isHidden = true
        layer?.addSublayer(progressLayer)
        setContentHuggingPriority(.required, for: .horizontal)
        widthAnchor.constraint(equalToConstant: Self.size.width).isActive = true
        heightAnchor.constraint(equalToConstant: Self.size.height).isActive = true
        updateLook()
    }

    required init?(coder: NSCoder) { fatalError("not supported") }

    override var isEnabled: Bool { didSet { if isEnabled != oldValue { updateLook() } } }
    override var isHighlighted: Bool { didSet { if isHighlighted != oldValue { updateLook() } } }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeInActiveApp, .inVisibleRect],
                                       owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    override func viewDidHide() {
        super.viewDidHide()
        isHovered = false // no mouseExited follows
    }

    private func updateLook() {
        let active = isEnabled && (isHovered || isHighlighted)
        contentTintColor = active ? .white : Self.restingTint
        layer?.backgroundColor = active ? NSColor.white.withAlphaComponent(isHighlighted ? 0.28 : 0.15).cgColor : nil
    }
}
