// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import AppKit
import ZenTouchCore

/// A miniature of the touchscreen, drawn at the display's aspect ratio, that
/// mirrors live finger contacts.
final class TouchCanvas: NSView {
    var touches: [Touch] = [] { didSet { needsDisplay = true } }
    var aspectRatio: CGFloat = 16 / 9 {
        didSet { if !aspectRatio.isFinite || aspectRatio <= 0 { aspectRatio = 16 / 9 } else { needsDisplay = true } }
    }
    var placeholder = "Touch the screen to see your fingers here." {
        didSet { if placeholder != oldValue { needsDisplay = true } }
    }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: 196)
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("ZenScreen finger contact preview")
    }
    required init?(coder: NSCoder) { nil }

    /// The largest rectangle with the display's shape that fits, centered.
    var screenRect: CGRect {
        let available = bounds.insetBy(dx: 2, dy: 2)
        var size = CGSize(width: available.width, height: available.width / aspectRatio)
        if size.height > available.height {
            size = CGSize(width: available.height * aspectRatio, height: available.height)
        }
        return CGRect(
            x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width,
            height: size.height
        ).integral
    }

    override func draw(_ dirtyRect: NSRect) {
        let screen = screenRect
        let bezel = NSBezierPath(roundedRect: screen, xRadius: 8, yRadius: 8)
        NSColor.textBackgroundColor.withAlphaComponent(0.55).setFill()
        bezel.fill()
        NSGraphicsContext.saveGraphicsState()
        bezel.addClip()
        // A faint dot grid hints at a surface without competing with fingers.
        NSColor.quaternaryLabelColor.withAlphaComponent(0.35).setFill()
        let step: CGFloat = 24
        var y = screen.minY + step / 2
        while y < screen.maxY {
            var x = screen.minX + step / 2
            while x < screen.maxX {
                NSBezierPath(ovalIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)).fill()
                x += step
            }
            y += step
        }
        NSGraphicsContext.restoreGraphicsState()
        NSColor.separatorColor.setStroke()
        bezel.lineWidth = 1
        bezel.stroke()

        if touches.isEmpty {
            drawPlaceholder(in: screen)
            return
        }
        // Match the on-screen touch indicators so the preview mirrors them.
        let accent = NSColor.systemTeal
        for touch in touches {
            let point = CGPoint(
                x: screen.minX + min(max(touch.x, 0), 1) * screen.width,
                y: screen.minY + min(max(touch.y, 0), 1) * screen.height)
            accent.withAlphaComponent(0.16).setFill()
            NSBezierPath(ovalIn: CGRect(x: point.x - 22, y: point.y - 22, width: 44, height: 44)).fill()
            let core = NSBezierPath(ovalIn: CGRect(x: point.x - 13, y: point.y - 13, width: 26, height: 26))
            accent.setFill()
            core.fill()
            NSColor.white.withAlphaComponent(0.9).setStroke()
            core.lineWidth = 1.5
            core.stroke()
            let label = NSString(string: "\(touch.id + 1)")
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white,
            ]
            let size = label.size(withAttributes: attrs)
            label.draw(at: NSPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), withAttributes: attrs)
        }
        let count = touches.count == 1 ? "1 finger" : "\(touches.count) fingers"
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor,
        ]
        let size = NSString(string: count).size(withAttributes: attrs)
        NSString(string: count).draw(
            at: NSPoint(x: screen.maxX - size.width - 10, y: screen.maxY - size.height - 7), withAttributes: attrs)
    }

    private func drawPlaceholder(in screen: CGRect) {
        if let symbol = NSImage(systemSymbolName: "hand.tap", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 26, weight: .light))
        {
            let tinted = NSImage(size: symbol.size, flipped: false) { rect in
                symbol.draw(in: rect)
                NSColor.tertiaryLabelColor.set()
                rect.fill(using: .sourceAtop)
                return true
            }
            tinted.draw(
                in: CGRect(
                    x: screen.midX - symbol.size.width / 2, y: screen.midY - symbol.size.height - 6,
                    width: symbol.size.width, height: symbol.size.height), from: .zero, operation: .sourceOver,
                fraction: 1, respectFlipped: true, hints: nil)
        }
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        NSString(string: placeholder).draw(
            in: NSRect(x: screen.minX + 12, y: screen.midY + 4, width: screen.width - 24, height: 34),
            withAttributes: [
                .font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: style,
            ])
    }
}
