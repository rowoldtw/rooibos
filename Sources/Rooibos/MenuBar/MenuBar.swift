//
//  MenuBar.swift
//  Rooibos
//
//  A black bar behind the menu bar's items, so the notch disappears into it. While no window reaches the
//  screen's top corners it slides up into the screen's edge (MenuBarRetract).
//  The overlay approach (a click-through panel one level below the items, a level higher in a full-screen
//  Space) is Thaw's (https://github.com/thaw-app/Thaw, Thaw 3, MenuBarOverlayPanel),
//  Copyright (c) 2026 Toni Förster, GPL-3.0. See THIRD_PARTY.md.
//

import AppKit
import Combine

/// The click-through panel behind one screen's menu bar.
private final class MenuBarPanel: NSPanel {
    let screenID: CGDirectDisplayID
    private let fill = CAShapeLayer()
    /// The bar's rect in the panel, to redraw as it slides.
    var bar = CGRect.zero

    init(screen: NSScreen) {
        screenID = screen.cgDisplayID ?? 0
        super.init(contentRect: .zero, styleMask: [.borderless, .fullSizeContentView, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Rooibos Menu Bar"
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        animationBehavior = .none
        hidesOnDeactivate = false
        canHide = false
        isMovable = false
        ignoresMouseEvents = true
        isExcludedFromWindowsMenu = true
        // Without canJoinAllSpaces the panel would exist only on the Space it was made on.
        collectionBehavior = [.fullScreenNone, .ignoresCycle, .stationary, .canJoinAllSpaces]
        let view = NSView()
        view.wantsLayer = true
        fill.fillColor = NSColor.black.cgColor
        view.layer?.addSublayer(fill)
        contentView = view
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func redraw() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let progress = MenuBarRetract.shared.progress(of: screenID)
        let segments = MenuBarLayout.sliding(bar, progress: progress)
        fill.frame = contentView?.bounds ?? .zero
        fill.path = MenuBarLayout.path(for: segments)
        CATransaction.commit()
    }

    /// One level below the menu bar's items. A full-screen Space draws its bar at the main menu level.
    static func level(fullScreenSpace: Bool) -> NSWindow.Level {
        let key: CGWindowLevelKey = fullScreenSpace ? .mainMenuWindow : .statusWindow
        return NSWindow.Level(rawValue: Int(CGWindowLevelForKey(key)) - 1)
    }
}

/// Keeps one panel per screen in step with the displays and full-screen Spaces.
@MainActor
final class MenuBar {
    private var panels: [CGDirectDisplayID: MenuBarPanel] = [:]
    private var cancellables = Set<AnyCancellable>()
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pendingScreenChange: DispatchWorkItem?
    private var announced: [CGDirectDisplayID]?

    func start() {
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.activeSpaceDidChangeNotification) { $0.refresh() }
        observe(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification) { $0.screensChanged() }
        // Every frame the bar slides, in step with the top corners.
        MenuBarRetract.shared.observeFrames { [weak self] in self?.panels.values.forEach { $0.redraw() } }
            .store(in: &cancellables)
        MenuBarRetract.shared.$shrunk
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in MainActor.assumeIsolated { self?.announce() } }
            .store(in: &cancellables)
        observe(DistributedNotificationCenter.default(), MenuBarAnnouncement.ask) { $0.announce(always: true) }
        refresh()
    }

    func stop() {
        cancellables.removeAll()
        observers.forEach { center, token in center.removeObserver(token) }
        observers.removeAll()
        panels.values.forEach { $0.orderOut(nil) }
        panels.removeAll()
        announce()
    }

    /// Tells other apps which displays the bar is showing on (MenuBarAnnouncement), when that changes.
    private func announce(always: Bool = false) {
        let shrunk = MenuBarRetract.shared.shrunk
        let shown = panels.filter { $0.value.isVisible && !shrunk.contains($0.key) }.keys.sorted()
        guard always || shown != announced else { return }
        announced = shown
        MenuBarAnnouncement.post(shown: shown, at: MenuBarRetract.shared.changedAt, response: MenuBarRetract.duration)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (MenuBar) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        observers.append((center, token))
    }

    /// Display changes come in bursts; settle them before redrawing.
    private func screensChanged() {
        pendingScreenChange?.cancel()
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.refresh() } }
        pendingScreenChange = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    private func refresh() {
        let screens = NSScreen.screens.filter { $0.cgDisplayID != nil }
        let ids = Set(screens.compactMap(\.cgDisplayID))
        for (id, panel) in panels where !ids.contains(id) {
            panel.orderOut(nil)
            panels[id] = nil
        }
        for screen in screens {
            guard let id = screen.cgDisplayID else { continue }
            let panel = panels[id] ?? MenuBarPanel(screen: screen)
            panels[id] = panel
            show(panel, on: screen)
        }
        announce()
    }

    private func show(_ panel: MenuBarPanel, on screen: NSScreen) {
        // A full-screen app hides the menu bar until the pointer reaches the top; the bar stays out of it.
        let fullScreen = Self.isFullScreenSpace(on: screen)
        let barHeight = Self.menuBarHeight(of: screen)
        guard !fullScreen, barHeight > 0 else {
            panel.orderOut(nil)
            return
        }
        let frame = CGRect(x: screen.frame.minX, y: screen.frame.maxY - barHeight,
                           width: screen.frame.width, height: barHeight)
        panel.level = MenuBarPanel.level(fullScreenSpace: fullScreen)
        panel.setFrame(frame, display: false)
        panel.contentView?.frame = CGRect(origin: .zero, size: frame.size)
        panel.bar = CGRect(origin: .zero, size: frame.size)
        panel.redraw()
        panel.orderFrontRegardless()
    }

    /// The menu bar's height on a screen, or 0 when it's hidden (Automatically hide and show the menu bar).
    static func menuBarHeight(of screen: NSScreen) -> CGFloat {
        let reserved = screen.frame.maxY - screen.visibleFrame.maxY
        if reserved > 0 { return reserved }
        return screen.safeAreaInsets.top
    }

    /// Whether the Space showing on this screen is a full-screen app's.
    static func isFullScreenSpace(on screen: NSScreen) -> Bool {
        guard let uuid = screen.displayUUID else { return false }
        let space = CGSManagedDisplayGetCurrentSpace(_CGSDefaultConnection(), uuid as CFString)
        return space != 0 && CGSSpaceGetType(_CGSDefaultConnection(), space) == 4   // kCGSSpaceFullscreen
    }
}

// MARK: - Private WindowServer calls
//
// Undocumented; the same ones Thaw uses to tell a full-screen Space. `_CGSDefaultConnection` has the same
// Swift type as in CornersModule.swift: a symbol can have only one Swift signature per module.

@_silgen_name("_CGSDefaultConnection")
fileprivate func _CGSDefaultConnection() -> UInt

@_silgen_name("CGSManagedDisplayGetCurrentSpace")
fileprivate func CGSManagedDisplayGetCurrentSpace(_ cid: UInt, _ displayUUID: CFString) -> UInt64

@_silgen_name("CGSSpaceGetType")
fileprivate func CGSSpaceGetType(_ cid: UInt, _ space: UInt64) -> UInt32

/// Which displays the black bar is showing on, for other apps that draw at the top of the screen (the Muta
/// Obsidian plugin grows its notch window out of the bar's bottom edge while it's there). Posted as a
/// distributed notification whenever it changes, and again when an app asks.
enum MenuBarAnnouncement {
    static let name = Notification.Name("com.rowoldtw.rooibos.menuBar")
    static let ask = Notification.Name("com.rowoldtw.rooibos.menuBar.ask")

    /// The userInfo: `shown`, the display IDs (CGDirectDisplayID) where the bar is all there or sliding back;
    /// `at`, when it started sliding (CACurrentMediaTime(), the same clock in every app); `response`, its
    /// critically damped spring's response (s), so another app can slide in step.
    static func userInfo(shown: [CGDirectDisplayID], at: CFTimeInterval, response: Double) -> [String: Any] {
        ["shown": shown.map { NSNumber(value: $0) }, "at": NSNumber(value: at), "response": NSNumber(value: response)]
    }

    static func post(shown: [CGDirectDisplayID], at: CFTimeInterval, response: Double) {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil,
                                                                     userInfo: userInfo(shown: shown, at: at, response: response),
                                                                     deliverImmediately: true)
    }
}
