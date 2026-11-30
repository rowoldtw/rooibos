//
//  MenuBarLayoutTests.swift
//  Rooibos
//

import XCTest

@testable import Rooibos

final class MenuBarLayoutTests: XCTestCase {
    /// A 14-inch MacBook Pro's bar: 1512 pt wide, 32 pt tall.
    let bar = CGRect(x: 0, y: 5, width: 1512, height: 32)

    /// The whole bar slides up into the screen's top edge as one piece, its top staying at the edge.
    func testTheBarSlidesUpAsOnePiece() {
        XCTAssertEqual(MenuBarLayout.sliding(bar, progress: 0), [MenuBarLayout.Segment(rect: bar, cornerRadius: 0)])
        let half = MenuBarLayout.sliding(bar, progress: 0.5)
        XCTAssertEqual(half.map(\.rect), [CGRect(x: 0, y: 21, width: 1512, height: 16)])
        XCTAssertEqual(half.first?.rect.maxY, bar.maxY)
        XCTAssertEqual(MenuBarLayout.sliding(bar, progress: 1), [])
        XCTAssertEqual(MenuBarLayout.sliding(bar, progress: 0.99), [])
        // The top corners hang from the bar's bottom edge as it rises.
        XCTAssertEqual(MenuBarLayout.depth(of: 32, progress: 0), 32)
        XCTAssertEqual(MenuBarLayout.depth(of: 32, progress: 0.25), 24)
        XCTAssertEqual(MenuBarLayout.depth(of: 32, progress: 2), 0)
    }
}

final class MenuBarAnnouncementTests: XCTestCase {
    func testAnnouncesDisplayIDsAsNumbers() {
        let info = MenuBarAnnouncement.userInfo(shown: [1, 4], at: 12.5, response: 0.35)
        XCTAssertEqual(info["shown"] as? [NSNumber], [1, 4])
        XCTAssertEqual(info["at"] as? NSNumber, 12.5)
        XCTAssertEqual(info["response"] as? NSNumber, 0.35)
        XCTAssertEqual(MenuBarAnnouncement.name.rawValue, "com.rowoldtw.rooibos.menuBar")
        XCTAssertEqual(MenuBarAnnouncement.ask.rawValue, "com.rowoldtw.rooibos.menuBar.ask")
    }
}
