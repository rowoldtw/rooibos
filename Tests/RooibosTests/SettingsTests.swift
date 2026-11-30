import Defaults
import XCTest
@testable import Rooibos

@MainActor
final class SettingsTests: XCTestCase {
    override func tearDown() {
        Defaults.reset(.cornersBottom, .cornersTopPlacement, .cornersFollowWindows, .menuBarSlidesAway)
        super.tearDown()
    }

    func testDefaultsAreRooibosOneLook() {
        let config = CornersConfig.current
        XCTAssertTrue(config.bottomCorners)
        XCTAssertEqual(config.topPlacement, .underMenuBar)
        XCTAssertTrue(config.followWindows)
        XCTAssertTrue(MenuBarRetract.applies(trusted: true))
    }

    func testCornersFollowTheirSettings() {
        Defaults[.cornersBottom] = false
        Defaults[.cornersTopPlacement] = .off
        Defaults[.cornersFollowWindows] = false
        let config = CornersConfig.current
        XCTAssertFalse(config.bottomCorners)
        XCTAssertEqual(config.topPlacement, .off)
        XCTAssertFalse(config.followWindows)
    }

    func testBarStaysWhenSlidingIsOff() {
        Defaults[.menuBarSlidesAway] = false
        XCTAssertFalse(MenuBarRetract.applies(trusted: true))
    }

    func testBarStaysWhenWindowsAreNotFollowed() {
        Defaults[.cornersFollowWindows] = false
        XCTAssertFalse(MenuBarRetract.applies(trusted: true))
    }

    func testBarStaysWithoutAccessibility() {
        XCTAssertFalse(MenuBarRetract.applies(trusted: false))
    }
}
