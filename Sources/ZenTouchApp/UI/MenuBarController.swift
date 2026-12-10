// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import AppKit
import ZenTouchMac

final class MenuBarController: NSObject, NSMenuDelegate {
    var iconSize: NSSize? { item.button?.image?.size }
    var isVisible: Bool { item.isVisible }
    var requestedInputCanBeStopped: Bool { toggle.state == .on && toggle.isEnabled }
    var canStart: Bool { toggle.state == .off && toggle.isEnabled }
    var hasDisconnectedIcon: Bool { item.button?.image === disconnectedIcon }
    private let connectedIcon = MenuBarController.icon("MenuBarTemplate", fallback: "hand.tap")
    private let disconnectedIcon = MenuBarController.icon(
        "MenuBarDisconnectedTemplate", fallback: "display.trianglebadge.exclamationmark")
    private let item = NSStatusBar.system.statusItem(withLength: 32)
    private let status = NSMenuItem(title: "Touch Input Off", action: nil, keyEquivalent: "")
    private let statusView = MenuStatusView()
    private let toggle = NSMenuItem(title: "Touch Input", action: nil, keyEquivalent: "")
    private let permissionsSeparator = NSMenuItem.separator()
    private let input = NSMenuItem(title: "Allow Input Monitoring…", action: nil, keyEquivalent: "")
    private let accessibility = NSMenuItem(title: "Allow Accessibility…", action: nil, keyEquivalent: "")
    var onToggle: (() -> Void)?
    var onSettings: (() -> Void)?
    var onInputSettings: (() -> Void)?
    var onAccessibilitySettings: (() -> Void)?
    var onLogs: (() -> Void)?
    var onHelp: (() -> Void)?
    var onRefresh: (() -> Void)?

    override init() {
        super.init()
        item.autosaveName = "ZenTouchStatusItem"
        item.button?.image = disconnectedIcon
        item.button?.imageScaling = .scaleNone
        item.button?.setAccessibilityLabel("ZenTouch")
        let menu = NSMenu(title: AppIdentity.name)
        menu.autoenablesItems = false
        menu.delegate = self
        status.isEnabled = false
        status.view = statusView
        menu.addItem(status)
        bind(toggle, #selector(toggleInput))
        // A blank off-state image keeps the state column, so every title lines up
        // with the status text and the checkmark shares the status light's column.
        let check = NSImage(named: NSImage.menuOnStateTemplateName)
        toggle.offStateImage = NSImage(size: check?.size ?? NSSize(width: 12, height: 12))
        menu.addItem(toggle)
        menu.addItem(permissionsSeparator)
        bind(input, #selector(openInputSettings))
        bind(accessibility, #selector(openAccessibilitySettings))
        menu.addItem(input)
        menu.addItem(accessibility)
        menu.addItem(.separator())
        menu.addItem(action("Settings…", #selector(showSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(action("ZenTouch Help", #selector(showHelp)))
        // Hold Option to reveal the logs, as system menus do for diagnostics.
        let logs = action("Open Logs Folder", #selector(showLogs))
        logs.isAlternate = true
        logs.keyEquivalentModifierMask = .option
        menu.addItem(logs)
        menu.addItem(action("About ZenTouch", #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(action("Quit ZenTouch", #selector(quit), key: "q"))
        item.menu = menu
    }
    func openForMediaCapture(_ ready: @escaping () -> Void) {
        let capture = Timer(timeInterval: 0.4, repeats: false) { _ in ready() }
        RunLoop.main.add(capture, forMode: .common)
        let timeout = Timer(timeInterval: 30, repeats: false) { [weak self] _ in self?.closeForMediaCapture() }
        RunLoop.main.add(timeout, forMode: .common)
        item.button?.performClick(nil)
        timeout.invalidate()
    }
    func closeForMediaCapture() { item.menu?.cancelTrackingWithoutAnimation() }
    private static func icon(_ name: String, fallback: String) -> NSImage? {
        let image =
            Bundle.main.url(forResource: name, withExtension: "png").flatMap { NSImage(contentsOf: $0) }
            ?? NSImage(systemSymbolName: fallback, accessibilityDescription: "ZenTouch")
        image?.isTemplate = true
        image?.size = NSSize(width: 27, height: 27)
        return image
    }
    private func bind(_ item: NSMenuItem, _ selector: Selector) {
        item.target = self
        item.action = selector
    }
    private func action(_ title: String, _ selector: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        item.target = self
        return item
    }
    func update(
        state: SessionState, permissions: PermissionState, targetAvailable: Bool, controllerAvailable: Bool,
        inputRequested: Bool, suspended: Bool = false, unavailableReason: String? = nil
    ) {
        let label: String
        let color: NSColor
        let hardwareAvailable = targetAvailable && controllerAvailable
        let canPost = permissions.accessibility && permissions.eventPosting
        if !hardwareAvailable {
            label = inputRequested ? "Waiting for ZenScreen" : "ZenScreen Not Connected"
            color = .systemOrange
        } else if suspended {
            label = "Touch Input Paused"
            color = .systemGray
        } else {
            switch state {
            case .stopped:
                label = inputRequested ? "Waiting to Resume" : "Touch Input Off"
                color = inputRequested || !permissions.canBridge ? .systemOrange : .systemGray
            case .running(.contacts):
                label = "Testing Contacts"
                color = .systemBlue
            case .running(.input):
                label = "Touch Input On"
                color = .systemGreen
            }
        }
        status.title = label
        let detail = !hardwareAvailable ? (unavailableReason ?? "Connect your ZenScreen’s USB cable.") : nil
        statusView.update(label: label, detail: detail, color: color, live: state.isRunning)
        let icon = hardwareAvailable ? connectedIcon : disconnectedIcon
        if item.button?.image !== icon { item.button?.image = icon }
        item.button?.toolTip = "ZenTouch — \(label)" + (detail.map { "\n\($0)" } ?? "")
        item.button?.setAccessibilityValue(label)
        // Dim the icon while input is off so the menu bar shows state at a glance.
        item.button?.appearsDisabled = hardwareAvailable && !state.isRunning
        toggle.state = inputRequested ? .on : .off
        toggle.isEnabled =
            inputRequested || (permissions.canBridge && hardwareAvailable && !suspended)
        input.isHidden = permissions.inputMonitoring
        accessibility.isHidden = canPost
        permissionsSeparator.isHidden = input.isHidden && accessibility.isHidden
    }
    func menuWillOpen(_ menu: NSMenu) { onRefresh?() }
    @objc private func toggleInput() { onToggle?() }
    @objc private func showSettings() { onSettings?() }
    @objc private func openInputSettings() { onInputSettings?() }
    @objc private func openAccessibilitySettings() { onAccessibilitySettings?() }
    @objc private func showLogs() { onLogs?() }
    @objc private func showHelp() { onHelp?() }
    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: AppIdentity.name,
            .applicationVersion: AppIdentity.version, .version: "",
            .credits: NSAttributedString(
                string: "Multi-touch input for your ZenScreen.\nMIT License · github.com/pavkam/zentouch"),
        ])
    }
    @objc private func quit() { NSApp.terminate(nil) }
    deinit { NSStatusBar.system.removeStatusItem(item) }
}

/// The menu's first line: a status light and the current state, with the
/// reason underneath when the touchscreen isn't available.
private final class MenuStatusView: NSView {
    private let dot = StatusDot()
    private let label = NSTextField(labelWithString: "")
    private let detail = NSTextField(wrappingLabelWithString: "")
    private var height: NSLayoutConstraint?

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 260, height: 26))
        label.font = .menuFont(ofSize: 0)
        label.textColor = .secondaryLabelColor
        detail.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        detail.textColor = .tertiaryLabelColor
        detail.preferredMaxLayoutWidth = 228
        for view in [dot, label, detail] as [NSView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        height = heightAnchor.constraint(equalToConstant: 26)
        NSLayoutConstraint.activate([
            widthAnchor.constraint(greaterThanOrEqualToConstant: 260),
            dot.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 16),
            dot.centerYAnchor.constraint(equalTo: label.centerYAnchor),
            dot.widthAnchor.constraint(equalToConstant: 12),
            dot.heightAnchor.constraint(equalToConstant: 12),
            label.leadingAnchor.constraint(equalTo: dot.trailingAnchor, constant: 7),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            label.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            detail.leadingAnchor.constraint(equalTo: label.leadingAnchor),
            detail.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            detail.topAnchor.constraint(equalTo: label.bottomAnchor, constant: 1),
            height!,
        ])
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { nil }

    func update(label text: String, detail reason: String?, color: NSColor, live: Bool) {
        label.stringValue = text
        detail.stringValue = reason ?? ""
        detail.isHidden = reason == nil
        dot.color = color
        dot.glows = live
        let extra = reason.map { _ in ceil(detail.intrinsicContentSize.height) + 4 } ?? 0
        height?.constant = 26 + extra
        setAccessibilityLabel([text, reason].compactMap { $0 }.joined(separator: ". "))
    }
}
