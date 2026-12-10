// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import AppKit

/// Shared building blocks for the Settings window, modelled on the grouped
/// forms in System Settings so every pane reads the same way.
enum SettingsStyle {
    static let margin: CGFloat = 20
    static let groupSpacing: CGFloat = 18
    static let rowInsets = NSEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
    static let cornerRadius: CGFloat = 10
    static let contentWidth: CGFloat = 600

    static func label(
        _ value: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor = .labelColor,
        wraps: Bool = true
    ) -> NSTextField {
        let label = wraps ? NSTextField(wrappingLabelWithString: value) : NSTextField(labelWithString: value)
        label.font = .systemFont(ofSize: size, weight: weight)
        label.textColor = color
        label.isSelectable = false
        label.setContentHuggingPriority(.required, for: .vertical)
        label.setContentCompressionResistancePriority(.required, for: .vertical)
        return label
    }

    static func caption(_ value: String) -> NSTextField {
        label(value, size: 11, color: .secondaryLabelColor)
    }

    static func sectionTitle(_ value: String) -> NSTextField {
        let title = label(value, size: 13, weight: .semibold, wraps: false)
        title.setAccessibilityRole(.staticText)
        return title
    }

    static func symbol(_ name: String, size: CGFloat = 13, weight: NSFont.Weight = .regular, color: NSColor)
        -> NSImageView
    {
        let view = NSImageView()
        view.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight))
        view.contentTintColor = color
        view.setContentHuggingPriority(.required, for: .horizontal)
        view.setContentCompressionResistancePriority(.required, for: .horizontal)
        return view
    }

    static func vertical(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fill
        stack.spacing = spacing
        for view in views { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        return stack
    }

    static func flexibleSpace() -> NSView {
        let spacer = NSView()
        spacer.setContentHuggingPriority(.init(1), for: .horizontal)
        spacer.setContentCompressionResistancePriority(.init(1), for: .horizontal)
        spacer.heightAnchor.constraint(equalToConstant: 1).isActive = true
        return spacer
    }
}

/// A rounded, softly filled container that adapts to light and dark mode.
class SettingsSurface: NSView {
    var fill: NSColor = .quaternarySystemFill { didSet { updateColors() } }
    var stroke: NSColor = .separatorColor.withAlphaComponent(0.35) { didSet { updateColors() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = SettingsStyle.cornerRadius
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 1
        updateColors()
    }
    required init?(coder: NSCoder) { nil }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
    func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = fill.cgColor
            layer?.borderColor = stroke.cgColor
        }
    }
}

/// A grouped list of rows separated by inset hairlines.
final class SettingsGroup: SettingsSurface {
    init(_ rows: [NSView]) {
        super.init(frame: .zero)
        var views: [NSView] = []
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = NSBox()
                line.boxType = .separator
                views.append(line)
            }
            views.append(row)
        }
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fill
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        ])
        for view in views {
            if view is NSBox {
                view.leadingAnchor.constraint(equalTo: stack.leadingAnchor, constant: SettingsStyle.rowInsets.left)
                    .isActive = true
                view.trailingAnchor.constraint(equalTo: stack.trailingAnchor, constant: -SettingsStyle.rowInsets.right)
                    .isActive = true
            } else {
                view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
            }
        }
    }
    required init?(coder: NSCoder) { nil }
}

/// One form row: optional leading icon, a title with an optional note, and a
/// trailing control, both centered on the row.
final class SettingsRow: NSView {
    let title: NSTextField
    let note: NSTextField?

    init(icon: NSView? = nil, title: String, note: String? = nil, badge: String? = nil, accessory: NSView? = nil) {
        self.title = SettingsStyle.label(title, wraps: false)
        self.note = note.map(SettingsStyle.caption)
        super.init(frame: .zero)
        var titleViews: [NSView] = [self.title]
        if let badge { titleViews.append(SettingsBadge(badge)) }
        let titleLine = NSStackView(views: titleViews)
        titleLine.spacing = 6
        titleLine.alignment = .centerY
        titleLine.setHuggingPriority(.required, for: .horizontal)
        let text = NSStackView(views: [titleLine] + (self.note.map { [$0] } ?? []))
        text.orientation = .vertical
        text.alignment = .leading
        text.distribution = .fill
        text.spacing = 2
        self.note?.widthAnchor.constraint(equalTo: text.widthAnchor).isActive = true
        // Explicit constraints rather than a stack: text and control both
        // center on the row, and the row shrinks to whichever is taller.
        let insets = SettingsStyle.rowInsets
        var leading = leadingAnchor
        var leadingInset = insets.left
        if let icon {
            icon.translatesAutoresizingMaskIntoConstraints = false
            addSubview(icon)
            NSLayoutConstraint.activate([
                icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
                icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            ])
            leading = icon.trailingAnchor
            leadingInset = 10
        }
        text.translatesAutoresizingMaskIntoConstraints = false
        addSubview(text)
        var constraints = [
            text.leadingAnchor.constraint(equalTo: leading, constant: leadingInset),
            text.centerYAnchor.constraint(equalTo: centerYAnchor),
            text.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: insets.top),
            heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ]
        let snug = heightAnchor.constraint(equalToConstant: 0)
        snug.priority = .defaultLow
        constraints.append(snug)
        if let accessory {
            accessory.translatesAutoresizingMaskIntoConstraints = false
            accessory.setContentHuggingPriority(.required, for: .horizontal)
            accessory.setContentCompressionResistancePriority(.required, for: .horizontal)
            if let stack = accessory as? NSStackView {
                stack.distribution = .fill
                stack.setHuggingPriority(.required, for: .vertical)
                stack.setHuggingPriority(.required, for: .horizontal)
            }
            addSubview(accessory)
            constraints += [
                accessory.leadingAnchor.constraint(greaterThanOrEqualTo: text.trailingAnchor, constant: 12),
                accessory.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
                accessory.centerYAnchor.constraint(equalTo: centerYAnchor),
                accessory.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: insets.top),
            ]
            let fill = text.trailingAnchor.constraint(equalTo: accessory.leadingAnchor, constant: -12)
            fill.priority = .defaultHigh
            constraints.append(fill)
        } else {
            constraints.append(text.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right))
        }
        NSLayoutConstraint.activate(constraints)
    }
    required init?(coder: NSCoder) { nil }

    /// Dims the text with its control so a row never looks live when it isn't.
    func setAvailable(_ available: Bool) {
        title.textColor = available ? .labelColor : .tertiaryLabelColor
        note?.textColor = available ? .secondaryLabelColor : .tertiaryLabelColor
    }
}

/// A small capsule marking an option as experimental.
final class SettingsBadge: NSTextField {
    init(_ value: String) {
        super.init(frame: .zero)
        stringValue = value.uppercased()
        font = .systemFont(ofSize: 9, weight: .semibold)
        textColor = .systemOrange
        isBezeled = false
        isEditable = false
        isSelectable = false
        drawsBackground = false
        alignment = .center
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.borderWidth = 1
        setContentHuggingPriority(.required, for: .horizontal)
        updateColors()
    }
    required init?(coder: NSCoder) { nil }
    override var intrinsicContentSize: NSSize {
        let size = super.intrinsicContentSize
        return NSSize(width: size.width + 10, height: size.height + 2)
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }
    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.12).cgColor
            layer?.borderColor = NSColor.systemOrange.withAlphaComponent(0.35).cgColor
        }
    }
}

/// A status light: a solid dot with a soft halo while the state is live.
final class StatusDot: NSView {
    var color: NSColor = .tertiaryLabelColor { didSet { needsDisplay = true } }
    var glows = false { didSet { needsDisplay = true } }
    override var intrinsicContentSize: NSSize { NSSize(width: 12, height: 12) }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setContentHuggingPriority(.required, for: .horizontal)
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        if glows {
            color.withAlphaComponent(0.25).setFill()
            NSBezierPath(ovalIn: CGRect(x: center.x - 6, y: center.y - 6, width: 12, height: 12)).fill()
        }
        color.setFill()
        NSBezierPath(ovalIn: CGRect(x: center.x - 3.5, y: center.y - 3.5, width: 7, height: 7)).fill()
    }
}
