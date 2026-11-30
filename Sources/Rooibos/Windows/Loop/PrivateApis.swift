//
//  PrivateApis.swift
//  Rooibos
//
//  From Loop (https://github.com/MrKai77/Loop), Copyright (c) Kai Azim and contributors, GPL-3.0.
//  See THIRD_PARTY.md.
//

import Cocoa

@_silgen_name("GetProcessForPID")
func GetProcessForPID(
    _ pid: pid_t,
    _ psn: inout ProcessSerialNumber
) -> OSStatus

@_silgen_name("_AXUIElementGetWindow")
func AXUIElementGetWindow(
    _ axUiElement: AXUIElement,
    _ wid: inout CGWindowID
) -> AXError
