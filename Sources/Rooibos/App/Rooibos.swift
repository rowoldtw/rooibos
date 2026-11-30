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
        NSApp.mainMenu = Self.mainMenu()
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

    /// The app's menus while Settings is open (a regular app then): Rooibos, Edit and Window, so ⌘, ⌘Q,
    /// ⌘W and copy and paste work as anywhere else.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            item.submenu = menu
            main.addItem(item)
        }
        func item(_ title: String, _ action: Selector?, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.keyEquivalentModifierMask = modifiers
            return item
        }
        submenu("Rooibos", [
            item("About Rooibos", #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""),
            .separator(),
            item("Settings…", #selector(openSettings), ","),
            .separator(),
            item("Hide Rooibos", #selector(NSApplication.hide(_:)), "h"),
            .separator(),
            item("Quit Rooibos", #selector(NSApplication.terminate(_:)), "q"),
        ])
        submenu("Edit", [
            item("Undo", Selector(("undo:")), "z"),
            item("Redo", Selector(("redo:")), "z", [.command, .shift]),
            .separator(),
            item("Cut", #selector(NSText.cut(_:)), "x"),
            item("Copy", #selector(NSText.copy(_:)), "c"),
            item("Paste", #selector(NSText.paste(_:)), "v"),
            item("Select All", #selector(NSText.selectAll(_:)), "a"),
        ])
        submenu("Window", [
            item("Close", #selector(NSWindow.performClose(_:)), "w"),
            item("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m"),
        ])
        return main
    }
}
