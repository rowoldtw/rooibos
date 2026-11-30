//
//  CornersTests.swift
//  Rooibos
//

import XCTest

@testable import Rooibos

final class CornersTests: XCTestCase {
    func testExtentGrowsWithSmoothing() {
        XCTAssertEqual(CornerShape.extent(radius: 27, smoothing: 0), 27, accuracy: 1e-9)
        XCTAssertEqual(CornerShape.extent(radius: 27, smoothing: 0.57), 27 * 1.57, accuracy: 1e-9)
    }

    /// The mask fills the corner square from the corner point out to the curve, and never past `extent`.
    func testMaskStaysInsideTheCornerSquare() {
        for smoothing in [0, 0.3, 0.57, 1] as [CGFloat] {
            let side = CornerShape.extent(radius: 27, smoothing: smoothing)
            let box = CornerShape.mask(radius: 27, smoothing: smoothing).boundingBoxOfPath
            XCTAssertEqual(box.minX, 0, accuracy: 0.01, "smoothing \(smoothing)")
            XCTAssertEqual(box.minY, 0, accuracy: 0.01, "smoothing \(smoothing)")
            XCTAssertLessThanOrEqual(box.maxX, side + 0.01, "smoothing \(smoothing)")
            XCTAssertLessThanOrEqual(box.maxY, side + 0.01, "smoothing \(smoothing)")
        }
    }

    /// The corner point itself is covered (black) and the far side of the curve isn't.
    func testMaskCoversTheCornerOnly() {
        let mask = CornerShape.mask(radius: 27, smoothing: 0.57)
        XCTAssertTrue(mask.contains(CGPoint(x: 1, y: 1)))
        XCTAssertFalse(mask.contains(CGPoint(x: 20, y: 20)))
    }

    /// With no smoothing the curve is a circular arc: its midpoint sits r(1 - 1/√2) from each edge.
    func testCircularArcMidpoint() {
        let r: CGFloat = 20
        let inset = r * (1 - 1 / 2.squareRoot())
        let mask = CornerShape.mask(radius: r, smoothing: 0)
        XCTAssertTrue(mask.contains(CGPoint(x: inset - 0.3, y: inset - 0.3)))
        XCTAssertFalse(mask.contains(CGPoint(x: inset + 0.3, y: inset + 0.3)))
    }

    func testCornerFramesSitInTheirCorners() {
        let screen = NSRect(x: 100, y: 50, width: 1512, height: 982)
        XCTAssertEqual(CornersOverlay.frame(for: .bottomLeft, in: screen, side: 43).origin, CGPoint(x: 100, y: 50))
        XCTAssertEqual(CornersOverlay.frame(for: .bottomRight, in: screen, side: 43).origin, CGPoint(x: 1569, y: 50))
        XCTAssertEqual(CornersOverlay.frame(for: .topLeft, in: screen, side: 43).origin, CGPoint(x: 100, y: 989))
        XCTAssertEqual(CornersOverlay.frame(for: .topRight, in: screen, side: 43).origin, CGPoint(x: 1569, y: 989))
    }

    /// The corners sit above screen-saver-level windows, so nothing covers them.
    func testCornersSitAboveScreenSaverWindows() {
        XCTAssertGreaterThan(CornersOverlay.windowLevel.rawValue, NSWindow.Level.screenSaver.rawValue)
    }
}

final class TuckAnnouncementTests: XCTestCase {
    func testReadsTheTuckedCorner() {
        let tuck = TuckAnnouncement.parse(["display": NSNumber(value: 1), "corner": "bottom-right", "pid": NSNumber(value: 42),
                                           "r": NSNumber(value: 1), "g": NSNumber(value: 0), "b": NSNumber(value: 0), "peek": NSNumber(value: true)])
        XCTAssertEqual(tuck?.display, 1)
        XCTAssertEqual(tuck?.corner, .bottomRight)
        XCTAssertEqual(tuck?.pid, 42)
        XCTAssertEqual(tuck?.color.redComponent, 1)
        XCTAssertEqual(tuck?.peek, true)
    }

    func testNoCornerMeansNoneTaken() {
        XCTAssertNil(TuckAnnouncement.parse(["display": NSNumber(value: 1), "corner": ""]))
        XCTAssertNil(TuckAnnouncement.parse(nil))
    }
}
