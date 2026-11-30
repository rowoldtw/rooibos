//
//  MenuBarRetract.swift
//  Rooibos
//
//  The black bar and the screen's top corners as one piece: while a window reaches the screen's top
//  corners, a black bar with rounded corners hanging under it; while none does, the whole piece slides up
//  into the screen's top edge, its corners ending as the screen's own, so the screen looks as it normally
//  does. Corners decides which screens' top corners a window reaches (it follows the focused window).
//
//  One clock drives the piece: a spring per display here, read every frame by the bar (MenuBar)
//  and the top corners (CornersOverlay), redrawn in one Core Animation transaction so they never come
//  apart.
//

import AppKit
import Combine
import Defaults

extension Defaults.Keys {
    static let menuBarSlidesAway = Key<Bool>("rooibos_menuBar_slidesAway", default: true)
}

@MainActor
final class MenuBarRetract: ObservableObject {
    static let shared = MenuBarRetract()

    /// Displays whose bar has slid (or is sliding) up into the screen's edge.
    @Published private(set) var shrunk: Set<CGDirectDisplayID> = []
    /// When `shrunk` last changed (CACurrentMediaTime()): when the bars started sliding.
    private(set) var changedAt: CFTimeInterval = 0
    /// Whether the bar slides at all (`applies`): the top corners under it then rest round, as the screen's.
    @Published private(set) var active = false

    /// How far each display's bar has slid, scaled up so the spring's settling tolerance (meant for points)
    /// is a small fraction of the way.
    private var springs: [CGDirectDisplayID: CornerSpring] = [:]
    private static let scale: CGFloat = 1000
    private var lastReaching: [CGDirectDisplayID: Bool]?
    private var listeners: [UUID: @MainActor () -> Void] = [:]
    private var displayLink: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    private init() {}

    /// The bar slides when Settings says so and Rooibos follows windows (which needs Accessibility).
    static var applies: Bool { applies(trusted: AXIsProcessTrusted()) }

    static func applies(trusted: Bool) -> Bool {
        trusted && Defaults[.menuBarSlidesAway] && Defaults[.cornersFollowWindows]
    }

    /// Settings changed: slide (or come back) for the window last seen.
    func settingsChanged() {
        update(reaching: lastReaching)
    }

    /// How long the bar takes to slide, roughly.
    static let duration: Double = 0.35

    /// How far a display's bar has slid up: 0, all there; 1, gone into the screen's edge.
    func progress(of display: CGDirectDisplayID) -> CGFloat {
        min(max((springs[display]?.value ?? 0) / Self.scale, 0), 1)
    }

    func progress(of screen: NSScreen) -> CGFloat {
        screen.cgDisplayID.map(progress(of:)) ?? 0
    }

    /// Calls `redraw` on every frame the bar moves, inside one transaction with everything else drawn then.
    func observeFrames(_ redraw: @escaping @MainActor () -> Void) -> AnyCancellable {
        let id = UUID()
        listeners[id] = redraw
        return AnyCancellable { [weak self] in
            MainActor.assumeIsolated { _ = self?.listeners.removeValue(forKey: id) }
        }
    }

    /// Where the followed window reaches the top corners, by display; nil when windows aren't followed.
    func update(reaching: [CGDirectDisplayID: Bool]?) {
        lastReaching = reaching
        let applies = Self.applies
        if active != applies { active = applies }
        let new: Set<CGDirectDisplayID> = applies ? Set((reaching ?? [:]).filter { !$0.value }.keys) : []
        let instant = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let displays = Set(NSScreen.screens.compactMap(\.cgDisplayID)).union(springs.keys)
        var changed = false
        for id in displays {
            let target = new.contains(id) ? Self.scale : 0
            var spring = springs[id] ?? CornerSpring(target)
            if springs[id] == nil || spring.target != target { changed = true }
            spring.target = target
            if instant { spring.settle() }
            springs[id] = spring
        }
        if springs.values.contains(where: { !$0.isSettled }) {
            startTicking()
        } else if changed {
            drawFrame()
        }

        if new != shrunk {
            changedAt = CACurrentMediaTime()
            shrunk = new
        }
    }

    /// Whether a window reaches either top corner of each screen, below its menu bar.
    static func reaching(_ window: FollowedWindow?) -> [CGDirectDisplayID: Bool] {
        var result: [CGDirectDisplayID: Bool] = [:]
        for screen in NSScreen.screens {
            guard let id = screen.cgDisplayID else { continue }
            var area = screen.frame
            area.size.height -= MenuBar.menuBarHeight(of: screen)
            result[id] = window.map { CornerFollow.reachesATopCorner($0.frame, area: area) } ?? false
        }
        return result
    }

    // MARK: The clock

    private func startTicking() {
        guard displayLink == nil, let screen = NSScreen.main ?? NSScreen.screens.first else {
            if displayLink == nil {
                for id in springs.keys { springs[id]?.settle() }
                drawFrame()
            }
            return
        }
        lastTick = 0
        let link = screen.displayLink(target: FrameTarget { [weak self] link in self?.tick(link) },
                                      selector: #selector(FrameTarget.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func tick(_ link: CADisplayLink) {
        let dt = lastTick == 0 ? 1.0 / 60 : link.timestamp - lastTick
        lastTick = link.timestamp
        for id in springs.keys { springs[id]?.step(CGFloat(dt), response: CGFloat(Self.duration)) }
        drawFrame()
        if springs.values.allSatisfy(\.isSettled) {
            displayLink?.invalidate()
            displayLink = nil
        }
    }

    /// The bar and the corners, in one transaction so they're on screen in the same frame.
    private func drawFrame() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        listeners.values.forEach { $0() }
        CATransaction.commit()
    }
}

/// CADisplayLink wants an Objective-C target; this one hands each frame to a closure.
private final class FrameTarget: NSObject {
    private let action: @MainActor (CADisplayLink) -> Void

    init(_ action: @escaping @MainActor (CADisplayLink) -> Void) {
        self.action = action
    }

    @objc func tick(_ link: CADisplayLink) {
        MainActor.assumeIsolated { action(link) }
    }
}
