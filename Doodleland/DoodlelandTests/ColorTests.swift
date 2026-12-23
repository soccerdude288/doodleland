import XCTest
import UIKit
@testable import Doodleland

final class ColorTests: XCTestCase {

    private func rgba(_ c: UIColor) -> (CGFloat, CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b, a)
    }

    func testPaletteHas12IncludingBlackAndWhite() {
        XCTAssertEqual(Theme.palette.count, 12)
        XCTAssertTrue(Theme.palette.contains("ffffff"))
        XCTAssertTrue(Theme.palette.contains("2b2b2b"))
    }

    func testTintsCount() { XCTAssertEqual(Theme.tints.count, 8) }

    func testHexSixDigit() {
        let (r, g, b, a) = rgba(UIColor(hex: "7ed957"))
        XCTAssertEqual(r, 126.0/255.0, accuracy: 0.01)
        XCTAssertEqual(g, 217.0/255.0, accuracy: 0.01)
        XCTAssertEqual(b, 87.0/255.0, accuracy: 0.01)
        XCTAssertEqual(a, 1, accuracy: 0.01)
    }

    func testHexThreeDigitExpands() {
        let (r, g, b, _) = rgba(UIColor(hex: "f00"))
        XCTAssertEqual(r, 1, accuracy: 0.01)
        XCTAssertEqual(g, 0, accuracy: 0.01)
        XCTAssertEqual(b, 0, accuracy: 0.01)
    }

    func testHexHashPrefixIgnored() {
        let a = rgba(UIColor(hex: "#4aa8ff"))
        let b = rgba(UIColor(hex: "4aa8ff"))
        XCTAssertEqual(a.0, b.0, accuracy: 0.001)
        XCTAssertEqual(a.1, b.1, accuracy: 0.001)
        XCTAssertEqual(a.2, b.2, accuracy: 0.001)
    }

    func testIsApproxWhite() {
        XCTAssertTrue(UIColor(hex: "ffffff").isApproxWhite)
        XCTAssertTrue(UIColor.white.isApproxWhite)
        XCTAssertFalse(UIColor(hex: "ff5a5a").isApproxWhite)
        XCTAssertFalse(UIColor(hex: "2b2b2b").isApproxWhite)
    }

    func testEveryPaletteColorHasAVoiceOverName() {
        for hex in Theme.palette {
            XCTAssertNotEqual(Theme.colorName(hex), "Color", "missing VoiceOver name for \(hex)")
        }
    }
}
