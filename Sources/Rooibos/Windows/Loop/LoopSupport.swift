//
//  LoopSupport.swift
//  Rooibos
//
//  Small helpers Loop's window engine expects from the rest of Loop, from Loop's Extensions
//  (https://github.com/MrKai77/Loop, GPL-3.0). See THIRD_PARTY.md.
//

import Cocoa
import SwiftUI

extension Bundle {
    var appName: String {
        object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Rooibos"
    }

    var bundleID: String { bundleIdentifier ?? "com.rowoldtw.rooibos" }
}

extension CGEvent {
    static var mouseLocation: CGPoint? {
        CGEvent(source: nil)?.location
    }
}

extension Angle {
    func normalized() -> Angle {
        let degrees = (degrees.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return Angle(degrees: degrees)
    }
}
