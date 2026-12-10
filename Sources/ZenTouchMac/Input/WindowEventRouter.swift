// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

import AppKit
import ZenTouchCore

/// WindowServer coordinates use the top-left of the primary display as origin.
public struct InputWindow: Equatable {
    public let id: CGWindowID
    public let pid: pid_t
    public let bounds: CGRect
    /// The WindowServer level. App windows sit at 0; the Dock, menu bar, status
    /// items and open menus sit at or above `systemLevel`.
    public let layer: Int
    public static let systemLevel = Int(CGWindowLevelForKey(.dockWindow))
    public init(id: CGWindowID, pid: pid_t, bounds: CGRect, layer: Int = 0) {
        self.id = id
        self.pid = pid
        self.bounds = bounds
        self.layer = layer
    }
    /// System UI ignores events posted to its process, so it needs a real click.
    public var isSystemUI: Bool { layer >= Self.systemLevel }
    public var isValid: Bool {
        id != 0 && pid > 0 && bounds.origin.x.isFinite && bounds.origin.y.isFinite
            && bounds.width.isFinite && bounds.height.isFinite && bounds.maxX.isFinite && bounds.maxY.isFinite
            && bounds.width > 0 && bounds.height > 0
    }
    public func localPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x - bounds.minX, y: bounds.maxY - point.y)
    }
}

public protocol PointerEventRouting: AnyObject {
    func post(_ event: CGEvent)
}

/// Injected dependencies keep automated checks from sending input to real apps.
public struct WindowRoutingEnvironment {
    public var windows: (CGPoint) -> [InputWindow]
    public var lookup: (InputWindow) -> InputWindow?
    public var activate: (InputWindow) -> Bool
    public var makeEvent: (CGEvent, InputWindow) -> CGEvent?
    public var deliver: (CGEvent, pid_t) -> Void
    public var afterActivation: (@escaping () -> Void) -> Void
    /// Posts a real, pointer-moving event for presses on system UI. The default
    /// does nothing, so automated checks never send input.
    public var postSystem: (CGEvent) -> Void
    public var pointerLocation: () -> CGPoint?
    public var restorePointer: (CGPoint) -> Void
    public var afterSystemClick: (@escaping () -> Void) -> Void
    public init(
        windows: @escaping (CGPoint) -> [InputWindow], lookup: @escaping (InputWindow) -> InputWindow?,
        activate: @escaping (InputWindow) -> Bool,
        makeEvent: @escaping (CGEvent, InputWindow) -> CGEvent?,
        deliver: @escaping (CGEvent, pid_t) -> Void,
        afterActivation: @escaping (@escaping () -> Void) -> Void,
        postSystem: @escaping (CGEvent) -> Void = { _ in },
        pointerLocation: @escaping () -> CGPoint? = { nil },
        restorePointer: @escaping (CGPoint) -> Void = { _ in },
        afterSystemClick: @escaping (@escaping () -> Void) -> Void = { $0() }
    ) {
        self.windows = windows
        self.lookup = lookup
        self.activate = activate
        self.makeEvent = makeEvent
        self.deliver = deliver
        self.afterActivation = afterActivation
        self.postSystem = postSystem
        self.pointerLocation = pointerLocation
        self.restorePointer = restorePointer
        self.afterSystemClick = afterSystemClick
    }
}

/// Experimental window-directed input. App windows get events posted to their
/// process, leaving the pointer where it is. Presses on the menu bar, menus,
/// the Dock, status items or the desktop need a real click instead: the
/// pointer jumps there for the press and returns once it ends.
public final class WindowEventRouter: PointerEventRouting {
    private let environment: WindowRoutingEnvironment
    private var mouseHeld = false
    private var mouseWindow: InputWindow?
    private var heldClickCount: Int64 = 1
    private var routedClickCount: Int64 = 0
    private var scrollWindow: InputWindow?
    private var pinchWindow: InputWindow?
    private var lastClickWindow: InputWindow?
    private var awaitingActivation = false
    private var pending: [(CGEvent, InputWindow)] = []
    private var lastDrop: String?
    private var systemPress = false
    private var savedPointer: CGPoint?

    public convenience init() {
        let factory = WindowEventFactory()
        self.init(
            environment: WindowRoutingEnvironment(
                windows: WindowDiscovery.visible,
                lookup: WindowDiscovery.lookup,
                activate: WindowDiscovery.activate,
                makeEvent: factory.make,
                deliver: { $0.postToPid($1) },
                afterActivation: { work in DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: work) },
                postSystem: { $0.post(tap: .cghidEventTap) },
                pointerLocation: { CGEvent(source: nil)?.location },
                restorePointer: { point in
                    CGWarpMouseCursorPosition(point)
                    CGAssociateMouseAndMouseCursorPosition(1)
                },
                // Let WindowServer handle the release before the pointer returns.
                afterSystemClick: { work in DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work) }
            ))
    }
    public init(environment: WindowRoutingEnvironment) { self.environment = environment }

    public func post(_ event: CGEvent) {
        precondition(Thread.isMainThread)
        guard let event = event.copy() else { return }
        if postSystemPress(event) { return }
        let target: InputWindow?
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            guard !mouseHeld else {
                drop("duplicateDown")
                return
            }
            mouseHeld = true
            mouseWindow = hit(event.location)
            target = mouseWindow
            if event.type == .rightMouseDown { lastClickWindow = nil }
            if event.type == .leftMouseDown {
                if event.getIntegerValueField(.mouseEventClickState) <= 1 || !same(lastClickWindow, target) {
                    routedClickCount = 1
                } else {
                    routedClickCount = min(routedClickCount + 1, 3)
                }
                event.setIntegerValueField(.mouseEventClickState, value: routedClickCount)
            }
            heldClickCount = event.getIntegerValueField(.mouseEventClickState)
        case .leftMouseDragged, .rightMouseDragged:
            lastClickWindow = nil
            target = mouseHeld ? refreshed(mouseWindow) : nil
        case .leftMouseUp, .rightMouseUp:
            target = mouseHeld ? refreshed(mouseWindow) : nil
            event.setIntegerValueField(.mouseEventClickState, value: heldClickCount)
            if event.type == .leftMouseUp { lastClickWindow = target }
            mouseHeld = false
            mouseWindow = nil
        case .mouseMoved:
            target = mouseHeld ? refreshed(mouseWindow) : hit(event.location)
        case .scrollWheel:
            let phase = event.getIntegerValueField(.scrollWheelEventScrollPhase)
            if phase == GesturePhase.began.rawValue { scrollWindow = hit(event.location) }
            target = refreshed(scrollWindow)
            if phase == GesturePhase.ended.rawValue || phase == GesturePhase.cancelled.rawValue {
                scrollWindow = nil
            }
        default:
            // System swipes bypass this router. Only the opt-in pinch ABI is accepted.
            guard event.type.rawValue == 29, let field = CGEventField(rawValue: 132) else {
                drop("unsupportedEvent")
                return
            }
            let phase = event.getIntegerValueField(field)
            if phase == GesturePhase.began.rawValue { pinchWindow = hit(event.location) }
            target = refreshed(pinchWindow)
            if phase == GesturePhase.ended.rawValue || phase == GesturePhase.cancelled.rawValue {
                pinchWindow = nil
            }
        }
        guard let target else {
            drop("noWindow")
            return
        }
        lastDrop = nil
        pending.append((event, target))
        drain()
    }

    /// Handles a press, and its drags and release, that lands on system UI or
    /// on no window. Returns false for anything this path doesn't own.
    private func postSystemPress(_ event: CGEvent) -> Bool {
        switch event.type {
        case .leftMouseDown, .rightMouseDown:
            guard !mouseHeld else { return false }
            if let target = hit(event.location, includingSystem: true), !target.isSystemUI { return false }
            mouseHeld = true
            systemPress = true
            lastClickWindow = nil
            if savedPointer == nil { savedPointer = environment.pointerLocation() }
        case .leftMouseDragged, .rightMouseDragged:
            guard systemPress else { return false }
        case .leftMouseUp, .rightMouseUp:
            guard systemPress else { return false }
            mouseHeld = false
            systemPress = false
        default:
            return false
        }
        lastDrop = nil
        environment.postSystem(event)
        diagnostics.record(
            "input.system.post", ["type": event.type.rawValue, "x": event.location.x, "y": event.location.y])
        if event.type == .leftMouseUp || event.type == .rightMouseUp {
            environment.afterSystemClick { [weak self] in
                // A new press may already be under way; it restores when it ends.
                guard let self, !self.systemPress, let point = self.savedPointer else { return }
                self.savedPointer = nil
                self.environment.restorePointer(point)
            }
        }
        return true
    }

    private func same(_ a: InputWindow?, _ b: InputWindow?) -> Bool {
        guard let a, let b else { return false }
        return a.id == b.id && a.pid == b.pid
    }
    private func hit(_ point: CGPoint, includingSystem: Bool = false) -> InputWindow? {
        guard point.x.isFinite && point.y.isFinite else { return nil }
        let window = environment.windows(point).first { $0.isValid && $0.bounds.contains(point) }
        return includingSystem || window?.isSystemUI != true ? window : nil
    }
    private func refreshed(_ window: InputWindow?) -> InputWindow? {
        guard let window, let current = environment.lookup(window), current.isValid,
            same(current, window)
        else { return nil }
        return current
    }
    private func deliver(_ event: CGEvent, _ window: InputWindow) {
        guard let current = refreshed(window), let routed = environment.makeEvent(event, current) else {
            drop("windowUnavailable")
            return
        }
        environment.deliver(routed, current.pid)
        diagnostics.record(
            "input.window.post",
            [
                "type": routed.type.rawValue, "window": current.id, "pid": current.pid,
                "x": routed.location.x, "y": routed.location.y,
            ])
    }
    private func drain() {
        guard !awaitingActivation else { return }
        while let (event, target) = pending.first {
            guard let current = refreshed(target) else {
                pending.removeFirst()
                drop("windowUnavailable")
                continue
            }
            if event.type == .leftMouseDown || event.type == .rightMouseDown, environment.activate(current) {
                awaitingActivation = true
                environment.afterActivation { [weak self] in self?.finishActivation() }
                return
            }
            pending.removeFirst()
            deliver(event, current)
        }
    }
    private func finishActivation() {
        awaitingActivation = false
        if !pending.isEmpty {
            let (event, target) = pending.removeFirst()
            deliver(event, target)
        }
        drain()
    }
    private func drop(_ reason: String) {
        guard lastDrop != reason else { return }
        lastDrop = reason
        diagnostics.record("input.window.drop", ["reason": reason])
    }
}
