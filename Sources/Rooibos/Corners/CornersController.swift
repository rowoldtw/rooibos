//
//  CornersController.swift
//  Rooibos
//
//  Keeps the corners (Corners.swift) in step with displays, Spaces, sleep, the focused window and window
//  shortcuts' glides.
//

import AppKit
import Combine
import Defaults

@MainActor
final class CornersController: WindowGlideObserver {
    private let overlay = CornersOverlay()
    private let tracker = FocusedWindowTracker()
    private var cancellables = Set<AnyCancellable>()
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var pendingScreenChange: DispatchWorkItem?
    private var trustTimer: Timer?

    func start() {
        overlay.menuBarHeight = { screen in
            MenuBar.isFullScreenSpace(on: screen) ? 0 : MenuBar.menuBarHeight(of: screen)
        }
        overlay.barSlide = { MenuBarRetract.shared.progress(of: $0) }
        overlay.barSlides = { MenuBarRetract.shared.active }
        // The top corners and the menu bar are one piece: every frame the bar slides, they go with it.
        MenuBarRetract.shared.observeFrames { [weak self] in self?.overlay.barMoved() }
            .store(in: &cancellables)
        MenuBarRetract.shared.$active
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.overlay.restingChanged() }
            .store(in: &cancellables)
        tracker.onChange = { [weak self] window in
            self?.overlay.follow(window)
            MenuBarRetract.shared.update(reaching: MenuBarRetract.reaching(window))
        }
        WindowGlide.observer = self

        settingsChanged()
        listenForTucks()
        Defaults.publisher(keys: CornersConfig.keys + [.menuBarSlidesAway], options: [])
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.settingsChanged()
                    MenuBarRetract.shared.settingsChanged()
                }
            }
            .store(in: &cancellables)

        let workspace = NSWorkspace.shared.notificationCenter
        observe(.default, NSApplication.didChangeScreenParametersNotification) { $0.screensChanged() }
        // Entering or leaving a full-screen app's Space shows or hides the menu bar.
        observe(workspace, NSWorkspace.activeSpaceDidChangeNotification) { $0.screensChanged() }
        observe(workspace, NSWorkspace.didWakeNotification) { module in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak module] in
                MainActor.assumeIsolated {
                    module?.overlay.screensChanged()
                    module?.overlay.reassert()
                }
            }
        }
    }

    func stop() {
        // The plugin draws its own corner from now on.
        retuck(stopping: true)
        cancellables.removeAll()
        observers.forEach { center, token in center.removeObserver(token) }
        observers.removeAll()
        trustTimer?.invalidate()
        tracker.stop()
        MenuBarRetract.shared.update(reaching: nil)
        if WindowGlide.observer === self { WindowGlide.observer = nil }
        overlay.tearDown()
    }

    // MARK: The Muta plugin's tucked preview

    /// The Muta Obsidian plugin tucks its preview into a screen corner and says which (TuckAnnouncement);
    /// that corner rounds out while the cursor's on it, and Rooibos answers whether it's drawing that
    /// corner (if not, the plugin draws its own) whenever that might change: the tuck, the settings, the
    /// displays, Rooibos stopping. Forgotten when the plugin's app quits.
    private var tuckPID: pid_t = 0
    private var currentTuck: (display: CGDirectDisplayID, corner: ScreenCorner, name: String, peek: Bool)?

    private func listenForTucks() {
        let center = DistributedNotificationCenter.default()
        let token = center.addObserver(forName: TuckAnnouncement.name, object: nil, queue: .main) { [weak self] note in
            MainActor.assumeIsolated { self?.tuckChanged(note.userInfo) }
        }
        observers.append((center, token))
        let workspace = NSWorkspace.shared.notificationCenter
        let quit = workspace.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, self.tuckPID != 0, app?.processIdentifier == self.tuckPID else { return }
                self.tuckPID = 0
                self.currentTuck = nil
                self.overlay.tuck(nil)
            }
        }
        observers.append((workspace, quit))
        // Already tucked before Rooibos started: ask.
        center.postNotificationName(TuckAnnouncement.ask, object: nil, userInfo: nil, deliverImmediately: true)
    }

    private func tuckChanged(_ info: [AnyHashable: Any]?) {
        let tuck = TuckAnnouncement.parse(info)
        tuckPID = tuck?.pid ?? 0
        currentTuck = tuck.map { ($0.display, $0.corner, info?["corner"] as? String ?? "", $0.peek) }
        retuck()
    }

    /// Puts the tuck into the corners again and tells the plugin whether its corner's drawn here.
    private func retuck(stopping: Bool = false) {
        let tuck = stopping ? nil : currentTuck
        let drawn = overlay.tuck(tuck.map { CornersOverlay.Tuck(display: $0.display, corner: $0.corner, peek: $0.peek) })
        guard currentTuck != nil || stopping else { return }
        DistributedNotificationCenter.default().postNotificationName(TuckAnnouncement.drawn, object: nil,
                                                                     userInfo: ["corner": drawn ? (tuck?.name ?? "") : ""],
                                                                     deliverImmediately: true)
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name, _ action: @escaping @MainActor (CornersController) -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self { action(self) } }
        }
        observers.append((center, token))
    }

    private func settingsChanged() {
        let config = CornersConfig.current
        overlay.apply(config)
        retuck()
        if config.enabled && config.followWindows {
            startFollowing()
        } else {
            trustTimer?.invalidate()
            tracker.stop()
            MenuBarRetract.shared.update(reaching: nil)
        }
    }

    /// Following windows needs Accessibility; until it's allowed, look every few seconds.
    private func startFollowing() {
        guard !tracker.running else { return }
        guard AXIsProcessTrusted() else {
            guard trustTimer == nil || trustTimer?.isValid == false else { return }
            trustTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard AXIsProcessTrusted() else { return }
                    timer.invalidate()
                    self?.settingsChanged()
                }
            }
            return
        }
        tracker.start()
    }

    /// Display changes come in bursts; settle them before moving the corners.
    private func screensChanged() {
        pendingScreenChange?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.overlay.screensChanged()
                self?.retuck()
                self?.tracker.refresh()
            }
        }
        pendingScreenChange = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    // MARK: Window shortcuts' glides

    func glideBegan(window: CGWindowID, target: CGRect) {
        guard tracker.running, let mainHeight = NSScreen.screens.first?.frame.maxY else { return }
        tracker.gliding = window
        let frame = CornerFollow.appKitFrame(fromAccessibility: target, mainDisplayHeight: mainHeight)
        let target = FollowedWindow(id: window, frame: frame, radii: tracker.radii(of: window))
        overlay.beginGlide(to: target)
        // The bar grows out or shrinks as the glide starts, so it arrives with the window.
        MenuBarRetract.shared.update(reaching: MenuBarRetract.reaching(target))
    }

    func glideProgressed(window: CGWindowID, progress: CGFloat) {
        guard tracker.gliding == window else { return }
        overlay.glide(progress: progress)
    }

    func glideEnded(window: CGWindowID) {
        guard tracker.gliding == window else { return }
        tracker.gliding = nil
        overlay.endGlide()
        // Where the window really landed (an app can refuse a size), then the spring takes the corners there.
        tracker.refresh()
    }
}

/// What the Muta plugin says about its tucked preview: which display and corner, and its app's pid.
enum TuckAnnouncement {
    static let name = Notification.Name("com.rowoldtw.muta.tuck")
    static let ask = Notification.Name("com.rowoldtw.muta.tuck.ask")
    /// Rooibos's answer: the corner it's drawing ("" when it can't, that corner being off).
    static let drawn = Notification.Name("com.rowoldtw.rooibos.tuck.drawn")

    static func parse(_ info: [AnyHashable: Any]?) -> (display: CGDirectDisplayID, corner: ScreenCorner, pid: pid_t, peek: Bool)? {
        guard let info, let name = info["corner"] as? String, let display = (info["display"] as? NSNumber)?.uint32Value else { return nil }
        let corner: ScreenCorner
        switch name {
        case "top-left": corner = .topLeft
        case "top-right": corner = .topRight
        case "bottom-left": corner = .bottomLeft
        case "bottom-right": corner = .bottomRight
        default: return nil
        }
        return (display, corner, (info["pid"] as? NSNumber)?.int32Value ?? 0, (info["peek"] as? NSNumber)?.boolValue ?? false)
    }
}
