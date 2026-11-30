//
//  WindowGlide.swift
//  Rooibos
//
//  How fast windows glide, and a hook into each glide for things that move with it: the corners ease
//  to a window's radius frame by frame as it lands. Loop's WindowTransformAnimation calls in here.
//

import CoreGraphics
import Defaults

/// How long a window shortcut takes to glide a window into place.
enum WindowGlideSpeed: String, CaseIterable, Identifiable, Defaults.Serializable {
    case quick, smooth, relaxed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quick: "Quick"
        case .smooth: "Smooth"
        case .relaxed: "Relaxed"
        }
    }

    var duration: Double {
        switch self {
        case .quick: 0.2
        case .smooth: 0.28
        case .relaxed: 0.38
        }
    }
}

extension Defaults.Keys {
    static let windowGlideSpeed = Key<WindowGlideSpeed>("rooibos_windows_glideSpeed", default: .smooth)
}

/// Something that moves in step with window glides.
@MainActor
protocol WindowGlideObserver: AnyObject {
    /// A glide started taking a window to `target`, in Accessibility's coordinates (y down).
    func glideBegan(window: CGWindowID, target: CGRect)
    /// The glide's eased progress, 0 to 1, once per frame.
    func glideProgressed(window: CGWindowID, progress: CGFloat)
    /// The glide finished, or was cut short by another.
    func glideEnded(window: CGWindowID)
}

@MainActor
enum WindowGlide {
    static weak var observer: WindowGlideObserver?
}
