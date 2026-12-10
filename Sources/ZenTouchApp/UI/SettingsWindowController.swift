// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import AppKit
import ZenTouchCore
import ZenTouchMac

/// The app runs as a menu bar accessory without a main menu, so the window
/// answers the standard window shortcuts itself.
private final class SettingsWindow: NSWindow {
    var onSelectPane: ((Int) -> Void)?
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags == .command, let key = event.charactersIgnoringModifiers?.lowercased() else {
            return super.performKeyEquivalent(with: event)
        }
        switch key {
        case "w":
            performClose(nil)
            return true
        case "m":
            performMiniaturize(nil)
            return true
        case "q":
            NSApp.terminate(nil)
            return true
        case "1", "2", "3":
            onSelectPane?(Int(key)! - 1)
            return true
        default:
            return super.performKeyEquivalent(with: event)
        }
    }
}

private enum SettingsPane: Int, CaseIterable {
    case touch, gestures, app

    var title: String {
        switch self {
        case .touch: return "Touch"
        case .gestures: return "Gestures"
        case .app: return "App"
        }
    }
    var symbol: String {
        switch self {
        case .touch: return "hand.point.up.left"
        case .gestures: return "hand.draw"
        case .app: return "gearshape"
        }
    }
    var identifier: NSToolbarItem.Identifier { .init("org.pavkam.zentouch.pane.\(title.lowercased())") }
}

final class SettingsWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    var loginOptionAvailable: Bool { login.isEnabled }
    var loginOptionState: NSControl.StateValue {
        switch loginStatus {
        case .enabled: return .on
        case .requiresApproval: return .mixed
        case .disabled, .unavailable: return .off
        }
    }
    var loginApprovalVisible: Bool { !loginSettings.isHidden }
    var loginNoteText: String { loginRow.note?.stringValue ?? "" }
    var canStop: Bool { toggle.state == .on && toggle.isEnabled }
    var canStart: Bool { toggle.state == .off && toggle.isEnabled }
    var displaySelectionEnabled: Bool { displays.isEnabled }
    var gestureOptionsEnabled: Bool { cards.values.allSatisfy { $0.toggle.isEnabled } }
    var pointerOptionEnabled: Bool { stationary.isEnabled }
    var touchIndicatorsEnabled: Bool { indicators.isEnabled }
    var selectedTab: Int { pane.rawValue }
    var animationIsActive: Bool { animationTimer != nil }

    private var pane = SettingsPane.touch
    private let toggle = NSSwitch()
    private let headline = SettingsStyle.label("Touch input is off", size: 14, weight: .semibold, wraps: false)
    private let detail = SettingsStyle.caption("Ready.")
    private let dot = StatusDot()
    private var needsAccess = false
    private let setUp = NSButton(title: "Allow Access…", target: nil, action: nil)
    private let displays = NSPopUpButton()
    private let stationary = NSSwitch()
    private let indicators = NSSwitch()
    private let settle = NSPopUpButton()
    private static let settleChoices: [(title: String, seconds: Double)] = [
        ("Don’t wait", 0), ("25 ms", 0.025), ("50 ms (default)", 0.05), ("75 ms", 0.075), ("100 ms", 0.1),
        ("150 ms", 0.15),
    ]
    var settleDelaySelection: Double? {
        Self.settleChoices.indices.contains(settle.indexOfSelectedItem)
            ? Self.settleChoices[settle.indexOfSelectedItem].seconds : nil
    }
    var settleDelayEnabled: Bool { settle.isEnabled }
    private let login = NSSwitch()
    private let loginSettings = NSButton(title: "Open Login Items…", target: nil, action: nil)
    private var loginStatus = LoginItemStatus.disabled
    private var loginLeadingToSwitch: NSLayoutConstraint?
    private var loginLeadingToButton: NSLayoutConstraint?
    private let inputPermission = PermissionRow(
        title: "Input Monitoring", note: "Reads finger contacts from your touchscreen.")
    private let accessibilityPermission = PermissionRow(
        title: "Accessibility", note: "Sends clicks, scrolling and gestures to your Mac.")
    private let permissionNote = SettingsStyle.caption(
        "If macOS asks you to, quit and reopen ZenTouch after allowing access.")
    private let logs = NSButton(title: "Open Logs Folder", target: nil, action: nil)
    private let help = NSButton(title: "Open Help", target: nil, action: nil)
    private let canvas = TouchCanvas()
    private let lockedNote = SettingsStyle.caption("Turn off touch input to change the display or pointer mode.")
    private var displayRow: SettingsRow?
    private var stationaryRow: SettingsRow?
    private var indicatorsRow: SettingsRow?
    private var settleRow: SettingsRow?
    private var loginRow = SettingsRow(title: "Launch at login")
    private let header = SettingsSurface()
    private let container = NSView()
    private var panels: [NSView] = []
    private var cards: [GestureFeature: GestureCard] = [:]
    private var animationTimer: Timer?
    private var motionObserver: NSObjectProtocol?
    private var targets: [ScreenTarget] = []
    var onLoginChange: ((Bool) -> Void)?
    var onLoginSettings: (() -> Void)?
    var onToggle: (() -> Void)?
    var onInputSettings: (() -> Void)?
    var onAccessibilitySettings: (() -> Void)?
    var onSelectDisplay: ((ScreenTarget?) -> Void)?
    var onPointerChange: ((Bool) -> Void)?
    var onGestureChange: ((GestureFeature, Bool) -> Void)?
    var onIndicatorsChange: ((Bool) -> Void)?
    var onSettleDelayChange: ((Double) -> Void)?
    var onLogs: (() -> Void)?
    var onHelp: (() -> Void)?

    init() {
        let width = SettingsStyle.contentWidth + SettingsStyle.margin * 2
        let window = SettingsWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 560),
            styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .preference
        window.titlebarSeparatorStyle = .automatic
        super.init(window: window)
        window.delegate = self
        window.onSelectPane = { [weak self] index in self?.selectTab(index) }
        let toolbar = NSToolbar(identifier: "org.pavkam.zentouch.settings")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        buildContent(in: window)
        show(.touch, animate: false)
        window.center()
        window.setFrameAutosaveName("ZenTouchSettingsWindowV4")
        motionObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.updateAnimationTimer() }
    }

    required init?(coder: NSCoder) { nil }
    deinit {
        animationTimer?.invalidate()
        if let motionObserver { NSWorkspace.shared.notificationCenter.removeObserver(motionObserver) }
    }

    // MARK: Toolbar

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPane.allCases.map(\.identifier)
    }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }
    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        guard let pane = SettingsPane.allCases.first(where: { $0.identifier == itemIdentifier }) else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.label = pane.title
        item.paletteLabel = pane.title
        item.toolTip = "\(pane.title) settings (⌘\(pane.rawValue + 1))"
        item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
        item.target = self
        item.action = #selector(selectToolbarItem(_:))
        return item
    }
    @objc private func selectToolbarItem(_ sender: NSToolbarItem) {
        if let pane = SettingsPane.allCases.first(where: { $0.identifier == sender.itemIdentifier }) {
            show(pane, animate: true)
        }
    }

    // MARK: Animation

    private func updateAnimationTimer() {
        let animate =
            window?.isVisible == true && window?.occlusionState.contains(.visible) == true
            && pane == .gestures && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        guard animate else {
            animationTimer?.invalidate()
            animationTimer = nil
            setAnimationProgress(0.35)
            return
        }
        guard animationTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.setAnimationProgress(ProcessInfo.processInfo.systemUptime.truncatingRemainder(dividingBy: 3) / 3)
        }
        RunLoop.main.add(timer, forMode: .common)
        animationTimer = timer
    }
    func windowDidChangeOcclusionState(_ notification: Notification) { updateAnimationTimer() }
    func windowWillClose(_ notification: Notification) {
        animationTimer?.invalidate()
        animationTimer = nil
    }

    // MARK: Layout

    private func buildContent(in window: NSWindow) {
        guard let root = window.contentView else { return }
        buildHeader()
        panels = [touchPanel(), gesturePanel(), appPanel()]
        for panel in panels {
            panel.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(panel)
            NSLayoutConstraint.activate([
                panel.topAnchor.constraint(equalTo: container.topAnchor),
                panel.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                panel.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            ])
            // No bottom constraint: a hidden pane must never stretch the
            // window. show(_:animate:) sizes the window to the visible pane.
        }
        for view in [header, container] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: SettingsStyle.margin),
                view.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -SettingsStyle.margin),
            ])
        }
        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: root.topAnchor, constant: SettingsStyle.margin),
            container.topAnchor.constraint(equalTo: header.bottomAnchor, constant: SettingsStyle.groupSpacing),
            container.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -SettingsStyle.margin),
        ])
    }

    private func buildHeader() {
        let icon = NSImageView()
        icon.image =
            Bundle.main.url(forResource: "ZenTouch", withExtension: "icns").flatMap(NSImage.init(contentsOf:))
            ?? NSImage(systemSymbolName: "hand.tap", accessibilityDescription: nil)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        NSLayoutConstraint.activate([
            icon.widthAnchor.constraint(equalToConstant: 40), icon.heightAnchor.constraint(equalToConstant: 40),
        ])
        detail.maximumNumberOfLines = 2
        detail.lineBreakMode = .byTruncatingTail
        let statusLine = NSStackView(views: [dot, detail])
        statusLine.distribution = .fill
        statusLine.spacing = 5
        statusLine.alignment = .centerY
        let text = SettingsStyle.vertical([headline, statusLine], spacing: 2)
        text.setContentHuggingPriority(.defaultLow, for: .horizontal)
        text.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        toggle.target = self
        toggle.action = #selector(toggleInput)
        toggle.setAccessibilityLabel("Touch input")
        setUp.target = self
        setUp.action = #selector(showPermissions)
        setUp.controlSize = .small
        setUp.isHidden = true
        setUp.setContentHuggingPriority(.required, for: .horizontal)
        setUp.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = NSStackView(views: [icon, text, setUp, toggle])
        row.spacing = 12
        row.alignment = .centerY
        row.distribution = .fill
        icon.setContentHuggingPriority(.required, for: .horizontal)
        toggle.setContentHuggingPriority(.required, for: .horizontal)
        detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        row.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(row)
        NSLayoutConstraint.activate([
            row.topAnchor.constraint(equalTo: header.topAnchor, constant: 12),
            row.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -12),
            row.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 14),
            row.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            header.heightAnchor.constraint(equalToConstant: 68),
        ])
        header.setAccessibilityElement(true)
        header.setAccessibilityRole(.group)
        header.setAccessibilityLabel("Touch input status")
    }

    private func panel(_ views: [NSView]) -> NSView {
        SettingsStyle.vertical(views, spacing: SettingsStyle.groupSpacing)
    }

    private func titled(_ title: String, _ content: NSView, spacing: CGFloat = 8) -> NSView {
        SettingsStyle.vertical([SettingsStyle.sectionTitle(title), content], spacing: spacing)
    }

    private func touchPanel() -> NSView {
        displays.target = self
        displays.action = #selector(selectDisplay)
        displays.setAccessibilityLabel("Display receiving ZenScreen touch input")
        displays.widthAnchor.constraint(equalToConstant: 230).isActive = true
        stationary.target = self
        stationary.action = #selector(changePointer)
        stationary.setAccessibilityLabel("Keep pointer stationary")
        indicators.target = self
        indicators.action = #selector(changeIndicators)
        indicators.setAccessibilityLabel("Show touch indicators")
        let displayRow = SettingsRow(
            title: "Display", note: "The screen that receives your touches.", accessory: displays)
        let preview = SettingsSurface()
        preview.fill = .clear
        preview.stroke = .clear
        canvas.translatesAutoresizingMaskIntoConstraints = false
        preview.addSubview(canvas)
        NSLayoutConstraint.activate([
            canvas.topAnchor.constraint(equalTo: preview.topAnchor, constant: 2),
            canvas.bottomAnchor.constraint(equalTo: preview.bottomAnchor, constant: -12),
            canvas.leadingAnchor.constraint(equalTo: preview.leadingAnchor, constant: 14),
            canvas.trailingAnchor.constraint(equalTo: preview.trailingAnchor, constant: -14),
            canvas.heightAnchor.constraint(equalToConstant: 196),
        ])
        let surface = SettingsGroup([displayRow, preview])
        settle.target = self
        settle.action = #selector(changeSettle)
        settle.addItems(withTitles: Self.settleChoices.map(\.title))
        settle.setAccessibilityLabel("Wait for more fingers")
        let settleRow = SettingsRow(
            title: "Wait for more fingers",
            note: "How long a moving finger waits for others before it starts dragging. "
                + "Raise it if scrolls or pinches sometimes start as drags.",
            accessory: settle)
        self.settleRow = settleRow
        let indicatorsRow = SettingsRow(
            title: "Show touch indicators", note: "Soft rings follow your fingers on the touchscreen.",
            accessory: indicators)
        let stationaryRow = SettingsRow(
            title: "Keep pointer stationary",
            note: "Touches reach the window under your finger while the mouse stays put. "
                + "Taps on the menu bar, menus and Dock move it briefly, then put it back.",
            badge: "Experimental", accessory: stationary)
        self.displayRow = displayRow
        self.indicatorsRow = indicatorsRow
        self.stationaryRow = stationaryRow
        lockedNote.isHidden = true
        return panel([
            titled("Touch surface", surface),
            titled("While touching", SettingsGroup([settleRow, indicatorsRow, stationaryRow])),
            lockedNote,
        ])
    }

    private func gesturePanel() -> NSView {
        var rows: [NSView] = [
            SettingsStyle.label(
                "Choose what your fingers do. Click a card or its switch; changes apply the next time you touch the screen.",
                size: 12, color: .secondaryLabelColor)
        ]
        let features = GestureFeature.allCases
        for index in stride(from: 0, to: features.count, by: 2) {
            let pair = features[index..<min(index + 2, features.count)].map { feature in
                let card = GestureCard(feature: feature)
                card.onChange = { [weak self] feature, enabled in self?.onGestureChange?(feature, enabled) }
                cards[feature] = card
                return card
            }
            let row = NSStackView(views: pair)
            row.distribution = .fillEqually
            row.spacing = 12
            rows.append(row)
        }
        return SettingsStyle.vertical(rows, spacing: 12)
    }

    private func appPanel() -> NSView {
        login.target = self
        login.action = #selector(changeLogin)
        login.setAccessibilityLabel("Launch at login")
        loginSettings.target = self
        loginSettings.action = #selector(openLoginSettings)
        loginSettings.controlSize = .small
        loginSettings.isHidden = true
        // Plain constraints keep the approval button snug beside the switch
        // and let the container hug just the switch while it's hidden.
        let loginControls = NSView()
        for control in [loginSettings, login] {
            control.translatesAutoresizingMaskIntoConstraints = false
            loginControls.addSubview(control)
            NSLayoutConstraint.activate([
                control.centerYAnchor.constraint(equalTo: loginControls.centerYAnchor),
                control.topAnchor.constraint(greaterThanOrEqualTo: loginControls.topAnchor),
            ])
        }
        let snug = loginControls.heightAnchor.constraint(equalToConstant: 0)
        snug.priority = .defaultLow
        NSLayoutConstraint.activate([
            snug,
            login.trailingAnchor.constraint(equalTo: loginControls.trailingAnchor),
            loginSettings.trailingAnchor.constraint(equalTo: login.leadingAnchor, constant: -10),
        ])
        loginLeadingToSwitch = login.leadingAnchor.constraint(equalTo: loginControls.leadingAnchor)
        loginLeadingToButton = loginSettings.leadingAnchor.constraint(equalTo: loginControls.leadingAnchor)
        loginLeadingToSwitch?.isActive = true
        loginRow = SettingsRow(
            title: "Launch at login", note: "Starts in the menu bar when you sign in.", accessory: loginControls)
        inputPermission.button.target = self
        inputPermission.button.action = #selector(allowInput)
        accessibilityPermission.button.target = self
        accessibilityPermission.button.action = #selector(allowAccessibility)
        for button in [logs, help] {
            button.target = self
            button.controlSize = .small
        }
        logs.action = #selector(showLogs)
        help.action = #selector(showHelp)
        let logsRow = SettingsRow(
            title: "Diagnostic logs",
            note: "Include touch positions and actions. Review them before sharing.", accessory: logs)
        let helpRow = SettingsRow(title: "ZenTouch Help", note: "Setup, gestures and troubleshooting.", accessory: help)
        let version = SettingsStyle.caption(
            "ZenTouch \(AppIdentity.version). Quitting from the menu bar restores the touch controller and stops input."
        )
        return panel([
            titled("General", SettingsGroup([loginRow])),
            SettingsStyle.vertical(
                [
                    SettingsStyle.sectionTitle("Permissions"),
                    SettingsGroup([inputPermission.row, accessibilityPermission.row]), permissionNote,
                ], spacing: 8),
            titled("Troubleshooting", SettingsGroup([logsRow, helpRow])),
            version,
        ])
    }

    /// Fits the window to the pane, keeping its top edge where it is.
    private func show(_ pane: SettingsPane, animate: Bool) {
        self.pane = pane
        guard let window, let root = window.contentView else { return }
        for (offset, panel) in panels.enumerated() { panel.isHidden = offset != pane.rawValue }
        window.toolbar?.selectedItemIdentifier = pane.identifier
        setUp.isHidden = !needsAccess || pane == .app
        window.title = pane.title
        root.layoutSubtreeIfNeeded()
        root.layoutSubtreeIfNeeded()
        let panelHeight = panels[pane.rawValue].frame.height
        let contentHeight = SettingsStyle.margin * 2 + 68 + SettingsStyle.groupSpacing + ceil(panelHeight)
        let width = SettingsStyle.contentWidth + SettingsStyle.margin * 2
        var frame = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: contentHeight))
        frame.origin = NSPoint(x: window.frame.minX, y: window.frame.maxY - frame.height)
        window.minSize = frame.size
        window.maxSize = frame.size
        if frame != window.frame {
            let animated = animate && window.isVisible && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            window.setFrame(frame, display: true, animate: animated)
        }
        updateAnimationTimer()
    }

    // MARK: Public interface

    func present() {
        // The autosaved frame keeps its position, but its height may be from another pane.
        show(pane, animate: false)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        updateAnimationTimer()
    }
    func selectTab(_ index: Int) {
        guard let pane = SettingsPane(rawValue: index) else { return }
        show(pane, animate: true)
    }
    func gestureState(_ feature: GestureFeature) -> NSControl.StateValue? { cards[feature]?.toggle.state }
    func setAnimationProgress(_ value: Double) { for card in cards.values { card.preview.progress = value } }
    func update(
        state: SessionState, permissions: PermissionState, targets: [ScreenTarget], selected: ScreenTarget?,
        controllerAvailable: Bool, experimentalPinch: Bool, threeFingerSwipes: Bool, showTouchIndicators: Bool,
        keepPointerStationary: Bool = false, gestureOptions: GestureOptions? = nil,
        inputRequested: Bool, targetAvailable: Bool, suspended: Bool = false, message: String
    ) {
        let canPost = permissions.accessibility && permissions.eventPosting
        inputPermission.update(granted: permissions.inputMonitoring)
        accessibilityPermission.update(granted: canPost)
        permissionNote.isHidden = permissions.inputMonitoring && canPost
        if targets != self.targets || displays.numberOfItems == 0 {
            self.targets = targets
            displays.removeAllItems()
            displays.addItem(withTitle: targets.isEmpty ? "No displays found" : "Choose a display…")
            for target in targets {
                displays.addItem(withTitle: target.name)
                if target.isSupportedTouchDisplay {
                    displays.lastItem?.image = NSImage(
                        systemSymbolName: "hand.tap", accessibilityDescription: "Supported touchscreen")
                }
            }
        }
        if let selected, let index = targets.firstIndex(of: selected) {
            displays.selectItem(at: index + 1)
        } else {
            displays.selectItem(at: 0)
        }
        let hardwareAvailable = targetAvailable && controllerAvailable
        let locked = state.isRunning
        displays.isEnabled =
            !locked && controllerAvailable && !suspended
            && (targetAvailable || targets.contains(where: { $0.isSupportedTouchDisplay }))
        displayRow?.setAvailable(displays.isEnabled || locked)
        stationary.state = keepPointerStationary ? .on : .off
        stationary.isEnabled = !locked && hardwareAvailable && !suspended
        stationaryRow?.setAvailable(stationary.isEnabled)
        indicators.state = showTouchIndicators ? .on : .off
        indicators.isEnabled = hardwareAvailable && !suspended
        indicatorsRow?.setAvailable(indicators.isEnabled)
        lockedNote.isHidden = !(locked && hardwareAvailable && !suspended)
        let options =
            gestureOptions
            ?? GestureOptions(
                pinch: experimentalPinch, desktops: threeFingerSwipes, missionControl: threeFingerSwipes,
                appExpose: threeFingerSwipes)
        // Pick the closest choice, so a hand-edited default still shows sensibly.
        let closest = Self.settleChoices.indices.min {
            abs(Self.settleChoices[$0].seconds - options.fingerSettleDelay)
                < abs(Self.settleChoices[$1].seconds - options.fingerSettleDelay)
        }
        if let closest { settle.selectItem(at: closest) }
        settle.isEnabled = hardwareAvailable && !suspended
        settleRow?.setAvailable(settle.isEnabled)
        for (feature, card) in cards {
            card.update(enabled: options[feature], available: hardwareAvailable && !suspended)
        }
        let requested = state.isRunning || inputRequested
        toggle.state = requested ? .on : .off
        toggle.isEnabled = requested || (permissions.canBridge && hardwareAvailable && !suspended)
        let blocked = !hardwareAvailable || !permissions.canBridge
        switch (state, suspended) {
        case (.running(.input), _):
            headline.stringValue = "Touch input is on"
            dot.color = .systemGreen
        case (.running(.contacts), _):
            headline.stringValue = "Testing finger contacts"
            dot.color = .systemBlue
        case (_, true):
            headline.stringValue = "Touch input is paused"
            dot.color = .systemGray
        case _ where inputRequested:
            headline.stringValue = "Waiting to resume touch input"
            dot.color = .systemOrange
        default:
            headline.stringValue = "Touch input is off"
            dot.color = blocked ? .systemOrange : .tertiaryLabelColor
        }
        dot.glows = state.isRunning
        needsAccess = !permissions.canBridge && !state.isRunning
        setUp.isHidden = !needsAccess || pane == .app
        detail.stringValue =
            needsAccess && !inputRequested && hardwareAvailable
            ? "Allow Input Monitoring and Accessibility to get started." : message
        detail.toolTip = detail.stringValue
        header.setAccessibilityValue("\(headline.stringValue). \(detail.stringValue)")
        canvas.aspectRatio = selected?.geometry.map { $0.bounds.width / max($0.bounds.height, 1) } ?? 16 / 9
        canvas.placeholder =
            !hardwareAvailable
            ? "Connect your ZenScreen to preview touches."
            : state.isRunning ? "Touch the screen to see your fingers here." : "Turn on touch input to preview touches."
        if panels.indices.contains(pane.rawValue), window?.isVisible == true {
            // Notes can appear or wrap differently; keep the pane snug.
            show(pane, animate: false)
        }
    }
    func updatePreview(frame: TouchFrame) {
        guard window?.isVisible == true else { return }
        canvas.touches = frame.touches
        canvas.setAccessibilityValue(
            frame.touches.count == 1 ? "1 finger on the screen" : "\(frame.touches.count) fingers on the screen")
    }
    func updateLoginItem(status: LoginItemStatus, error: String? = nil) {
        loginStatus = status
        login.state = status == .enabled || status == .requiresApproval ? .on : .off
        login.isEnabled = status != .unavailable
        loginRow.setAvailable(login.isEnabled)
        loginSettings.isHidden = status != .requiresApproval
        // Deactivate before activating so the two never conflict.
        let showsButton = !loginSettings.isHidden
        (showsButton ? loginLeadingToSwitch : loginLeadingToButton)?.isActive = false
        (showsButton ? loginLeadingToButton : loginLeadingToSwitch)?.isActive = true
        guard let note = loginRow.note else { return }
        note.textColor = error == nil ? (login.isEnabled ? .secondaryLabelColor : .tertiaryLabelColor) : .systemRed
        if let error {
            note.stringValue = "Couldn’t update launch at login: \(error)"
        } else {
            switch status {
            case .enabled, .disabled:
                note.stringValue = "Starts in the menu bar when you sign in, and resumes touch input if it was on."
            case .requiresApproval:
                note.textColor = .systemOrange
                note.stringValue = "Waiting for your approval in System Settings → General → Login Items."
            case .unavailable: note.stringValue = "Move ZenTouch to the Applications folder to launch it at login."
            }
        }
    }
    @objc private func changeLogin() { onLoginChange?(loginStatus == .disabled) }
    @objc private func openLoginSettings() { onLoginSettings?() }
    @objc private func toggleInput() { onToggle?() }
    @objc private func allowInput() { onInputSettings?() }
    @objc private func allowAccessibility() { onAccessibilitySettings?() }
    @objc private func selectDisplay() {
        let index = displays.indexOfSelectedItem - 1
        onSelectDisplay?(targets.indices.contains(index) ? targets[index] : nil)
    }
    @objc private func changePointer() { onPointerChange?(stationary.state == .on) }
    @objc private func changeSettle() {
        if let seconds = settleDelaySelection { onSettleDelayChange?(seconds) }
    }
    @objc private func changeIndicators() { onIndicatorsChange?(indicators.state == .on) }
    @objc private func showLogs() { onLogs?() }
    @objc private func showHelp() { onHelp?() }
    @objc private func showPermissions() { selectTab(SettingsPane.app.rawValue) }
}

/// A permission with a clear status symbol and a button only while it's missing.
private final class PermissionRow {
    let icon = SettingsStyle.symbol("circle", size: 16, color: .tertiaryLabelColor)
    let status = SettingsStyle.label("Allowed", size: 12, color: .secondaryLabelColor, wraps: false)
    let button = NSButton(title: "Allow…", target: nil, action: nil)
    let row: SettingsRow
    private let title: String

    init(title: String, note: String) {
        self.title = title
        button.controlSize = .small
        button.bezelColor = .controlAccentColor
        for view in [status, button] as [NSView] {
            view.setContentHuggingPriority(.required, for: .horizontal)
            view.setContentCompressionResistancePriority(.required, for: .horizontal)
        }
        let accessory = NSStackView(views: [status, button])
        accessory.spacing = 8
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 20).isActive = true
        row = SettingsRow(icon: icon, title: title, note: note, accessory: accessory)
    }

    func update(granted: Bool) {
        let name = granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill"
        icon.image = NSImage(systemSymbolName: name, accessibilityDescription: granted ? "Allowed" : "Not allowed")?
            .withSymbolConfiguration(.init(pointSize: 16, weight: .regular))
        icon.contentTintColor = granted ? .systemGreen : .systemOrange
        status.isHidden = !granted
        button.isHidden = granted
        button.setAccessibilityLabel("Allow \(title)")
        row.setAccessibilityLabel("\(title): \(granted ? "allowed" : "not allowed")")
    }
}
