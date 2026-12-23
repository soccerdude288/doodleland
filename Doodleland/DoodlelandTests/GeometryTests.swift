import XCTest
import CoreGraphics
@testable import Doodleland

final class GeometryTests: XCTestCase {

    func testCircle() {
        let p = Prim.circle(cx: 50, cy: 50, r: 20).cgPath()
        XCTAssertTrue(p.contains(CGPoint(x: 50, y: 50)))
        XCTAssertFalse(p.contains(CGPoint(x: 90, y: 50)))
        let b = p.boundingBoxOfPath
        XCTAssertEqual(b.midX, 50, accuracy: 0.5)
        XCTAssertEqual(b.width, 40, accuracy: 1.0)
    }

    func testRoundedRect() {
        let p = Prim.rect(x: 0, y: 0, w: 100, h: 50, rx: 10).cgPath()
        XCTAssertTrue(p.contains(CGPoint(x: 50, y: 25)))
        XCTAssertFalse(p.contains(CGPoint(x: 200, y: 25)))
        let b = p.boundingBoxOfPath
        XCTAssertEqual(b.width, 100, accuracy: 0.5)
        XCTAssertEqual(b.height, 50, accuracy: 0.5)
    }

    func testRectCornerRadiusClamped() {
        let p = Prim.rect(x: 0, y: 0, w: 20, h: 10, rx: 999).cgPath()
        XCTAssertFalse(p.isEmpty)
        XCTAssertTrue(p.contains(CGPoint(x: 10, y: 5)))
    }

    func testEllipseRotationContainsCenter() {
        let p = Prim.ellipse(cx: 50, cy: 50, rx: 40, ry: 10, rot: 90).cgPath()
        XCTAssertTrue(p.contains(CGPoint(x: 50, y: 50)))
        XCTAssertTrue(p.contains(CGPoint(x: 50, y: 75)))
        XCTAssertFalse(p.contains(CGPoint(x: 85, y: 50)))
    }

    func testPolygonClosed() {
        let p = Prim.poly([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 5, y: 10)]).cgPath()
        XCTAssertTrue(p.contains(CGPoint(x: 5, y: 3)))
        XCTAssertFalse(p.contains(CGPoint(x: 9, y: 9)))
    }

    func testStarPointsGeometry() {
        let prim = starPoints(cx: 100, cy: 100, n: 5, ro: 50, ri: 20)
        guard case let .poly(pts) = prim else { return XCTFail("starPoints should be a poly") }
        XCTAssertEqual(pts.count, 10)
        for pt in pts {
            let d = hypot(pt.x - 100, pt.y - 100)
            XCTAssertLessThanOrEqual(d, 50.001)
            XCTAssertGreaterThanOrEqual(d, 19.999)
        }
    }
}
