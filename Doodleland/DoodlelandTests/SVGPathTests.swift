import XCTest
import CoreGraphics
@testable import Doodleland

final class SVGPathTests: XCTestCase {

    private func parse(_ d: String) -> CGPath { SVGPath.parse(d) }

    func testMoveLineClosedSquare() {
        let p = parse("M0 0 L10 0 L10 10 L0 10 Z")
        XCTAssertFalse(p.isEmpty)
        XCTAssertTrue(p.contains(CGPoint(x: 5, y: 5)))
        XCTAssertFalse(p.contains(CGPoint(x: 20, y: 20)))
        let b = p.boundingBoxOfPath
        XCTAssertEqual(b.minX, 0, accuracy: 0.001)
        XCTAssertEqual(b.minY, 0, accuracy: 0.001)
        XCTAssertEqual(b.width, 10, accuracy: 0.001)
        XCTAssertEqual(b.height, 10, accuracy: 0.001)
    }

    func testRelativeCommands() {
        let p = parse("m0 0 l10 0 l0 10 l-10 0 z")
        XCTAssertTrue(p.contains(CGPoint(x: 5, y: 5)))
        XCTAssertFalse(p.contains(CGPoint(x: -5, y: 5)))
    }

    func testHorizontalVertical() {
        let p = parse("M0 0 H10 V10 H0 Z")
        XCTAssertTrue(p.contains(CGPoint(x: 5, y: 5)))
        let b = p.boundingBoxOfPath
        XCTAssertEqual(b.width, 10, accuracy: 0.001)
        XCTAssertEqual(b.height, 10, accuracy: 0.001)
    }

    func testImplicitLineTosAfterMove() {
        let p = parse("M0 0 10 0 10 10 Z")
        XCTAssertFalse(p.isEmpty)
        XCTAssertTrue(p.contains(CGPoint(x: 7, y: 3)))
        XCTAssertFalse(p.contains(CGPoint(x: 2, y: 8)))
    }

    func testCubicAndSmooth() {
        let p = parse("M0 0 C0 10 10 10 10 0 S20 -10 20 0 Z")
        XCTAssertFalse(p.isEmpty)
        XCTAssertGreaterThan(p.boundingBoxOfPath.width, 0)
    }

    func testQuadAndSmoothT() {
        let p = parse("M0 0 Q5 10 10 0 T20 0")
        XCTAssertFalse(p.isEmpty)
        XCTAssertGreaterThanOrEqual(p.boundingBoxOfPath.width, 19)
    }

    func testFullCircleViaArcs() {
        let p = parse("M10 0 A10 10 0 1 1 -10 0 A10 10 0 1 1 10 0 Z")
        XCTAssertFalse(p.isEmpty)
        XCTAssertTrue(p.contains(CGPoint(x: 0, y: 0)))
        XCTAssertFalse(p.contains(CGPoint(x: 100, y: 100)))
        let b = p.boundingBoxOfPath
        XCTAssertEqual(b.width, 20, accuracy: 1.0)
        XCTAssertEqual(b.height, 20, accuracy: 1.0)
    }

    func testArcWithRotationNonEmpty() {
        let p = parse("M0 0 A20 10 45 0 1 40 0 Z")
        XCTAssertFalse(p.isEmpty)
        XCTAssertFalse(p.boundingBoxOfPath.isNull)
    }

    func testEmptyAndGarbageAreSafe() {
        XCTAssertTrue(parse("").isEmpty)
        _ = parse("Z")
        _ = parse("M5 5")
        XCTAssertFalse(parse("M5 5 L6 6").isEmpty)
    }

    func testRealMoonPathParses() {
        let p = parse("M252 60 A138 138 0 1 0 252 316 A106 106 0 1 1 252 60 Z")
        XCTAssertFalse(p.isEmpty)
        let b = p.boundingBoxOfPath
        XCTAssertFalse(b.isNull || b.isInfinite)
        XCTAssertGreaterThan(b.width, 50)
    }
}
