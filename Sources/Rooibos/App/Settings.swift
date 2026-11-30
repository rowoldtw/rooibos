//
//  Settings.swift
//  Rooibos
//
//  The Settings window: a sidebar row for each part of the app and a grouped form for each, the layout
//  Rooibos's Settings had when it was part of Muta.
//

import AppKit
import Defaults
import KeyboardShortcuts
import ServiceManagement
import SwiftUI

// MARK: - The window

@MainActor
final class SettingsWindowController: NSObject {
    private let windows: WindowShortcuts
    private var window: NSWindow?

    init(windows: WindowShortcuts) {
        self.windows = windows
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 700, height: 560),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Rooibos Settings"
            window.titlebarAppearsTransparent = false
            window.titleVisibility = .visible
            window.toolbarStyle = .unified
            window.isMovableByWindowBackground = true
            window.collectionBehavior = [.managed, .participatesInCycle, .fullScreenAuxiliary]
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: SettingsView(windows: windows))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

// MARK: - The sidebar

private enum SettingsPage: String, CaseIterable, Identifiable {
    case general, screen, windows, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .screen: "Screen"
        case .windows: "Windows"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gear"
        case .screen: "display"
        case .windows: "macwindow"
        case .about: "info.circle"
        }
    }
}

/// A page made of parts, as Muta's were: each part's form sized to its content, titled, down one scrolling page.
private struct StackedPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.bottom, 12)
        }
    }
}

private struct PartTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.title3.weight(.semibold))
            .padding(.horizontal, 20)
            .padding(.top, 16)
    }
}

extension View {
    /// A form sized to its content with its own scrolling off, to stack down a page's one scroll view.
    fileprivate func stacked() -> some View {
        scrollDisabled(true)
            .scrollContentBackground(.hidden)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct SettingsView: View {
    @ObservedObject var windows: WindowShortcuts
    @State private var selection: SettingsPage

    /// `page`: the sidebar row to start on, by its id (`general`, `screen`, `windows`, `about`).
    init(windows: WindowShortcuts, page: String = "general") {
        self.windows = windows
        _selection = State(initialValue: SettingsPage(rawValue: page) ?? .general)
    }

    var body: some View {
        NavigationSplitView {
            List(SettingsPage.allCases, selection: $selection) { page in
                Label {
                    Text(page.title)
                } icon: {
                    Image(systemName: page.symbol)
                        .imageScale(.small)
                        // A fixed color, so the icons don't change as the window becomes active.
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                }
                .tag(page)
            }
            .listStyle(.sidebar)
            .toolbar(removing: .sidebarToggle)
            .navigationSplitViewColumnWidth(190)
        } detail: {
            NavigationStack {
                Group {
                    switch selection {
                    case .general:
                        StackedPage {
                            GeneralSettings().stacked()
                            PartTitle("Permissions")
                            PermissionsSettings(windows: windows).stacked()
                        }
                    case .screen:
                        StackedPage {
                            PartTitle("Menu Bar")
                            MenuBarSettings().stacked()
                            PartTitle("Corners")
                            CornersSettings().stacked()
                        }
                    case .windows: WindowsSettings(windows: windows)
                    case .about: AboutSettings()
                    }
                }
                .navigationTitle(selection.title)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .id(selection)
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar(removing: .sidebarToggle)
        // A toolbar, as Muta's had: the sidebar floats beside the page and the page's title sits in it.
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("")
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 700)
        .frame(minHeight: 480)
        .background(Color(NSColor.windowBackgroundColor))
        .onAppear { windows.refreshTrust() }
    }
}

// MARK: - General

private struct GeneralSettings: View {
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
            }
        }
    }
}

/// What Rooibos may access, what for, and whether it's allowed, as Muta's Permissions list.
private struct PermissionsSettings: View {
    @ObservedObject var windows: WindowShortcuts

    var body: some View {
        Form {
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
            }
        }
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
            } footer: {
                if followWindows {
                    Text("The black bar hides the notch. When the focused window doesn't reach the top of the screen, the bar slides up out of the way, along with the top corners.")
                } else {
                    Text("Sliding away needs Corners → Match the focused window's corners.")
                }
            }
        }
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
            } footer: {
                Text("Rounded like the MacBook's own top corners.")
            }

            Section {
                Defaults.Toggle(key: .cornersFollowWindows) {
                    Text("Match the focused window's corners")
                }
            } footer: {
                Text("As a window nears a corner, the corner changes to the window's own radius.")
            }
        }
    }
}

// MARK: - Windows

private struct WindowsSettings: View {
    @ObservedObject var windows: WindowShortcuts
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

            Section {
                ForEach(WindowShortcut.all) { shortcut in
                    KeyboardShortcuts.Recorder(shortcut.direction.name, name: shortcut.name)
                }
            } header: {
                Text("Shortcuts")
            } footer: {
                Text("Turn off Rectangle's or Raycast's if they clash.")
            }
        }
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

// MARK: - About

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
    ]

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rooibos")
                        .font(.title2.weight(.semibold))
                    Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown")")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .padding(.vertical, 4)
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

            Section {
                Link("Source on GitHub", destination: URL(string: "https://github.com/rowoldtw/rooibos")!)
                Link("Report a bug", destination: URL(string: "https://github.com/rowoldtw/rooibos/issues/new")!)
            } footer: {
                Text("Rooibos is free software under the GNU General Public License, version 3, and comes with no warranty.")
            }
        }
    }
}
