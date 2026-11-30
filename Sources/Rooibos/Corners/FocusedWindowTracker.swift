//
//  FocusedWindowTracker.swift
//  Rooibos
//
//  Follows the frontmost app's focused window with Accessibility: where it is and how round its corners
//  are, each time it moves, resizes, or focus moves to another window or app. A settings panel or dialog
//  over another of the app's windows that reaches the screen's corners reports that window instead
//  (CornerFollow.standIn). Needs Accessibility access, like window shortcuts; without it, it reports nothing.
//

import AppKit

@MainActor
final class FocusedWindowTracker {
    /// The focused window after each change, or nil when there's none to follow.
    var onChange: ((FollowedWindow?) -> Void)?
    /// While a window shortcut glides this window, its own reports are left out: the glide drives the corners.
    var gliding: CGWindowID?

    private var observer: AXObserver?
    private var app: AXUIElement?
    private var pid: pid_t = 0
    private var window: AXUIElement?
    private var windowID: CGWindowID = 0
    private var radii: [CGWindowID: CornerRadii] = [:]
    private var workspaceObservers: [NSObjectProtocol] = []
    private var last: FollowedWindow?
    /// Whether anything has been reported yet: the first report goes out even when it's nil.
    private var reported = false
    /// The app's other windows when focus last changed, for `standIn` to choose from as the focused one moves.
    private var others: [(id: CGWindowID, frame: CGRect)] = []
    private(set) var running = false

    private static let appNotifications = [kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification]
    private static let windowNotifications = [kAXMovedNotification, kAXResizedNotification,
                                              kAXWindowMiniaturizedNotification, kAXUIElementDestroyedNotification]

    func start() {
        guard !running else { return }
        running = true
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            workspaceObservers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.attachToFrontmostApp() }
            })
        }
        attachToFrontmostApp()
    }

    func stop() {
        guard running else { return }
        running = false
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        workspaceObservers.removeAll()
        detach()
        radii.removeAll()
        last = nil
        reported = false
        others = []
    }

    /// Reads the focused window again and reports it, even if nothing seems to have changed.
    func refresh() {
        last = nil
        report()
    }

    /// The window's radii, looked up once per window: SkyLight on macOS 26 and later.
    func radii(of id: CGWindowID) -> CornerRadii {
        if let known = radii[id] { return known }
        var found = CornerRadii.fallback
        if #available(macOS 26, *), let r = SkyLightToolBelt.getCornerRadii(windowID: id) {
            found = CornerRadii(topLeft: r.topLeading, topRight: r.topTrailing,
                                bottomLeft: r.bottomLeading, bottomRight: r.bottomTrailing)
        }
        radii[id] = found
        return found
    }

    // MARK: - Private

    private func attachToFrontmostApp() {
        guard running else { return }
        // Accessibility can't read Rooibos's own windows: while Rooibos is in front (its Settings), keep to the
        // window before it, so opening Settings over a maximized app changes nothing.
        // (Also when it starts with Settings in front: it reports once another app is.)
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            return
        }
        guard AXIsProcessTrusted(), let frontmost = NSWorkspace.shared.frontmostApplication,
              frontmost.processIdentifier > 0,
              frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else {
            detach()
            publish(nil)
            return
        }
        if frontmost.processIdentifier != pid || observer == nil {
            detach()
            attach(pid: frontmost.processIdentifier)
        }
        focusedWindowChanged()
    }

    private func attach(pid: pid_t) {
        var created: AXObserver?
        guard AXObserverCreate(pid, focusedWindowTrackerCallback, &created) == .success, let created else { return }
        let app = AXUIElementCreateApplication(pid)
        // A hung app mustn't hold up the main thread (and the bar and corners with it).
        AXUIElementSetMessagingTimeout(app, Self.messagingTimeout)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        for name in Self.appNotifications {
            AXObserverAddNotification(created, app, name as CFString, refcon)
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(created), .commonModes)
        observer = created
        self.app = app
        self.pid = pid
    }

    private func detach() {
        if let observer {
            unwatchWindow()
            if let app {
                for name in Self.appNotifications { AXObserverRemoveNotification(observer, app, name as CFString) }
            }
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        }
        observer = nil
        app = nil
        pid = 0
    }

    private func unwatchWindow() {
        if let observer, let window {
            for name in Self.windowNotifications { AXObserverRemoveNotification(observer, window, name as CFString) }
        }
        window = nil
        windowID = 0
    }

    fileprivate func handle(_ notification: String, element: AXUIElement) {
        switch notification {
        case kAXFocusedWindowChangedNotification, kAXMainWindowChangedNotification,
             kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification:
            focusedWindowChanged()
        case kAXResizedNotification:
            radii[windowID] = nil   // a window's corners can change with its size (full screen, tiling)
            scheduleReport()
        default:
            scheduleReport()
        }
    }

    /// A window being dragged or resized sends a move for every step, and reading its frame asks its app
    /// (on the main thread, which also runs the bar's spring): at most one read per frame, so the bar
    /// keeps moving smoothly while a window does.
    private var reportPending = false
    private static let reportInterval: TimeInterval = 1.0 / 60

    private func scheduleReport() {
        guard !reportPending else { return }
        reportPending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.reportInterval) { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.reportPending = false
                if self.running { self.report() }
            }
        }
    }

    /// An app that's slow to answer Accessibility (busy, or hung) can't hold up the bar for long: past this,
    /// the read gives up and the window is read again on its next move.
    private static let messagingTimeout: Float = 0.1

    private func focusedWindowChanged() {
        guard let app, let observer else { return publish(nil) }
        var value: CFTypeRef?
        let focused: AXUIElement? = AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success
            ? (value as! AXUIElement?) : nil
        if let focused, let window, CFEqual(focused, window) {
            return report()
        }
        unwatchWindow()
        if let focused {
            var id: CGWindowID = 0
            if AXUIElementGetWindow(focused, &id) == .success {
                AXUIElementSetMessagingTimeout(focused, Self.messagingTimeout)
                window = focused
                windowID = id
                let refcon = Unmanaged.passUnretained(self).toOpaque()
                for name in Self.windowNotifications {
                    AXObserverAddNotification(observer, focused, name as CFString, refcon)
                }
            }
        }
        others = otherWindows()
        report()
    }

    private func report() {
        if let gliding, gliding == windowID { return }
        readFailed = false
        let window = currentWindow()
        // An app too busy to answer in time (readFailed) isn't a window gone: it stays as it was.
        if readFailed { return }
        publish(window)
    }

    /// Whether the last frame read timed out or failed, rather than finding the window minimized or full screen.
    private var readFailed = false

    private func currentWindow() -> FollowedWindow? {
        guard let window, windowID != 0, let frame = frame(of: window) else { return nil }
        if let standIn = standIn(for: frame) { return standIn }
        return FollowedWindow(id: windowID, frame: frame, radii: radii(of: windowID))
    }

    /// A window's frame in AppKit coordinates, or nil when it's minimized or full screen.
    private func frame(of window: AXUIElement) -> CGRect? {
        if let minimized: Bool = attribute(window, kAXMinimizedAttribute), minimized { return nil }
        // A full-screen window on a notched display stops below the notch, so it doesn't look like it
        // fills the screen; ask instead, and leave the corners alone.
        if let fullScreen: Bool = attribute(window, "AXFullScreen"), fullScreen { return nil }
        guard let position: CGPoint = point(window, kAXPositionAttribute),
              let size: CGSize = size(window, kAXSizeAttribute)
        else {
            readFailed = true
            return nil
        }
        guard let mainHeight = NSScreen.screens.first?.frame.maxY else { return nil }
        return CornerFollow.appKitFrame(fromAccessibility: CGRect(origin: position, size: size), mainDisplayHeight: mainHeight)
    }

    /// The app's other windows, read once when focus changes rather than on every move.
    private func otherWindows() -> [(id: CGWindowID, frame: CGRect)] {
        guard let app, let windows: [AXUIElement] = attribute(app, kAXWindowsAttribute) else { return [] }
        var others: [(id: CGWindowID, frame: CGRect)] = []
        for element in windows.prefix(20) {
            AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
            var id: CGWindowID = 0
            guard AXUIElementGetWindow(element, &id) == .success, id != windowID, let frame = frame(of: element) else { continue }
            others.append((id, frame))
        }
        return others
    }

    /// The app's window under a focused panel or dialog that reaches no corner, when one reaches them.
    private func standIn(for focused: CGRect) -> FollowedWindow? {
        let center = CGPoint(x: focused.midX, y: focused.midY)
        guard !others.isEmpty, let screen = NSScreen.screens.first(where: { $0.frame.contains(center) }) else { return nil }
        var area = screen.frame
        area.size.height -= MenuBar.menuBarHeight(of: screen)
        guard let index = CornerFollow.standIn(for: focused, among: others.map(\.frame), area: area) else { return nil }
        return FollowedWindow(id: others[index].id, frame: others[index].frame, radii: radii(of: others[index].id))
    }

    private func publish(_ window: FollowedWindow?) {
        guard window != last || !reported else { return }
        last = window
        reported = true
        onChange?(window)
    }

    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    private func point(_ element: AXUIElement, _ name: String) -> CGPoint? {
        var value: CFTypeRef?
        var point = CGPoint.zero
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetValue(value as! AXValue, .cgPoint, &point)
        else { return nil }
        return point
    }

    private func size(_ element: AXUIElement, _ name: String) -> CGSize? {
        var value: CFTypeRef?
        var size = CGSize.zero
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value,
              CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetValue(value as! AXValue, .cgSize, &size)
        else { return nil }
        return size
    }
}

/// Accessibility calls this on the main run loop, where the observer's source was added.
private func focusedWindowTrackerCallback(_ observer: AXObserver, _ element: AXUIElement, _ notification: CFString,
                                          _ refcon: UnsafeMutableRawPointer?) {
    guard let refcon else { return }
    let tracker = Unmanaged<FocusedWindowTracker>.fromOpaque(refcon).takeUnretainedValue()
    let name = notification as String
    MainActor.assumeIsolated { tracker.handle(name, element: element) }
}
