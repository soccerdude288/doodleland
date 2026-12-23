import XCTest
import CoreGraphics
@testable import Doodleland

final class PageLibraryTests: XCTestCase {

    func testHas29Pages() { XCTAssertEqual(PAGES.count, 29) }

    func testUniqueIDs() {
        XCTAssertEqual(Set(PAGES.map { $0.id }).count, PAGES.count, "Page ids must be unique")
    }

    func testThemeCounts() {
        func count(_ t: String) -> Int { PAGES.filter { $0.theme == t }.count }
        XCTAssertEqual(count("animals"), 6)
        XCTAssertEqual(count("food"), 5)
        XCTAssertEqual(count("cars"), 4)
        XCTAssertEqual(count("sea"), 5)
        XCTAssertEqual(count("space"), 5)
        XCTAssertEqual(count("dinos"), 4)
    }

    func testThemeListCoversExactlyTheDataThemes() {
        let listThemes = Set(THEME_LIST.map { $0.id }).subtracting(["all"])
        let dataThemes = Set(PAGES.map { $0.theme })
        XCTAssertEqual(listThemes, dataThemes)
    }

    func testEveryPageHasValidGeometry() {
        for page in PAGES {
            XCTAssertGreaterThan(page.w, 0, "\(page.id) width")
            XCTAssertGreaterThan(page.h, 0, "\(page.id) height")
            XCTAssertFalse(page.name.isEmpty, "\(page.id) name")
            XCTAssertFalse(page.regions.isEmpty, "\(page.id) must have >=1 fillable region")
            var idsInPage = Set<String>()
            for region in page.regions {
                XCTAssertFalse(region.id.isEmpty, "\(page.id) empty region id")
                XCTAssertTrue(idsInPage.insert(region.id).inserted, "\(page.id) dup region id \(region.id)")
                let path = region.prim.cgPath()
                XCTAssertFalse(path.isEmpty, "\(page.id)/\(region.id) empty path")
                let b = path.boundingBoxOfPath
                XCTAssertFalse(b.isNull || b.isInfinite, "\(page.id)/\(region.id) bbox not finite")
                XCTAssertGreaterThan(b.width * b.height, 0, "\(page.id)/\(region.id) zero-area")
            }
            for d in page.decor { _ = d.prim.cgPath() }
        }
    }

    func testBuiltInPagesAreVectorNotRaster() {
        for page in PAGES { XCTAssertNil(page.bg, "\(page.id) should be a vector page (bg nil)") }
    }
}
