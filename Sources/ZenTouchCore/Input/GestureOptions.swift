// SPDX-FileCopyrightText: 2026 Alexandru Ciobanu
// SPDX-License-Identifier: MIT

public enum GestureFeature: String, CaseIterable, Sendable {
    case clicks, scrolling, pinch, desktops, missionControl, appExpose
}

public struct GestureOptions: Equatable, Sendable {
    public var clicks: Bool
    public var scrolling: Bool
    public var pinch: Bool
    public var desktops: Bool
    public var missionControl: Bool
    public var appExpose: Bool
    /// Seconds a moving single finger waits for more fingers before it commits
    /// to a drag. Fingers rarely land together; this keeps a slightly late
    /// second finger from turning an intended scroll or pinch into a drag.
    public var fingerSettleDelay: Double
    public static let defaultFingerSettleDelay = 0.05
    public static let fingerSettleDelayRange = 0.0...0.25
    public var hasThreeFingerGesture: Bool { desktops || missionControl || appExpose }

    public init(
        clicks: Bool = true, scrolling: Bool = true, pinch: Bool = true,
        desktops: Bool = true, missionControl: Bool = true, appExpose: Bool = true,
        fingerSettleDelay: Double = GestureOptions.defaultFingerSettleDelay
    ) {
        self.clicks = clicks
        self.scrolling = scrolling
        self.pinch = pinch
        self.desktops = desktops
        self.missionControl = missionControl
        self.appExpose = appExpose
        self.fingerSettleDelay =
            fingerSettleDelay.isFinite
            ? min(
                max(fingerSettleDelay, Self.fingerSettleDelayRange.lowerBound), Self.fingerSettleDelayRange.upperBound)
            : Self.defaultFingerSettleDelay
    }

    public subscript(_ feature: GestureFeature) -> Bool {
        get {
            switch feature {
            case .clicks: return clicks
            case .scrolling: return scrolling
            case .pinch: return pinch
            case .desktops: return desktops
            case .missionControl: return missionControl
            case .appExpose: return appExpose
            }
        }
        set {
            switch feature {
            case .clicks: clicks = newValue
            case .scrolling: scrolling = newValue
            case .pinch: pinch = newValue
            case .desktops: desktops = newValue
            case .missionControl: missionControl = newValue
            case .appExpose: appExpose = newValue
            }
        }
    }
}
