import XCTest
@testable import Doodleland

final class FloodFillTests: XCTestCase {

    func testFillsAllWhenNoBarrier() {
        let lum = [UInt8](repeating: 255, count: 16)
        let m = FloodFill.mask(lum: lum, width: 4, height: 4, start: 0)
        XCTAssertEqual(m.filter { $0 }.count, 16)
    }

    func testStartOnBarrierFillsNothing() {
        var lum = [UInt8](repeating: 255, count: 16)
        lum[5] = 0
        let m = FloodFill.mask(lum: lum, width: 4, height: 4, start: 5)
        XCTAssertEqual(m.filter { $0 }.count, 0)
    }

    func testBarrierColumnStopsFill() {
        let w = 5, h = 5
        var lum = [UInt8](repeating: 255, count: w * h)
        for y in 0..<h { lum[y * w + 2] = 0 }
        let m = FloodFill.mask(lum: lum, width: w, height: h, start: 0)
        XCTAssertEqual(m.filter { $0 }.count, 10)
        XCTAssertFalse(m[0 * w + 3])
        XCTAssertFalse(m[4 * w + 4])
        XCTAssertFalse(m[2])
    }

    func testNoRowWraparound() {
        let w = 3, h = 2
        var lum = [UInt8](repeating: 255, count: w * h)
        lum[1] = 0; lum[1 + w] = 0
        let m = FloodFill.mask(lum: lum, width: w, height: h, start: 0)
        XCTAssertTrue(m[0]); XCTAssertTrue(m[w])
        XCTAssertFalse(m[2]); XCTAssertFalse(m[2 + w])
        XCTAssertEqual(m.filter { $0 }.count, 2)
    }

    func testOutOfRangeStartIsSafe() {
        let lum = [UInt8](repeating: 255, count: 9)
        XCTAssertEqual(FloodFill.mask(lum: lum, width: 3, height: 3, start: -1).filter { $0 }.count, 0)
        XCTAssertEqual(FloodFill.mask(lum: lum, width: 3, height: 3, start: 99).filter { $0 }.count, 0)
    }
}
