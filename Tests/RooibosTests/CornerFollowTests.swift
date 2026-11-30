//
//  CornerFollowTests.swift
//  Rooibos
//

import Defaults
import XCTest

@testable import Rooibos

final class CornerFollowTests: XCTestCase {
    /// A 1800 × 1169 screen with a 39 pt menu bar: the area under it.
    private let area = CGRect(x: 0, y: 0, width: 1800, height: 1130)

    func testMaximizedWindowMatchesEveryCorner() {
        for corner in ScreenCorner.allCases {
            XCTAssertEqual(CornerFollow.radius(for: corner, area: area, window: area, windowRadius: 16), 16, "\(corner)")
        }
    }

    /// A left-half window lines up with the left corners only.
    func testLeftHalfWindowMatchesTheLeftCorners() {
        let window = CGRect(x: 0, y: 0, width: 900, height: 1130)
        XCTAssertEqual(CornerFollow.radius(for: .bottomLeft, area: area, window: window, windowRadius: 16), 16)
        XCTAssertEqual(CornerFollow.radius(for: .topLeft, area: area, window: window, windowRadius: 16), 16)
        XCTAssertNil(CornerFollow.radius(for: .bottomRight, area: area, window: window, windowRadius: 16))
        XCTAssertNil(CornerFollow.radius(for: .topRight, area: area, window: window, windowRadius: 16))
    }

    /// A window a gap away gets its radius plus the gap: concentric curves.
    func testGapMakesTheCornersConcentric() {
        let window = area.insetBy(dx: 8, dy: 8)
        XCTAssertEqual(CornerFollow.radius(for: .bottomRight, area: area, window: window, windowRadius: 16), 24)
    }

    /// Off by different amounts on each edge, the smaller gap counts, so the screen's curve never cuts the window.
    func testUnevenGapUsesTheSmallerOne() {
        let window = CGRect(x: 0, y: 10, width: 900, height: 900)
        XCTAssertEqual(CornerFollow.radius(for: .bottomLeft, area: area, window: window, windowRadius: 16), 16)
    }

    func testFarWindowIsNotFollowed() {
        let window = CGRect(x: 200, y: 200, width: 800, height: 600)
        for corner in ScreenCorner.allCases {
            XCTAssertNil(CornerFollow.radius(for: corner, area: area, window: window, windowRadius: 16))
        }
    }

    /// A window hanging off the screen isn't in the corner.
    func testWindowPastTheEdgeIsNotFollowed() {
        let window = CGRect(x: -300, y: 0, width: 900, height: 600)
        XCTAssertNil(CornerFollow.radius(for: .bottomLeft, area: area, window: window, windowRadius: 16))
    }

    func testFullScreenWindowIsSkipped() {
        let screen = CGRect(x: 0, y: 0, width: 1800, height: 1169)
        XCTAssertTrue(CornerFollow.fillsScreen(screen, screen: screen))
        XCTAssertFalse(CornerFollow.fillsScreen(area, screen: screen))
    }

    /// Accessibility's y runs down from the top of the main display.
    func testAccessibilityFramesFlipToAppKit() {
        let ax = CGRect(x: 0, y: 39, width: 1800, height: 1130)
        XCTAssertEqual(CornerFollow.appKitFrame(fromAccessibility: ax, mainDisplayHeight: 1169), CGRect(x: 0, y: 0, width: 1800, height: 1130))
    }

    // MARK: Spring

    func testSpringSettlesOnTargetWithoutOvershoot() {
        var spring = CornerSpring(28)
        spring.target = 16
        var lowest: CGFloat = 28
        for _ in 0..<120 {
            spring.step(1.0 / 120, response: 0.28)
            lowest = min(lowest, spring.value)
        }
        XCTAssertTrue(spring.isSettled)
        XCTAssertEqual(spring.value, 16)
        XCTAssertGreaterThanOrEqual(lowest, 16 - 0.05)
    }

    /// Most of the way there within its response time: quick, not sluggish.
    func testSpringIsQuick() {
        var spring = CornerSpring(28)
        spring.target = 16
        for _ in 0..<Int(0.28 * 120) { spring.step(1.0 / 120, response: 0.28) }
        XCTAssertLessThan(spring.value, 16.5)
    }

    /// Retargeting mid-flight keeps the motion continuous.
    func testSpringRetargetsWithoutJumping() {
        var spring = CornerSpring(28)
        spring.target = 16
        for _ in 0..<6 { spring.step(1.0 / 120, response: 0.28) }
        let before = spring.value
        spring.target = 28
        spring.step(1.0 / 120, response: 0.28)
        XCTAssertLessThan(abs(spring.value - before), 1)
    }

    func testLongFrameDoesNotBlowUp() {
        var spring = CornerSpring(28)
        spring.target = 0
        spring.step(5, response: 0.28)
        XCTAssertTrue(spring.value.isFinite)
        XCTAssertGreaterThanOrEqual(spring.value, -0.5)
    }

    // MARK: Settings

    /// A Rooibos setting tells its observers when it changes (a dotted key name wouldn't).
    func testSettingChangesReachObservers() {
        let changed = expectation(description: "observer called")
        changed.assertForOverFulfill = false
        let observation = Defaults.observe(.windowGlideSpeed, options: []) { _ in changed.fulfill() }
        Defaults[.windowGlideSpeed] = Defaults[.windowGlideSpeed] == .quick ? .smooth : .quick
        wait(for: [changed], timeout: 1)
        observation.invalidate()
        Defaults.reset(.windowGlideSpeed)
    }

    /// Under the menu bar and following windows, the top corners rest square and the bottom ones stay round;
    /// a window reaching a top corner still rounds it.
    func testTopCornersUnderTheBarRestSquare() {
        XCTAssertEqual(CornerFollow.restingRadius(for: .topLeft, screenRadius: 27, underMenuBar: true, following: true), 0)
        XCTAssertEqual(CornerFollow.restingRadius(for: .topRight, screenRadius: 27, underMenuBar: true, following: true), 0)
        XCTAssertEqual(CornerFollow.restingRadius(for: .bottomLeft, screenRadius: 27, underMenuBar: true, following: true), 27)
        XCTAssertEqual(CornerFollow.restingRadius(for: .topLeft, screenRadius: 27, underMenuBar: false, following: true), 27)
        XCTAssertEqual(CornerFollow.restingRadius(for: .topLeft, screenRadius: 27, underMenuBar: true, following: false), 27)
        // With the bar sliding away, they rest as the screen's own corners once it's gone.
        XCTAssertEqual(CornerFollow.restingRadius(for: .topLeft, screenRadius: 27, underMenuBar: true, following: true, barSlides: true), 27)
        XCTAssertEqual(CornerFollow.radius(for: .topLeft, area: area, window: area, windowRadius: 16), 16)
    }

    /// A settings panel over a maximized window of the same app stands in for it; a panel on its own, or
    /// over a window that reaches no corner, doesn't.
    func testASettingsPanelOverAMaximizedWindowKeepsToIt() {
        let panel = CGRect(x: 600, y: 300, width: 600, height: 500)
        let small = CGRect(x: 500, y: 200, width: 800, height: 700)
        XCTAssertEqual(CornerFollow.standIn(for: panel, among: [small, area], area: area), 1)
        XCTAssertNil(CornerFollow.standIn(for: panel, among: [small], area: area))
        XCTAssertNil(CornerFollow.standIn(for: area, among: [area], area: area))
        let elsewhere = CGRect(x: 0, y: 0, width: 500, height: 400)
        XCTAssertNil(CornerFollow.standIn(for: panel, among: [elsewhere], area: area))
        XCTAssertTrue(CornerFollow.reachesATopCorner(CGRect(x: 0, y: 0, width: 900, height: 1130), area: area))
        XCTAssertFalse(CornerFollow.reachesATopCorner(CGRect(x: 0, y: 0, width: 900, height: 900), area: area))
    }
}

final class CornerReachTests: XCTestCase {
    override func tearDown() {
        Defaults.reset(.enablePadding, .padding)
        super.tearDown()
    }

    func testReachCoversTheGapWindowsAreLeft() {
        XCTAssertEqual(CornerFollow.reach, 14)
        Defaults[.enablePadding] = true
        Defaults[.padding] = PaddingConfiguration(window: 20, externalBar: 0, top: 20, bottom: 20, right: 20, left: 20,
                                                  configureScreenPadding: false)
        XCTAssertEqual(CornerFollow.reach, 24)
    }
}
