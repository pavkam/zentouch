// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import AppKit
import ZenTouchCore

/// One gesture: a title, an animated example and a switch. Clicking anywhere
/// on the card flips the switch, like a large hit target on a touchscreen.
final class GestureCard: SettingsSurface {
    let feature: GestureFeature
    let preview: GesturePreviewView
    let toggle = NSSwitch()
    var onChange: ((GestureFeature, Bool) -> Void)?
    private let title: NSTextField
    private let note: NSTextField
    private var hovering = false { didSet { updateColors() } }
    private var pressed = false

    init(feature: GestureFeature) {
        self.feature = feature
        preview = GesturePreviewView(feature: feature)
        title = SettingsStyle.label(feature.title, weight: .semibold, wraps: false)
        note = SettingsStyle.caption(feature.explanation)
        super.init(frame: .zero)
        toggle.target = self
        toggle.action = #selector(changed)
        toggle.controlSize = .small
        toggle.setAccessibilityLabel(feature.title)
        toggle.setAccessibilityHelp(feature.explanation)
        let heading = NSStackView(views: [title, SettingsStyle.flexibleSpace(), toggle])
        heading.alignment = .centerY
        heading.distribution = .fill
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        title.setContentHuggingPriority(.required, for: .horizontal)
        let stack = NSStackView(views: [heading, preview, note])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.setCustomSpacing(4, after: preview)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            heading.widthAnchor.constraint(equalTo: stack.widthAnchor),
            heading.heightAnchor.constraint(equalToConstant: 22),
            preview.widthAnchor.constraint(equalTo: stack.widthAnchor),
            preview.heightAnchor.constraint(equalToConstant: 72),
            note.widthAnchor.constraint(equalTo: stack.widthAnchor),
            note.heightAnchor.constraint(equalToConstant: 28),
            heightAnchor.constraint(equalToConstant: 162),
        ])
        addTrackingArea(
            NSTrackingArea(
                rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }
    required init?(coder: NSCoder) { nil }

    override func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let on = toggle.state == .on && toggle.isEnabled
            let base =
                pressed && hovering
                ? NSColor.secondarySystemFill
                : hovering && toggle.isEnabled ? NSColor.tertiarySystemFill : NSColor.quaternarySystemFill
            layer?.backgroundColor = base.cgColor
            layer?.borderColor =
                (on
                ? NSColor.controlAccentColor.withAlphaComponent(0.35) : NSColor.separatorColor.withAlphaComponent(0.35))
                .cgColor
        }
    }
    override func mouseEntered(with event: NSEvent) { hovering = true }
    override func mouseExited(with event: NSEvent) { hovering = false }
    // Only a press that starts and ends on the card counts. A stray mouse-up,
    // such as one arriving as the window appears under the pointer, does not.
    override func mouseDown(with event: NSEvent) {
        pressed = toggle.isEnabled
        updateColors()
    }
    override func mouseDragged(with event: NSEvent) {
        let inside = bounds.contains(convert(event.locationInWindow, from: nil))
        if hovering != inside { hovering = inside }
    }
    override func mouseUp(with event: NSEvent) {
        defer {
            pressed = false
            updateColors()
        }
        guard pressed, toggle.isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) else { return }
        toggle.state = toggle.state == .on ? .off : .on
        changed()
    }

    func update(enabled: Bool, available: Bool) {
        toggle.state = enabled ? .on : .off
        toggle.isEnabled = available
        preview.enabled = enabled && available
        title.textColor = available ? .labelColor : .tertiaryLabelColor
        note.textColor = available ? .secondaryLabelColor : .tertiaryLabelColor
        updateColors()
    }
    @objc private func changed() {
        preview.enabled = toggle.state == .on
        updateColors()
        onChange?(feature, toggle.state == .on)
    }
}
