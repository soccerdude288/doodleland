import XCTest
import UIKit
@testable import Doodleland

/// Smoke tests that double as the first real coverage. The full suite lives in
/// the other DoodlelandTests files; this one just proves the target is wired up
/// and `@testable import Doodleland` resolves.
final class SmokeTests: XCTestCase {

    func testPageLibraryHas29Pages() {
        XCTAssertEqual(PAGES.count, 29, "Expected exactly 29 built-in coloring pages")
    }

    func testStickerPoolIs12() {
        XCTAssertEqual(Theme.stickers.count, 12, "Sticker reward pool should have 12 emoji")
    }

    func testHexParsesKnownColor() {
        let c = UIColor(hex: "ff5a5a")
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(r, 1.0, accuracy: 0.01)
        XCTAssertEqual(g, 90.0 / 255.0, accuracy: 0.01)
        XCTAssertEqual(b, 90.0 / 255.0, accuracy: 0.01)
        XCTAssertEqual(a, 1.0, accuracy: 0.01)
    }
}
