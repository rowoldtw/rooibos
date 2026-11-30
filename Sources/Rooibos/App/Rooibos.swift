//
//  Rooibos.swift
//  Rooibos
//
//  A menu bar app: a black menu bar that hides the notch, rounded screen corners that match the focused
//  window, and shortcuts that glide windows into place. Its one icon in the menu bar opens Settings.
//

import AppKit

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
    private lazy var settings = SettingsWindowController(windows: windows)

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
        settings.show()
    }
}
