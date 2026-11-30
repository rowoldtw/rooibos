//
//  WindowShortcuts.swift
//  Rooibos
//
//  Window shortcuts: move and resize the focused window to halves, quarters, thirds, full size or another
//  display, gliding there. The window engine is Loop's (Windows/Loop/, GPL-3.0); this gives it Rooibos's
//  shortcuts. Loop's radial menu, trigger key, preview, gestures, stashing and cycles are left out.
//

import AppKit
import Defaults
import KeyboardShortcuts
import SwiftUI

/// A window action with a shortcut of its own.
struct WindowShortcut: Identifiable {
    let direction: WindowDirection
    let name: KeyboardShortcuts.Name
    var id: String { direction.rawValue }

    init(_ direction: WindowDirection, _ shortcut: KeyboardShortcuts.Shortcut? = nil) {
        self.direction = direction
        name = KeyboardShortcuts.Name("rooibos_window_\(direction.rawValue)", initial: shortcut)
    }

    /// Rectangle's familiar defaults: ⌃⌥ with arrows for halves, U I J K for quarters, D F G E T for thirds.
    static let all: [WindowShortcut] = {
        let ctrlOpt: NSEvent.ModifierFlags = [.control, .option]
        return [
            .init(.leftHalf, .init(.leftArrow, modifiers: ctrlOpt)),
            .init(.rightHalf, .init(.rightArrow, modifiers: ctrlOpt)),
            .init(.topHalf, .init(.upArrow, modifiers: ctrlOpt)),
            .init(.bottomHalf, .init(.downArrow, modifiers: ctrlOpt)),
            .init(.topLeftQuarter, .init(.u, modifiers: ctrlOpt)),
            .init(.topRightQuarter, .init(.i, modifiers: ctrlOpt)),
            .init(.bottomLeftQuarter, .init(.j, modifiers: ctrlOpt)),
            .init(.bottomRightQuarter, .init(.k, modifiers: ctrlOpt)),
            .init(.leftThird, .init(.d, modifiers: ctrlOpt)),
            .init(.horizontalCenterThird, .init(.f, modifiers: ctrlOpt)),
            .init(.rightThird, .init(.g, modifiers: ctrlOpt)),
            .init(.leftTwoThirds, .init(.e, modifiers: ctrlOpt)),
            .init(.rightTwoThirds, .init(.t, modifiers: ctrlOpt)),
            .init(.maximize, .init(.return, modifiers: ctrlOpt)),
            .init(.almostMaximize),
            .init(.center, .init(.c, modifiers: ctrlOpt)),
            .init(.larger, .init(.equal, modifiers: ctrlOpt)),
            .init(.smaller, .init(.minus, modifiers: ctrlOpt)),
            .init(.nextScreen, .init(.rightArrow, modifiers: [.control, .option, .command])),
            .init(.previousScreen, .init(.leftArrow, modifiers: [.control, .option, .command])),
            .init(.undo, .init(.delete, modifiers: ctrlOpt)),
            .init(.initialFrame),
        ]
    }()
}

@MainActor
final class WindowShortcuts: ObservableObject {
    /// Whether Rooibos may move other apps' windows (Privacy & Security → Accessibility).
    @Published private(set) var trusted = AXIsProcessTrusted()

    private var trustTimer: Timer?

    func start() {
        for shortcut in WindowShortcut.all {
            KeyboardShortcuts.onKeyDown(for: shortcut.name) { [weak self] in
                Task { @MainActor in
                    do { try await self?.perform(shortcut.direction) } catch { NSLog("Rooibos: %@", "\(error)") }
                }
            }
        }
        watchTrust()
    }

    /// Accessibility changes in System Settings send no notification, so look every few seconds,
    /// but only until it's allowed. Settings looks again when it opens (`refreshTrust`).
    private func watchTrust() {
        trustTimer?.invalidate()
        guard !trusted else { return }
        trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
            MainActor.assumeIsolated {
                guard let self else { return timer.invalidate() }
                self.trusted = AXIsProcessTrusted()
                if self.trusted { timer.invalidate() }
            }
        }
    }

    func refreshTrust() {
        trusted = AXIsProcessTrusted()
        watchTrust()
    }

    func stop() {
        trustTimer?.invalidate()
        setShortcuts(enabled: false)
    }

    private func setShortcuts(enabled: Bool) {
        let names = WindowShortcut.all.map(\.name)
        if enabled { KeyboardShortcuts.enable(names) } else { KeyboardShortcuts.disable(names) }
    }

    /// Asks macOS for Accessibility access, showing its prompt if Rooibos hasn't been asked before.
    func requestAccess() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        trusted = AXIsProcessTrustedWithOptions(options)
        watchTrust()
    }

    func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }

    // MARK: Running an action

    /// Runs one action on the focused window. Throws when there's no access or no window.
    @discardableResult
    func perform(_ direction: WindowDirection) async throws -> String {
        guard AXIsProcessTrusted() else {
            requestAccess()
            throw ShortcutError("Rooibos needs Accessibility access to move windows: allow it in System Settings → Privacy & Security")
        }
        guard let window = try? WindowUtility.frontmostWindow() else { throw ShortcutError("No window to move") }
        let currentScreen = ScreenUtility.screenContaining(window) ?? NSScreen.main
        guard let currentScreen else { throw ShortcutError("No screen found") }

        var action = WindowAction(direction)
        var screen = currentScreen
        if direction.willChangeScreen {
            guard let target = ScreenUtility.targetScreen(for: direction, from: currentScreen) else {
                throw ShortcutError("No other screen to move to")
            }
            screen = target
            action = await Self.actionAfterScreenSwitch(for: window, from: currentScreen)
        }
        let result = try await WindowActionEngine.shared.apply(action, window: window, screen: screen)
        guard result.success else { throw ShortcutError("Couldn't \(direction.name.lowercased()) that window") }
        return direction.name
    }

    /// What a window becomes on another screen: its last action again, or the same proportions as now.
    /// From Loop's LoopManager.actionAfterScreenSwitch.
    static func actionAfterScreenSwitch(for window: Window, from currentScreen: NSScreen) async -> WindowAction {
        let screenSwitchingCustomActionName = "autogenerated_screen_switching_action"
        if let lastAction = await WindowRecords.shared.getCurrentAction(for: window),
           lastAction.getName() != screenSwitchingCustomActionName,
           !lastAction.forceProportionalFrameOnScreenChange {
            return lastAction
        }
        let currentFrame = window.frame
        let windowScreen = ScreenUtility.screenContaining(window) ?? currentScreen
        let bounds = PaddingConfiguration.getConfiguredPadding(for: windowScreen)
            .applyToBounds(windowScreen.cgSafeScreenFrame, screen: windowScreen)
        return .init(
            .custom, keybind: [], name: screenSwitchingCustomActionName, unit: .percentage,
            width: currentFrame.width / bounds.width * 100, height: currentFrame.height / bounds.height * 100,
            xPoint: (currentFrame.minX - bounds.minX) / bounds.width * 100,
            yPoint: (currentFrame.minY - bounds.minY) / bounds.height * 100,
            positionMode: .coordinates, sizeMode: .custom)
    }
}

struct ShortcutError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
