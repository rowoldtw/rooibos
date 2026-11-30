//
//  Rooibos.swift
//  Rooibos
//
//  A menu bar app: a black menu bar that hides the notch, rounded screen corners that match the focused
//  window, and shortcuts that glide windows into place. Its one icon in the menu bar opens Settings.
//

import AppKit
import ServiceManagement
import Defaults
import KeyboardShortcuts
import SwiftUI

@main
@MainActor
final class Rooibos: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = Rooibos()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }

    let windows = WindowShortcuts()
    private let menuBar = MenuBar()
    private let corners = CornersController()
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        menuBar.start()
        corners.start()
        windows.start()

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "macwindow", accessibilityDescription: "Rooibos")
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Rooibos", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item

        // The first time, Settings shows what to allow.
        if !AXIsProcessTrusted() { openSettings() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        windows.stop()
        corners.stop()
        menuBar.stop()
    }

    @objc func openSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(windows: windows)))
            window.title = "Rooibos"
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var windows: WindowShortcuts
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                if !windows.trusted {
                    LabeledContent("Accessibility") {
                        HStack {
                            Text("Not allowed").foregroundStyle(.secondary)
                            Button("Allow…") { windows.requestAccess(); windows.openAccessibilitySettings() }
                        }
                    }
                }
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            NSLog("Rooibos: open at login: %@", "\(error)")
                            openAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            } footer: {
                if !windows.trusted {
                    Text("Rooibos needs Accessibility to move windows and to follow them with the corners and the bar.")
                }
            }

            Section {
                GlideSpeedPicker()
                ForEach(WindowShortcut.all) { shortcut in
                    KeyboardShortcuts.Recorder(shortcut.direction.name, name: shortcut.name)
                }
            } header: {
                Text("Window shortcuts")
            }

            Section {
                Text("Window engine from Loop (GPL-3.0), corners from Fillet (MIT), menu bar overlay after Thaw (GPL-3.0).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 620)
        .onAppear { windows.refreshTrust() }
    }
}

private struct GlideSpeedPicker: View {
    @Default(.windowGlideSpeed) private var speed

    var body: some View {
        Picker("Glide", selection: $speed) {
            ForEach(WindowGlideSpeed.allCases) { speed in
                Text("\(speed.title) (\(String(format: "%g", speed.duration)) s)").tag(speed)
            }
        }
    }
}
