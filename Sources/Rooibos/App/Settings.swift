//
//  Settings.swift
//  Rooibos
//
//  The Settings window, adapted directly from Boring Notch's (SettingsView.swift and
//  SettingsWindowController.swift, https://github.com/TheBoredTeam/boring.notch, GPL-3.0): a sidebar of
//  pages and a grouped form for each, in a window that makes Rooibos a regular app while it's open, so it
//  takes focus and looks like any app's settings. See THIRD_PARTY.md.
//

import AppKit
import Defaults
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

// MARK: - The window (Boring Notch's SettingsWindowController)

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    init(windows: WindowShortcuts) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 600),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        super.init(window: window)

        window.title = "Rooibos Settings"
        window.titlebarAppearsTransparent = false
        window.titleVisibility = .visible
        window.toolbarStyle = .unified
        window.isMovableByWindowBackground = true
        // A regular app window, with proper Spaces support.
        window.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
        window.hidesOnDeactivate = false
        window.isExcludedFromWindowsMenu = false
        window.isReleasedWhenClosed = false
        window.identifier = NSUserInterfaceItemIdentifier("RooibosSettingsWindow")
        window.contentView = NSHostingView(rootView: SettingsView(windows: windows))
        window.delegate = self
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show() {
        // A regular app while Settings is open: in the Dock and ⌘-Tab, and the window takes focus.
        NSApp.setActivationPolicy(.regular)
        if window?.isVisible == true {
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
            return
        }
        window?.center()
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        DispatchQueue.main.async { [weak self] in self?.window?.makeKeyAndOrderFront(nil) }
    }

    func windowWillClose(_ notification: Notification) {
        // Back to a menu bar app.
        NSApp.setActivationPolicy(.accessory)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
    }
}

// MARK: - The sidebar (Boring Notch's SettingsView)

struct SettingsView: View {
    @ObservedObject var windows: WindowShortcuts
    @State private var selectedTab: String

    /// `page`: the sidebar row to start on.
    init(windows: WindowShortcuts, page: String = "General") {
        self.windows = windows
        _selectedTab = State(initialValue: page)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedTab) {
                NavigationLink(value: "General") {
                    Label("General", systemImage: "gear")
                }
                NavigationLink(value: "Menu Bar") {
                    Label("Menu Bar", systemImage: "menubar.rectangle")
                }
                NavigationLink(value: "Corners") {
                    Label("Corners", systemImage: "rectangle.roundedbottom")
                }
                NavigationLink(value: "Windows") {
                    Label("Windows", systemImage: "macwindow")
                }
                NavigationLink(value: "Shortcuts") {
                    Label("Shortcuts", systemImage: "keyboard")
                }
                NavigationLink(value: "About") {
                    Label("About", systemImage: "info.circle")
                }
            }
            .listStyle(SidebarListStyle())
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(200)
        } detail: {
            Group {
                switch selectedTab {
                case "Menu Bar": MenuBarSettings()
                case "Corners": CornersSettings()
                case "Windows": WindowsSettings()
                case "Shortcuts": ShortcutsSettings()
                case "About": AboutSettings()
                default: GeneralSettings(windows: windows)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 700)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear { windows.refreshTrust() }
    }
}

// MARK: - General

private struct GeneralSettings: View {
    @ObservedObject var windows: WindowShortcuts
    @State private var openAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                Toggle("Open at login", isOn: $openAtLogin)
                    .onChange(of: openAtLogin) { _, on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            NSLog("Rooibos: open at login: %@", "\(error)")
                            openAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
            } header: {
                Text("System features")
            }

            Section {
                // Accessibility changes in System Settings without telling Rooibos; look again every few seconds.
                TimelineView(.periodic(from: .now, by: 3)) { _ in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Accessibility")
                            Text("Moving windows, and following them with the corners and the menu bar")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if AXIsProcessTrusted() {
                            Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                        } else {
                            Label("Not allowed", systemImage: "xmark.circle").foregroundStyle(.secondary)
                        }
                        Button("Open") {
                            if !AXIsProcessTrusted() { windows.requestAccess() }
                            windows.openAccessibilitySettings()
                        }
                    }
                }
            } header: {
                Text("Permissions")
            }
        }
        .navigationTitle("General")
    }
}

// MARK: - Menu Bar

private struct MenuBarSettings: View {
    @Default(.cornersFollowWindows) private var followWindows

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .menuBarSlidesAway) {
                    Text("Slide away when no window reaches the top")
                }
                .disabled(!followWindows)
            } header: {
                Text("Black menu bar")
            } footer: {
                if followWindows {
                    Text("The black bar hides the notch. When the focused window doesn't reach the top of the screen, the bar slides up out of the way, along with the top corners.")
                } else {
                    Text("Sliding away needs Corners → Match the focused window's corners.")
                }
            }
        }
        .navigationTitle("Menu Bar")
    }
}

// MARK: - Corners

private struct CornersSettings: View {
    @Default(.cornersTopPlacement) private var topPlacement

    var body: some View {
        Form {
            Section {
                Picker("Top corners", selection: $topPlacement) {
                    ForEach(CornersTopPlacement.allCases) { Text($0.title).tag($0) }
                }
                Defaults.Toggle(key: .cornersBottom) {
                    Text("Bottom corners")
                }
            } header: {
                Text("Screen corners")
            } footer: {
                Text("Rounded like the MacBook's own top corners.")
            }

            Section {
                Defaults.Toggle(key: .cornersFollowWindows) {
                    Text("Match the focused window's corners")
                }
            } header: {
                Text("Windows")
            } footer: {
                Text("As a window nears a corner, the corner changes to the window's own radius.")
            }
        }
        .navigationTitle("Corners")
    }
}

// MARK: - Windows

private struct WindowsSettings: View {
    @Default(.animateWindowResizes) private var animate
    @Default(.windowGlideSpeed) private var glideSpeed
    @Default(.enablePadding) private var enablePadding
    @Default(.padding) private var padding

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .animateWindowResizes) {
                    Text("Glide windows into place")
                }
                if animate {
                    Picker("Speed", selection: $glideSpeed) {
                        ForEach(WindowGlideSpeed.allCases) { speed in
                            Text("\(speed.title) (\(String(format: "%g", speed.duration)) s)").tag(speed)
                        }
                    }
                }
            } header: {
                Text("Motion")
            } footer: {
                if animate {
                    Text("With Reduce motion on, windows move without gliding.")
                }
            }

            Section {
                Defaults.Toggle(key: .enablePadding) {
                    Text("Gaps between windows and the screen's edges")
                }
                .onChange(of: enablePadding) { _, on in
                    // The gap starts at zero; turning gaps on shouldn't look like it did nothing.
                    if on && padding.window == 0 { gap.wrappedValue = 8 }
                }
                if enablePadding {
                    LabeledContent("Gap") {
                        HStack {
                            Slider(value: gap, in: 0...40, step: 2)
                            Text("\(Int(padding.window)) pt")
                                .monospacedDigit()
                                .frame(width: 44, alignment: .trailing)
                        }
                    }
                }
                Defaults.Toggle(key: .respectStageManager) {
                    Text("Leave room for Stage Manager's apps")
                }
            } header: {
                Text("Layout")
            }
        }
        .navigationTitle("Windows")
    }

    /// One gap for every side and between windows.
    private var gap: Binding<Double> {
        Binding(
            get: { Double(padding.window) },
            set: { value in
                let gap = CGFloat(value)
                padding = PaddingConfiguration(window: gap, externalBar: 0, top: gap, bottom: gap,
                                               right: gap, left: gap, configureScreenPadding: false)
            }
        )
    }
}

// MARK: - Shortcuts

private struct ShortcutsSettings: View {
    var body: some View {
        Form {
            Section {
                ForEach(WindowShortcut.all) { shortcut in
                    KeyboardShortcuts.Recorder(shortcut.direction.name, name: shortcut.name)
                }
            } header: {
                Text("Window shortcuts")
            } footer: {
                Text("Turn off Rectangle's or Raycast's if they clash.")
            }
        }
        .navigationTitle("Shortcuts")
    }
}

// MARK: - About (Boring Notch's About)

private struct AboutSettings: View {
    private struct Credit: Identifiable {
        let name: String
        let what: String
        let license: String
        let url: String
        var id: String { name }
    }

    private let credits = [
        Credit(name: "Loop", what: "The window engine behind window shortcuts", license: "GPL-3.0",
               url: "https://github.com/MrKai77/Loop"),
        Credit(name: "Fillet", what: "Rounded screen corners", license: "MIT",
               url: "https://github.com/QuantIntellect/fillet"),
        Credit(name: "Thaw", what: "How the menu bar is drawn over", license: "GPL-3.0",
               url: "https://github.com/thaw-app/Thaw"),
        Credit(name: "Boring Notch", what: "The Settings window", license: "GPL-3.0",
               url: "https://github.com/TheBoredTeam/boring.notch"),
    ]

    var body: some View {
        VStack {
            Form {
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Version info")
                }

                Section {
                    ForEach(credits) { credit in
                        Link(destination: URL(string: credit.url)!) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(credit.name)
                                    Text(credit.what)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(credit.license)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("Built on")
                }

                HStack(spacing: 30) {
                    Spacer(minLength: 0)
                    Button {
                        NSWorkspace.shared.open(URL(string: "https://github.com/rowoldtw/rooibos")!)
                    } label: {
                        VStack(spacing: 5) {
                            Image(systemName: "chevron.left.forwardslash.chevron.right")
                                .frame(height: 18)
                            Text("GitHub")
                        }
                        .contentShape(Rectangle())
                    }
                    Spacer(minLength: 0)
                }
                .buttonStyle(PlainButtonStyle())
            }
            VStack(spacing: 0) {
                Divider()
                Text("Rooibos is free software under the GNU General Public License, version 3.")
                    .foregroundStyle(.secondary)
                    .padding(.top, 5)
                    .padding(.bottom, 7)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 10)
            }
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .navigationTitle("About")
    }
}
