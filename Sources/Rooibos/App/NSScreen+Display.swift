//
//  NSScreen+Display.swift
//  Rooibos
//

import AppKit

extension NSScreen {
    var cgDisplayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber).map { CGDirectDisplayID($0.uint32Value) }
    }

    /// A display's UUID, which stays the same across restarts.
    var displayUUID: String? {
        guard let id = cgDisplayID, let uuid = CGDisplayCreateUUIDFromDisplayID(id) else { return nil }
        return CFUUIDCreateString(nil, uuid.takeRetainedValue()) as String
    }
}
