//
//  Corners.swift
//  Rooibos
//
//  Rounds the screen's corners: the bottom ones to match the top, the top ones on displays without a
//  notch or just under the menu bar, each morphing to the focused window's radius when it's near.
//  Adapted from Fillet (https://github.com/QuantIntellect/fillet), MIT License,
//  Copyright (c) 2026 QuantIntellect. See THIRD_PARTY.md.
//
//  This file holds the windows that draw the corners; what drives them (displays, Spaces, the focused
//  window) is in CornersController.swift.
//

import AppKit
import Defaults
import SwiftUI

extension Defaults.Keys {
    static let cornersBottom = Key<Bool>("rooibos_corners_bottom", default: true)
    static let cornersTopPlacement = Key<CornersTopPlacement>("rooibos_corners_topPlacement", default: .underMenuBar)
    static let cornersFollowWindows = Key<Bool>("rooibos_corners_followWindows", default: true)
}

/// Where the top corners go.
enum CornersTopPlacement: String, CaseIterable, Identifiable, Defaults.Serializable {
    case off
    /// At the top of displays without a notch (a MacBook's own top corners are already round).
    case screenEdge
    /// Just under the menu bar, on every display: with a black menu bar, the screen looks like it starts there.
    case underMenuBar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "Off"
        case .screenEdge: "At the screen's edge"
        case .underMenuBar: "Under the menu bar"
        }
    }
}

enum CornerRadiusRange {
    static let points: ClosedRange<Double> = 4...60
}

/// The MacBook Pro's rounded top screen corners, matched by eye on a 16-inch MacBook Pro: 27 pt at the default
/// scaling (54 native pixels) with smoothing 0.57.
enum TopCorners {
    static let radiusInPixels: CGFloat = 54
    static let smoothing: CGFloat = 0.57
    static let defaultRadiusInPoints: CGFloat = 27

    /// The matching radius in points for a screen. On the built-in display it follows the scaling
    /// ("Looks like …") so the curve keeps its physical size; other displays get the default size in points.
    static func radius(on screen: NSScreen) -> CGFloat {
        guard let display = displayID(screen), CGDisplayIsBuiltin(display) != 0 else { return defaultRadiusInPoints }
        return radiusInPixels / nativePixelsPerPoint(screen)
    }

    static func displayID(_ screen: NSScreen) -> CGDirectDisplayID? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }

    /// Native panel pixels per point: 2 at the default scaling of a MacBook Pro, less at "More Space".
    static func nativePixelsPerPoint(_ screen: NSScreen) -> CGFloat {
        guard let display = displayID(screen), screen.frame.width > 0 else { return screen.backingScaleFactor }
        let options = [kCGDisplayShowDuplicateLowResolutionModes: kCFBooleanTrue] as CFDictionary
        let modes = (CGDisplayCopyAllDisplayModes(display, options) as? [CGDisplayMode]) ?? []
        let nativeFlag: UInt32 = 0x0200_0000   // kDisplayModeNativeFlag
        let native = modes.first { $0.ioFlags & nativeFlag != 0 }?.pixelWidth ?? modes.map(\.pixelWidth).max()
        guard let native, native > 0 else { return screen.backingScaleFactor }
        return CGFloat(native) / screen.frame.width
    }
}

/// A snapshot of the settings that affect the corners.
struct CornersConfig: Equatable {
    var enabled: Bool
    var matchTopCorners: Bool
    var radius: CGFloat
    var smoothing: CGFloat
    var bottomCorners: Bool
    var topPlacement: CornersTopPlacement
    var followWindows: Bool
    var borderColor: NSColor?
    var borderWidth: CGFloat

    /// Every corner rounded like the MacBook's top ones, with Settings choosing which corners and whether they
    /// follow the focused window. (Fillet's other options, its radius, smoothing and border, are kept in the
    /// drawing code but not offered.)
    static var current: CornersConfig {
        CornersConfig(
            enabled: true,
            matchTopCorners: true,
            radius: TopCorners.defaultRadiusInPoints,
            smoothing: TopCorners.smoothing,
            bottomCorners: Defaults[.cornersBottom],
            topPlacement: Defaults[.cornersTopPlacement],
            followWindows: Defaults[.cornersFollowWindows],
            borderColor: nil,
            borderWidth: 1
        )
    }

    /// The settings `current` reads.
    static let keys: [Defaults._AnyKey] = [.cornersBottom, .cornersTopPlacement, .cornersFollowWindows]

    /// The radius and smoothing to use on a given screen.
    func shape(on screen: NSScreen) -> (radius: CGFloat, smoothing: CGFloat) {
        matchTopCorners ? (TopCorners.radius(on: screen), TopCorners.smoothing) : (radius, smoothing)
    }
}

enum ScreenCorner: CaseIterable {
    case bottomLeft, bottomRight, topLeft, topRight

    var isTop: Bool { self == .topLeft || self == .topRight }
}

/// Draws one corner: the black mask, and the border line along its curve under it. Both are drawn for
/// the bottom-left corner and mirrored for the others.
final class CornerMaskView: NSView {
    let corner: ScreenCorner
    /// How far below the top of its window a top corner hangs: the menu bar's bottom edge as the bar slides
    /// up. Its window is tall enough for the whole way, so the corner moves without the window moving.
    var drop: CGFloat = 0
    private let side: CGFloat
    private let mirror = CALayer()
    private let line = CAShapeLayer()
    private let mask = CAShapeLayer()

    init(corner: ScreenCorner, size: CGFloat, scale: CGFloat) {
        self.corner = corner
        side = size
        super.init(frame: NSRect(x: 0, y: 0, width: size, height: size))
        layer = CALayer()
        wantsLayer = true
        autoresizingMask = [.width, .height]
        for sublayer in [mirror, line, mask] as [CALayer] {
            sublayer.contentsScale = scale
            sublayer.actions = ["path": NSNull(), "position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
        }
        line.fillColor = nil
        mask.fillColor = NSColor.black.cgColor
        mirror.addSublayer(line)
        mirror.addSublayer(mask)   // over the line, so only the half of it outside the mask shows
        layer?.addSublayer(mirror)
        let x: CGFloat = corner == .bottomRight || corner == .topRight ? -1 : 1
        let y: CGFloat = corner.isTop ? -1 : 1
        mirror.setAffineTransform(CGAffineTransform(scaleX: x, y: y))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
        super.layout()
        position()
    }

    /// The corner's square: at the bottom of its window, or `drop` below the top for a top corner.
    private func position() {
        mirror.bounds = CGRect(x: 0, y: 0, width: side, height: side)
        let y = corner.isTop ? bounds.height - drop - side / 2 : side / 2
        mirror.position = CGPoint(x: side / 2, y: y)
    }

    /// Filled with this instead of black: the corner the Muta plugin's preview is tucked into, in its accent.
    var tint: NSColor? {
        didSet {
            guard tint != oldValue else { return }
            let to = (tint ?? .black).cgColor
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CABasicAnimation(keyPath: "fillColor")
                fade.fromValue = mask.presentation()?.fillColor ?? mask.fillColor
                fade.toValue = to
                fade.duration = 0.25
                mask.add(fade, forKey: "fillColor")
            }
            mask.fillColor = to
        }
    }

    func draw(radius: CGFloat, smoothing: CGFloat, border: NSColor?, borderWidth: CGFloat) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // Here as well as in layout(), so a mirrored corner is right even before the view is laid out.
        position()
        mask.path = CornerShape.mask(radius: radius, smoothing: smoothing)
        line.isHidden = border == nil
        if let border {
            line.path = CornerShape.curve(radius: radius, smoothing: smoothing)
            line.strokeColor = border.cgColor
            line.lineWidth = borderWidth * 2
        }
        CATransaction.commit()
    }
}

/// Owns a private WindowServer space and the corner windows on every display.
///
/// The space is pinned above every normal Space with an absolute level, like Boring Notch's notch space
/// (`NotchSpaceManager`), so the corners stay put through Space switches and full-screen animations.
///
/// Each corner's radius is a spring: it eases to the focused window's radius when the window comes
/// near, and back when it leaves, or follows a window shortcut's glide frame by frame.
@MainActor
final class CornersOverlay {
    private final class Item {
        let window: NSWindow
        let view: CornerMaskView
        let screen: NSScreen
        let corner: ScreenCorner
        var spring: CornerSpring
        /// Where a glide started from, while one runs.
        var glideFrom: CGFloat?

        init(window: NSWindow, view: CornerMaskView, screen: NSScreen, corner: ScreenCorner, radius: CGFloat) {
            self.window = window
            self.view = view
            self.screen = screen
            self.corner = corner
            spring = CornerSpring(radius)
        }
    }

    /// A border line along one edge of a screen, under the corners.
    private struct Edge {
        enum Side { case bottom, top, left, right }
        let window: NSWindow
        let screen: NSScreen
        let side: Side
    }

    /// Above everything an app can put on screen, the screen saver and the lid fold included.
    nonisolated static let windowLevel = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
    /// How long a corner takes to ease to a new radius.
    static let response: CGFloat = 0.28
    /// The largest radius a corner window has room for: the screen's own, or a window's plus a gap.
    static let roomForRadius: CGFloat = 48

    /// The menu bar's height on a screen right now, or 0 while it's hidden (a full-screen app, or
    /// "Automatically hide and show the menu bar"). Set by the module; corners under the menu bar use it.
    var menuBarHeight: @MainActor (NSScreen) -> CGFloat = { $0.frame.maxY - $0.visibleFrame.maxY }
    /// How far the menu bar has slid up into the screen's edge, 0 to 1 (MenuBarRetract): the top corners
    /// under it go up with it. Set by the module.
    var barSlide: @MainActor (NSScreen) -> CGFloat = { _ in 0 }
    /// Whether the menu bar slides away when no window reaches the top: the top corners then rest round.
    var barSlides: @MainActor () -> Bool = { false }

    private let cid = _CGSDefaultConnection()
    private var space: CGSSpaceID = 0
    private var items: [Item] = []
    private var edges: [Edge] = []
    private var config: CornersConfig?
    private var layout = ""
    private var followed: FollowedWindow?
    private var displayLink: CADisplayLink?
    private var lastTick: CFTimeInterval = 0
    /// The corner the Muta plugin's preview is tucked into: drawn in the plugin's accent instead of black,
    /// rounder while the cursor's on it (peek).
    struct Tuck: Equatable {
        var display: CGDirectDisplayID
        var corner: ScreenCorner
        var color: NSColor
        var peek: Bool
    }
    private var tuck: Tuck?

    /// Draws the tucked corner (or, nil, every corner black again). Whether there's a corner there to
    /// draw it in: if not (that corner's turned off), the plugin draws its own.
    @discardableResult
    func tuck(_ new: Tuck?) -> Bool {
        tuck = new
        for item in items { item.view.tint = isTucked(item) ? new?.color : nil }
        retarget(animated: true)
        return items.contains(where: isTucked)
    }

    private func isTucked(_ item: Item) -> Bool {
        guard let tuck else { return false }
        return tuck.display == item.screen.cgDisplayID && tuck.corner == item.corner
    }

    /// Applies new settings with the least disruption: a shape change only eases the existing corners to
    /// it; the windows and space are rebuilt only when the displays or the chosen corners change.
    func apply(_ new: CornersConfig) {
        let old = config
        config = new
        guard new.enabled else {
            tearDown()
            return
        }
        if !new.followWindows { followed = nil }
        let newLayout = layoutKey(for: new)
        if newLayout != layout || items.isEmpty {
            rebuild(new, layout: newLayout)
        } else if new != old {
            place()
            retarget(animated: true)
        }
    }

    /// Called when displays change, the Space changes, or the menu bar shows or hides. The system also
    /// sends a display change when the menu bar hides for a full-screen app; when the layout is the same,
    /// the corners only move.
    func screensChanged() {
        guard let config, config.enabled else { return }
        let newLayout = layoutKey(for: config)
        if newLayout != layout || items.isEmpty {
            rebuild(config, layout: newLayout)
        } else {
            place()
            retarget(animated: true)
        }
    }

    /// After sleep, make sure the space is still shown and the windows are still in it.
    func reassert() {
        guard space != 0, !items.isEmpty else { return }
        CGSShowSpaces(cid, [NSNumber(value: space)] as NSArray)
        CGSAddWindowsToSpaces(cid, windowIDs(), [NSNumber(value: space)] as NSArray)
        edges.forEach { $0.window.orderFrontRegardless() }
        items.forEach { $0.window.orderFrontRegardless() }
    }

    func tearDown() {
        remove(space: space, windows: allWindows())
        stopTicking()
        space = 0
        items = []
        edges = []
        layout = ""
    }

    // MARK: Following windows

    /// The focused window changed, moved or resized (nil: none, or not following).
    func follow(_ window: FollowedWindow?) {
        guard config?.followWindows == true else { return }
        followed = window
        retarget(animated: true)
    }

    /// A window shortcut started gliding `window` to its frame: the corners it lands near ease there in
    /// step with it, driven by `glide(progress:)`.
    func beginGlide(to window: FollowedWindow) {
        guard config?.followWindows == true else { return }
        followed = window
        for item in items {
            item.glideFrom = item.spring.value
            item.spring.velocity = 0
            item.spring.target = target(for: item)
        }
    }

    /// The glide's eased progress, 0 to 1.
    func glide(progress: CGFloat) {
        var changed = false
        for item in items {
            guard let from = item.glideFrom else { continue }
            item.spring.value = from + (item.spring.target - from) * min(max(progress, 0), 1)
            changed = true
        }
        if changed { drawAll() }
    }

    /// The glide ended or was cut short; the next `follow` puts the corners right.
    func endGlide() {
        for item in items where item.glideFrom != nil {
            item.glideFrom = nil
            if !item.spring.isSettled { startTicking() }
        }
    }

    // MARK: The menu bar sliding

    /// The menu bar moved as it slides: the top corners under it hang from its bottom edge.
    func barMoved() {
        guard let config else { return }
        for item in items where item.corner.isTop {
            item.view.drop = drop(on: item.screen, for: config)
            item.view.needsLayout = true
        }
        drawAll()
        for edge in edges where edge.side == .top { edge.window.setFrame(frame(of: edge, config: config), display: false) }
    }

    /// Whether the bar slides changed, and with it where the top corners rest.
    func restingChanged() {
        retarget(animated: true)
    }

    /// How far below the screen's top edge its top corners hang right now.
    private func drop(on screen: NSScreen, for config: CornersConfig) -> CGFloat {
        MenuBarLayout.depth(of: topInset(on: screen, for: config) ?? 0, progress: barSlide(screen))
    }

    // MARK: - Layout

    private func corners(on screen: NSScreen, for config: CornersConfig) -> [ScreenCorner] {
        var corners: [ScreenCorner] = []
        if config.bottomCorners { corners += [.bottomLeft, .bottomRight] }
        if topInset(on: screen, for: config) != nil { corners += [.topLeft, .topRight] }
        return corners
    }

    /// How far below the screen's top edge its top corners sit, or nil to leave them out.
    private func topInset(on screen: NSScreen, for config: CornersConfig) -> CGFloat? {
        // Displays with a camera notch are physically rounded at the top already.
        let notch = screen.safeAreaInsets.top > 0
        switch config.topPlacement {
        case .off:
            return nil
        case .screenEdge:
            return notch ? nil : 0
        case .underMenuBar:
            let bar = menuBarHeight(screen)
            if bar > 0 { return bar }
            return notch ? nil : 0
        }
    }

    /// The rectangle whose corners are rounded on a screen: below the menu bar when the top corners are.
    private func area(of screen: NSScreen) -> CGRect {
        guard let config, let inset = topInset(on: screen, for: config) else { return screen.frame }
        var frame = screen.frame
        frame.size.height -= inset
        return frame
    }

    private func layoutKey(for config: CornersConfig) -> String {
        let screens = NSScreen.screens.map { screen in
            "\(screen.frame)@\(screen.backingScaleFactor)c\(corners(on: screen, for: config).count)"
        }
        return screens.joined(separator: "|") + "|b\(config.bottomCorners)l\(config.borderColor != nil)"
    }

    nonisolated static func frame(for corner: ScreenCorner, in area: NSRect, side: CGFloat) -> NSRect {
        switch corner {
        case .bottomLeft: return NSRect(x: area.minX, y: area.minY, width: side, height: side)
        case .bottomRight: return NSRect(x: area.maxX - side, y: area.minY, width: side, height: side)
        case .topLeft: return NSRect(x: area.minX, y: area.maxY - side, width: side, height: side)
        case .topRight: return NSRect(x: area.maxX - side, y: area.maxY - side, width: side, height: side)
        }
    }

    private func side(on screen: NSScreen) -> CGFloat {
        guard let config else { return 0 }
        let shape = config.shape(on: screen)
        return ceil(CornerShape.extent(radius: max(shape.radius, Self.roomForRadius), smoothing: shape.smoothing))
    }

    /// Builds the new space and windows before removing the old ones, so there is never a gap.
    private func rebuild(_ config: CornersConfig, layout newLayout: String) {
        // The display link belongs to an old corner's view; the new corners start their own.
        stopTicking()
        let oldSpace = space, oldWindows = allWindows()
        space = 0
        items = []
        edges = []
        layout = newLayout

        let placements = NSScreen.screens.flatMap { screen in corners(on: screen, for: config).map { ($0, screen) } }
        if !placements.isEmpty {
            space = CGSSpaceCreate(cid, 1, nil)
            if space != 0 {
                CGSSpaceSetAbsoluteLevel(cid, space, 2_147_483_647)
                CGSShowSpaces(cid, [NSNumber(value: space)] as NSArray)
            } else {
                NSLog("Rooibos corners: could not create a space; falling back to ordinary all-Spaces windows")
            }
            // Edges first, so the corners are ordered above them.
            if config.borderColor != nil {
                for screen in NSScreen.screens {
                    let shown = corners(on: screen, for: config)
                    var sides: [Edge.Side] = [.left, .right]
                    if config.bottomCorners { sides.append(.bottom) }
                    if shown.contains(.topLeft) { sides.append(.top) }
                    edges += sides.map { Edge(window: makeWindow(title: "Rooibos Edge"), screen: screen, side: $0) }
                }
            }
            items = placements.map { corner, screen in
                let side = side(on: screen)
                let window = makeWindow(title: "Rooibos Corner")
                let view = CornerMaskView(corner: corner, size: side, scale: screen.backingScaleFactor)
                window.contentView = view
                return Item(window: window, view: view, screen: screen, corner: corner, radius: config.shape(on: screen).radius)
            }
            place()
            retarget(animated: false)
            for item in items { item.view.tint = isTucked(item) ? tuck?.color : nil }
            allWindows().forEach { $0.orderFrontRegardless() }
            if space != 0 { CGSAddWindowsToSpaces(cid, windowIDs(), [NSNumber(value: space)] as NSArray) }
        }

        remove(space: oldSpace, windows: oldWindows)
    }

    /// Moves every window to its place: the corners into their corners, the edges along their edges.
    private func place() {
        guard let config else { return }
        for item in items {
            var frame = Self.frame(for: item.corner, in: area(of: item.screen), side: side(on: item.screen))
            // A top corner under the menu bar has room up to the screen's edge, to go up as the bar slides.
            if item.corner.isTop, let inset = topInset(on: item.screen, for: config) {
                frame.size.height += inset
                item.view.drop = drop(on: item.screen, for: config)
            }
            if item.window.frame != frame { item.window.setFrame(frame, display: false) }
        }
        for edge in edges {
            let frame = frame(of: edge, config: config)
            if edge.window.frame != frame { edge.window.setFrame(frame, display: false) }
            edge.window.backgroundColor = config.borderColor ?? .clear
        }
    }

    private func frame(of edge: Edge, config: CornersConfig) -> NSRect {
        let area = area(of: edge.screen), width = config.borderWidth
        return switch edge.side {
        case .bottom: NSRect(x: area.minX, y: area.minY, width: area.width, height: width)
        case .top: NSRect(x: area.minX, y: edge.screen.frame.maxY - drop(on: edge.screen, for: config) - width,
                          width: area.width, height: width)
        case .left: NSRect(x: area.minX, y: area.minY, width: width, height: area.height)
        case .right: NSRect(x: area.maxX - width, y: area.minY, width: width, height: area.height)
        }
    }

    // MARK: - Radii

    /// What a corner's radius should be now: the focused window's when it's near, else its resting radius.
    /// How much rounder the tucked corner gets under the cursor.
    static let peekScale: CGFloat = 1.7

    private func target(for item: Item) -> CGFloat {
        guard let config else { return 0 }
        let base = CornerFollow.restingRadius(for: item.corner, screenRadius: config.shape(on: item.screen).radius,
                                              underMenuBar: (topInset(on: item.screen, for: config) ?? 0) > 0,
                                              following: config.followWindows, barSlides: barSlides())
        // The tucked corner rests at the screen's own radius, and rounds out under the cursor.
        if isTucked(item), let tuck {
            let resting = config.shape(on: item.screen).radius
            return tuck.peek ? min(resting * Self.peekScale, Self.roomForRadius) : resting
        }
        guard config.followWindows, let window = followed,
              !CornerFollow.fillsScreen(window.frame, screen: item.screen.frame),
              let radius = CornerFollow.radius(for: item.corner, area: area(of: item.screen), window: window.frame,
                                               windowRadius: window.radii[item.corner])
        else { return base }
        return min(radius, Self.roomForRadius)
    }

    private func retarget(animated: Bool) {
        let instant = !animated || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        for item in items where item.glideFrom == nil {
            item.spring.target = target(for: item)
            if instant { item.spring.settle() }
        }
        drawAll()
        if items.contains(where: { !$0.spring.isSettled }) { startTicking() }
    }

    private func drawAll() {
        guard let config else { return }
        for item in items {
            item.view.draw(radius: item.spring.value, smoothing: config.shape(on: item.screen).smoothing,
                           border: config.borderColor, borderWidth: config.borderWidth)
        }
    }

    private func startTicking() {
        guard displayLink == nil, let view = items.first?.view else { return }
        let link = view.displayLink(target: DisplayLinkTarget { [weak self] link in self?.tick(link) },
                                    selector: #selector(DisplayLinkTarget.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTick = 0
    }

    private func stopTicking() {
        displayLink?.invalidate()
        displayLink = nil
    }

    private func tick(_ link: CADisplayLink) {
        let dt = lastTick == 0 ? link.duration : link.timestamp - lastTick
        lastTick = link.timestamp
        var moving = false
        for item in items where item.glideFrom == nil && !item.spring.isSettled {
            item.spring.step(CGFloat(dt), response: Self.response)
            moving = moving || !item.spring.isSettled
        }
        drawAll()
        if !moving && !items.contains(where: { $0.glideFrom != nil }) { stopTicking() }
    }

    // MARK: - Windows

    private func makeWindow(title: String) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1, height: 1), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.animationBehavior = .none
        window.level = Self.windowLevel
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        window.title = title
        return window
    }

    private func allWindows() -> [NSWindow] {
        edges.map(\.window) + items.map(\.window)
    }

    private func remove(space: CGSSpaceID, windows: [NSWindow]) {
        if space != 0 {
            if !windows.isEmpty {
                CGSRemoveWindowsFromSpaces(cid, windows.map { NSNumber(value: $0.windowNumber) } as NSArray,
                                           [NSNumber(value: space)] as NSArray)
            }
            CGSHideSpaces(cid, [NSNumber(value: space)] as NSArray)
            CGSSpaceDestroy(cid, space)
        }
        windows.forEach { $0.orderOut(nil) }
    }

    private func windowIDs() -> NSArray {
        allWindows().map { NSNumber(value: $0.windowNumber) } as NSArray
    }
}

/// CADisplayLink wants an Objective-C target; this one hands each frame to a closure.
private final class DisplayLinkTarget: NSObject {
    private let action: @MainActor (CADisplayLink) -> Void

    init(_ action: @escaping @MainActor (CADisplayLink) -> Void) {
        self.action = action
    }

    @objc func tick(_ link: CADisplayLink) {
        MainActor.assumeIsolated { action(link) }
    }
}

// MARK: - Private WindowServer calls
//
// Undocumented CoreGraphics / SkyLight calls, the same ones Boring Notch's `CGSSpace.swift` wraps for its notch.
// They could change in a future macOS release.

// The same Swift types as CGSSpace.swift declares: a symbol can have only one Swift signature per module.
fileprivate typealias CGSConnectionID = UInt
fileprivate typealias CGSSpaceID = UInt64

@_silgen_name("_CGSDefaultConnection")
fileprivate func _CGSDefaultConnection() -> CGSConnectionID

@_silgen_name("CGSSpaceCreate")
fileprivate func CGSSpaceCreate(_ cid: CGSConnectionID, _ flag: Int, _ options: NSDictionary?) -> CGSSpaceID

@_silgen_name("CGSSpaceDestroy")
fileprivate func CGSSpaceDestroy(_ cid: CGSConnectionID, _ space: CGSSpaceID)

@_silgen_name("CGSSpaceSetAbsoluteLevel")
fileprivate func CGSSpaceSetAbsoluteLevel(_ cid: CGSConnectionID, _ space: CGSSpaceID, _ level: Int)

@_silgen_name("CGSAddWindowsToSpaces")
fileprivate func CGSAddWindowsToSpaces(_ cid: CGSConnectionID, _ windows: NSArray, _ spaces: NSArray)

@_silgen_name("CGSRemoveWindowsFromSpaces")
fileprivate func CGSRemoveWindowsFromSpaces(_ cid: CGSConnectionID, _ windows: NSArray, _ spaces: NSArray)

@_silgen_name("CGSShowSpaces")
fileprivate func CGSShowSpaces(_ cid: CGSConnectionID, _ spaces: NSArray)

@_silgen_name("CGSHideSpaces")
fileprivate func CGSHideSpaces(_ cid: CGSConnectionID, _ spaces: NSArray)
