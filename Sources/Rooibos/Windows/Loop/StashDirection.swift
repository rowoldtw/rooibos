//
//  StashDirection.swift
//  Rooibos
//
//  From Loop (https://github.com/MrKai77/Loop), Copyright (c) Kai Azim and contributors, GPL-3.0.
//  See THIRD_PARTY.md. Rooibos has no stashing yet; the frame resolver still names the edges.
//

import Defaults
import Foundation

enum StashEdge: String, CustomDebugStringConvertible {
    case left
    case right
    case bottom

    var debugDescription: String {
        rawValue
    }

    var isHorizontal: Bool {
        self == .left || self == .right
    }
}

// MARK: - Helpers

extension WindowAction {
    var stashEdge: StashEdge? {
        switch direction {
        case .stash where anchor == .left:
            .left
        case .stash where anchor == .right:
            .right
        case .stash where anchor == .bottom:
            .bottom
        case .stash where anchor == .topLeft:
            .left
        case .stash where anchor == .topRight:
            .right
        case .stash where anchor == .bottomLeft:
            .left
        case .stash where anchor == .bottomRight:
            .right
        default:
            nil
        }
    }
}
