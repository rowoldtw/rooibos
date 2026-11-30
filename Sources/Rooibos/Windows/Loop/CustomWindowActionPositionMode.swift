//
//  CustomWindowActionPositionMode.swift
//  Rooibos
//
//  From Loop (https://github.com/MrKai77/Loop), Copyright (c) Kai Azim and contributors, GPL-3.0.
//  See THIRD_PARTY.md.
//

import SwiftUI

enum CustomWindowActionPositionMode: Int, Codable, CaseIterable, Identifiable {
    var id: Self { self }

    case generic = 0
    case coordinates = 1
}
