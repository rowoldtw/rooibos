//
//  LoopDefaults.swift
//  Rooibos
//
//  The settings Loop's window engine reads, from Loop's Defaults+Extensions.swift, stored under
//  `rooibos_windows_*`. Rooibos's defaults differ from Loop's where noted.
//  From Loop (https://github.com/MrKai77/Loop), GPL-3.0. See THIRD_PARTY.md.
//

import Defaults
import SwiftUI

extension Defaults.Keys {
    /// Rooibos: on by default (Loop's is off): gliding windows into place is the point.
    static let animateWindowResizes = Key<Bool>("rooibos_windows_animate", default: true)
    static let enablePadding = Key<Bool>("rooibos_windows_enablePadding", default: false)
    static let padding = Key<PaddingConfiguration>("rooibos_windows_padding", default: .zero)
    static let paddingMinimumScreenSize = Key<CGFloat>("rooibos_windows_paddingMinimumScreenSize", default: 0)
    static let sizeIncrement = Key<CGFloat>("rooibos_windows_sizeIncrement", default: 20)
    static let screenOrder = Key<ScreenOrder>("rooibos_windows_screenOrder", default: .zShaped)
    static let resizeWindowUnderCursor = Key<Bool>("rooibos_windows_resizeWindowUnderCursor", default: false)
    static let focusWindowOnResize = Key<Bool>("rooibos_windows_focusWindowOnResize", default: true)
    /// Rooibos: off by default (Loop's is on), like macOS's own Fill, which covers the strip (macOS hides it
    /// while a window is over it); windows then reach the screen's edges, and its corners.
    static let respectStageManager = Key<Bool>("rooibos_windows_respectStageManager", default: false)
    static let stageStripSize = Key<CGFloat>("rooibos_windows_stageStripSize", default: 150)
    static let excludedApps = Key<[URL]>("rooibos_windows_excludedApps", default: [])
    static let ignoreNotch = Key<Bool>("rooibos_windows_ignoreNotch", default: false)
    static let moveCursorWithWindow = Key<Bool>("rooibos_windows_moveCursorWithWindow", default: false)
    /// Rooibos has no preview window (Loop's radial menu shows one); kept off.
    static let previewVisibility = Key<Bool>("rooibos_windows_previewVisibility", default: false)
    static let previewPadding = Key<CGFloat>("rooibos_windows_previewPadding", default: 10)
    static let useSystemWindowManagerWhenAvailable = Key<Bool>("rooibos_windows_useSystemWindowManager", default: false)
    static let ignoreLowPowerMode = Key<Bool>("rooibos_windows_ignoreLowPowerMode", default: false)
    static let cycleBackwardsOnShiftPressed = Key<Bool>("rooibos_windows_cycleBackwardsOnShift", default: true)
    /// Loop's own shortcuts; Rooibos binds its shortcuts with KeyboardShortcuts instead, so this stays empty.
    static let keybinds = Key<[WindowAction]>("rooibos_windows_keybinds", default: [])
}
