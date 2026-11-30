//
//  CornerFollow.swift
//  Rooibos
//
//  How a screen corner follows the focused window: which corners a window is near, the radius that
//  lines the two curves up, and the spring that takes a corner there. Kept free of AppKit windows and
//  Accessibility so it can be tested.
//

import CoreGraphics
import Defaults
import Foundation

/// A window as the corners see it: its frame in AppKit coordinates (y up) and its corner radii.
struct FollowedWindow: Equatable {
    var id: UInt32
    var frame: CGRect
    var radii: CornerRadii
}

/// One radius per corner, as SkyLight reports them.
struct CornerRadii: Equatable {
    var topLeft: CGFloat
    var topRight: CGFloat
    var bottomLeft: CGFloat
    var bottomRight: CGFloat

    init(topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
    }

    init(all radius: CGFloat) {
        self.init(topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius)
    }

    subscript(corner: ScreenCorner) -> CGFloat {
        switch corner {
        case .topLeft: topLeft
        case .topRight: topRight
        case .bottomLeft: bottomLeft
        case .bottomRight: bottomRight
        }
    }

    /// macOS before 26 doesn't report radii; its windows are rounded about this much.
    static let fallback = CornerRadii(all: 10)
}

enum CornerFollow {
    /// How far a window's corner can sit from the screen's corner and still be followed, in points: a
    /// little more than the gap window shortcuts leave round windows (Settings → Windows → Gaps).
    static var reach: CGFloat {
        Defaults[.enablePadding] ? max(14, Defaults[.padding].window + 4) : 14
    }
    /// A window's frame may poke this far past the screen's edge and still count as touching it.
    static let overshoot: CGFloat = 2

    /// The radius a screen corner takes for a window near it, or nil when the window's corner isn't near.
    ///
    /// `area` is the rectangle whose corners are rounded: the screen, or the screen below the menu bar
    /// for corners drawn under it. A window right in the corner gets its own radius; one a gap away gets
    /// its radius plus the gap, so the two curves are concentric and the screen's never cuts into the window.
    static func radius(for corner: ScreenCorner, area: CGRect, window: CGRect, windowRadius: CGFloat,
                       reach: CGFloat = reach) -> CGFloat? {
        let dx: CGFloat, dy: CGFloat
        switch corner {
        case .bottomLeft: (dx, dy) = (window.minX - area.minX, window.minY - area.minY)
        case .bottomRight: (dx, dy) = (area.maxX - window.maxX, window.minY - area.minY)
        case .topLeft: (dx, dy) = (window.minX - area.minX, area.maxY - window.maxY)
        case .topRight: (dx, dy) = (area.maxX - window.maxX, area.maxY - window.maxY)
        }
        guard dx >= -overshoot, dy >= -overshoot, dx <= reach, dy <= reach else { return nil }
        return max(0, windowRadius) + max(0, min(dx, dy))
    }

    /// A corner's radius with no window near it. Top corners under the menu bar that follow windows rest
    /// square, flush with the screen's sides, so the screen looks as it normally does below a black bar, and
    /// round only to meet a window that reaches them; but when the bar slides away with no window there
    /// (`barSlides`), they go up with it and rest as the screen's own rounded corners. The rest keep the
    /// screen's radius.
    static func restingRadius(for corner: ScreenCorner, screenRadius: CGFloat, underMenuBar: Bool,
                              following: Bool, barSlides: Bool = false) -> CGFloat {
        let top = corner == .topLeft || corner == .topRight
        return top && underMenuBar && following && !barSlides ? 0 : screenRadius
    }

    /// Whether a window reaches any of the area's corners.
    static func reachesACorner(_ window: CGRect, area: CGRect) -> Bool {
        ScreenCorner.allCases.contains { radius(for: $0, area: area, window: window, windowRadius: 0) != nil }
    }

    /// Whether a window reaches either of the area's top corners.
    static func reachesATopCorner(_ window: CGRect, area: CGRect) -> Bool {
        [ScreenCorner.topLeft, .topRight].contains { radius(for: $0, area: area, window: window, windowRadius: 0) != nil }
    }

    /// Which of an app's other windows stands in for its focused one: when the focused window reaches no
    /// corner (a settings panel or dialog) and sits over another of the app's windows that does, the corners
    /// and menu bar keep to that one, so opening an app's settings doesn't morph them. nil: the focused one.
    static func standIn(for focused: CGRect, among others: [CGRect], area: CGRect) -> Int? {
        guard !reachesACorner(focused, area: area) else { return nil }
        let center = CGPoint(x: focused.midX, y: focused.midY)
        return others.indices
            .filter { reachesACorner(others[$0], area: area) && others[$0].contains(center) }
            .max { others[$0].width * others[$0].height < others[$1].width * others[$1].height }
    }

    /// Whether a window covers the whole screen (a full-screen app), which the corners leave alone.
    static func fillsScreen(_ window: CGRect, screen: CGRect) -> Bool {
        abs(window.minX - screen.minX) <= 1 && abs(window.minY - screen.minY) <= 1
            && abs(window.width - screen.width) <= 1 && abs(window.height - screen.height) <= 1
    }

    /// Converts a frame from Accessibility's coordinates (origin at the top left of the main display,
    /// y down) to AppKit's (origin at its bottom left, y up).
    static func appKitFrame(fromAccessibility frame: CGRect, mainDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: mainDisplayHeight - frame.maxY, width: frame.width, height: frame.height)
    }
}

/// A critically damped spring: it reaches its target without overshooting, and can be retargeted
/// mid-flight without a jump, since it keeps its velocity.
struct CornerSpring: Equatable {
    var value: CGFloat
    var velocity: CGFloat = 0
    var target: CGFloat

    init(_ value: CGFloat) {
        self.value = value
        target = value
    }

    var isSettled: Bool { abs(target - value) < 0.05 && abs(velocity) < 1 }

    /// Advances the spring by `dt` seconds. `response` is roughly how long it takes to get there.
    mutating func step(_ dt: CGFloat, response: CGFloat) {
        let omega = 2 * .pi / max(response, 0.01)
        // Small fixed substeps keep semi-implicit Euler stable for any frame time.
        var remaining = min(max(dt, 0), 0.1)
        while remaining > 0 {
            let h = min(remaining, 1.0 / 240)
            let acceleration = omega * omega * (target - value) - 2 * omega * velocity
            velocity += acceleration * h
            value += velocity * h
            remaining -= h
        }
        if isSettled {
            value = target
            velocity = 0
        }
    }

    /// Jumps straight to the target (Reduce motion, or the first layout).
    mutating func settle() {
        value = target
        velocity = 0
    }
}
