import XCTest
import UIKit
@testable import Doodleland

final class ProgressTests: XCTestCase {

    func testColoredCountUnionOfPaintedAndFills() {
        let painted: Set<String> = ["a"]
        let fills: [String: UIColor] = ["b": UIColor(hex: "ff5a5a")]
        XCTAssertEqual(ColoringProgress.coloredCount(painted: painted, fills: fills), 2)
    }

    func testWhiteFillDoesNotCount() {
        let fills: [String: UIColor] = ["c": UIColor(hex: "ffffff")]
        XCTAssertEqual(ColoringProgress.coloredCount(painted: [], fills: fills), 0)
    }

    func testPaintedAndFilledSameRegionCountedOnce() {
        let painted: Set<String> = ["a"]
        let fills: [String: UIColor] = ["a": UIColor(hex: "4aa8ff")]
        XCTAssertEqual(ColoringProgress.coloredCount(painted: painted, fills: fills), 1)
    }

    func testPercent() {
        XCTAssertEqual(ColoringProgress.percent(colored: 2, total: 4), 50)
        XCTAssertEqual(ColoringProgress.percent(colored: 4, total: 4), 100)
        XCTAssertEqual(ColoringProgress.percent(colored: 0, total: 8), 0)
        XCTAssertEqual(ColoringProgress.percent(colored: 1, total: 0), 0)
    }

    func testCompletionFiresExactlyOnce() {
        XCTAssertTrue(Completion.shouldFire(pct: 100, alreadyFinished: false))
        XCTAssertFalse(Completion.shouldFire(pct: 100, alreadyFinished: true))
        XCTAssertFalse(Completion.shouldFire(pct: 99, alreadyFinished: false))
    }

    // MARK: - Coverage gate + kid-friendly page completion.

    /// A single dab (one brush footprint) into a real region must NOT cross the coverage
    /// bar, so the region does not count as coloured and the page can't celebrate yet.
    func testSingleDabDoesNotColorRegion() {
        var cov = RegionCoverage(regionArea: ["a": 10_000])   // a sizeable region
        let footprint: CGFloat = 24 * 24                      // one marker dab ≈ 576 px²
        cov.add(footprint, to: "a")
        XCTAssertLessThan(cov.fraction("a"), RegionCoverage.paintedThreshold)
        XCTAssertFalse(cov.isColored("a"), "one dab is far below the coverage bar")
    }

    /// Substantial scribbling (several stroke batches accruing ≥ the threshold fraction)
    /// DOES count. NOTE: each add() is capped to `maxPerAddFraction` of the region,
    /// so it takes more than one batch — exactly like a child filling a shape in.
    func testSubstantialCoverageColorsRegion() {
        var cov = RegionCoverage(regionArea: ["a": 10_000])
        // One huge batch alone is capped (0.25 of 10_000 = 2_500), so it can't cross the bar.
        cov.add(6_000, to: "a")
        XCTAssertLessThan(cov.fraction("a"), RegionCoverage.paintedThreshold, "one batch is capped, below the bar")
        // A few more scribble batches push it over.
        cov.add(6_000, to: "a"); cov.add(6_000, to: "a")
        XCTAssertGreaterThanOrEqual(cov.fraction("a"), RegionCoverage.paintedThreshold)
        XCTAssertTrue(cov.isColored("a"))
    }

    // MARK: - H1: a single dab can't clear a SMALL region (real region areas).

    /// Real small-region areas from the cat page. ONE touch-down dab contributes a full
    /// brush-footprint square (area ≈ 256–576 px² for a 16–24px brush). Without the per-add
    /// cap that single square was 50–270% of a nose/eye region and instantly cleared it.
    func testSingleDabBelowBarOnTinyNoseRegion() {
        var cov = RegionCoverage(regionArea: ["nose": 280])   // a real nose-sized region
        cov.add(24 * 24, to: "nose")                          // one fat marker dab ≈ 576 px²
        XCTAssertLessThan(cov.fraction("nose"), RegionCoverage.paintedThreshold,
                          "a single dab must NOT instantly clear a tiny region")
        XCTAssertFalse(cov.isColored("nose"))
    }

    func testSingleDabBelowBarOnInnerEyeRegion() {
        var cov = RegionCoverage(regionArea: ["eye": 1_500])  // eyes / inner regions
        cov.add(16 * 16, to: "eye")                           // one crayon dab ≈ 256 px²
        XCTAssertLessThan(cov.fraction("eye"), RegionCoverage.paintedThreshold)
        XCTAssertFalse(cov.isColored("eye"), "one dab on an inner region stays below the bar")
    }

    /// It must take MULTIPLE dabs to cross the bar on a tiny region — matching real colouring.
    func testMultipleDabsNeededToClearTinyRegion() {
        var cov = RegionCoverage(regionArea: ["nose": 280])
        let dab: CGFloat = 24 * 24
        cov.add(dab, to: "nose")
        XCTAssertFalse(cov.isColored("nose"), "1 dab: not colored")
        cov.add(dab, to: "nose")
        XCTAssertFalse(cov.isColored("nose"), "2 dabs: still not colored (cap = 0.25/dab)")
        cov.add(dab, to: "nose"); cov.add(dab, to: "nose")
        XCTAssertTrue(cov.isColored("nose"), "after several dabs the tiny region is colored")
        XCTAssertLessThanOrEqual(cov.fraction("nose"), 1.0, "coverage never exceeds 100%")
    }

    /// Large regions are unaffected: one footprint there is a tiny fraction, but a real
    /// scribble (many coalesced move-segments in a batch) still accrues sensibly.
    func testLargeRegionStillFillsWithRealScribbling() {
        var cov = RegionCoverage(regionArea: ["body": 50_000])
        // A few back-and-forth scribble batches, each well under the per-add cap of 12_500.
        for _ in 0..<6 { cov.add(10_000, to: "body") }   // capped to 12_500/batch; 6*… clamps to area
        XCTAssertTrue(cov.isColored("body"), "real scribbling still fills a large region")
        XCTAssertEqual(cov.fraction("body"), 1.0, accuracy: 0.0001, "and is clamped to 100%")
    }

    func testCoverageIsClampedToRegionArea() {
        var cov = RegionCoverage(regionArea: ["a": 1_000])
        // Each add is capped to 0.25 of the area (H1), so repeated wild over-paint accrues but
        // the running total still clamps to 100% — it can never exceed the region's area.
        for _ in 0..<10 { cov.add(50_000, to: "a") }
        XCTAssertEqual(cov.fraction("a"), 1.0, accuracy: 0.0001, "coverage can't exceed 100%")
    }

    func testEraserResetsCoverage() {
        var cov = RegionCoverage(regionArea: ["a": 1_000])
        // A few scribble batches cross the bar (each add is capped to 0.25 of the area, H1).
        for _ in 0..<3 { cov.add(500, to: "a") }
        XCTAssertTrue(cov.isColored("a"))
        cov.reset("a")
        XCTAssertFalse(cov.isColored("a"), "erasing a region drops it back below the bar")
        XCTAssertEqual(cov.fraction("a"), 0)
    }

    /// A single dab does not complete a MULTI-region page; colouring all regions does.
    func testSingleDabDoesNotCompleteMultiRegionPage() {
        // Cat-like 8-region page: one region coloured (one dab) is nowhere near complete.
        XCTAssertFalse(Completion.pageComplete(coloredCount: 1, total: 8))
        XCTAssertFalse(Completion.pageComplete(coloredCount: 6, total: 8), "6/8 = 75% < 85%")
        XCTAssertTrue(Completion.pageComplete(coloredCount: 7, total: 8), "7/8 ≥ ceil(0.85*8)=7 → done")
        XCTAssertTrue(Completion.pageComplete(coloredCount: 8, total: 8))
    }

    /// Small pages (≤3 regions) must be FULLY coloured — one dab on a 2-region page (the
    /// Apple/Watermelon case that regressed) does not complete it; both regions does.
    func testSmallPageNeedsAllRegions() {
        XCTAssertFalse(Completion.pageComplete(coloredCount: 1, total: 2), "one of two regions ≠ done")
        XCTAssertTrue(Completion.pageComplete(coloredCount: 2, total: 2))
        XCTAssertFalse(Completion.pageComplete(coloredCount: 0, total: 1))
        XCTAssertTrue(Completion.pageComplete(coloredCount: 1, total: 1), "single-region page: that region")
    }

    // MARK: - Unreachable (zero-clip-area) regions don't block completion.

    /// A fully-occluded region (≈0 clip area) can never be brush-coloured, so it must be
    /// EXCLUDED from the total — otherwise the page could be impossible to complete.
    func testUnreachableRegionExcludedFromCompletion() {
        // 4 regions but one is fully occluded (0 area). Reachable total = 3 → ≤3 rule: all 3.
        let areas: [String: CGFloat] = ["a": 1_000, "b": 1_000, "c": 1_000, "occluded": 0]
        XCTAssertFalse(Completion.pageComplete(coloredCount: 2, regionAreas: areas), "2 of 3 reachable ≠ done")
        XCTAssertTrue(Completion.pageComplete(coloredCount: 3, regionAreas: areas),
                      "colouring the 3 reachable regions completes the page (the occluded one is ignored)")
        // Without the guard (counting all 4 -> 85% rule -> ceil(0.85*4)=4) this would need 4 and
        // could never complete, since the 4th region is unreachable.
        XCTAssertFalse(Completion.pageComplete(coloredCount: 3, total: 4), "raw count rule would wrongly need 4")
    }

    /// A BUCKET-FILL counts immediately (fills the whole region), independent of coverage.
    func testBucketFillCountsImmediately() {
        let fills: [String: UIColor] = ["a": UIColor(hex: "ff5a5a"), "b": UIColor(hex: "4aa8ff")]
        // coloredCount counts non-white fills with no coverage involved.
        XCTAssertEqual(ColoringProgress.coloredCount(painted: [], fills: fills), 2)
        XCTAssertTrue(Completion.pageComplete(coloredCount: 2, total: 2), "two bucket-fills complete a 2-region page")
    }
}
