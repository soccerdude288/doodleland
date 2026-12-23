import XCTest
import UIKit
@testable import Doodleland

/// Overlapping shapes must NOT double-claim boundary pixels. The Little-mode
/// brush clip is a rasterised mask = started region MINUS every region stacked on top of
/// it (higher index) that overlaps it, so the TOP-MOST region owns each shared pixel.
final class RegionClipTests: XCTestCase {

    /// Build the clip mask at 1:1 (identity transform, row 0 = top) so viewBox == pixel.
    private func mask(_ regions: [(id: String, path: CGPath)], _ startedId: String,
                      _ w: Int, _ h: Int) -> [Bool]? {
        RegionClip.maskBytes(regions: regions, startedId: startedId, width: w, height: h,
                             applyTransform: { _ in }).map { $0.map { $0 > 127 } }
    }
    private func area(_ m: [Bool]) -> Int { m.filter { $0 }.count }
    private func covers(_ m: [Bool], _ x: Int, _ y: Int, _ w: Int) -> Bool {
        let i = y * w + x
        return i >= 0 && i < m.count && m[i]
    }
    /// Reference area of a path filled at 1:1.
    private func pathArea(_ p: CGPath, _ w: Int, _ h: Int) -> Int {
        var px = [UInt8](repeating: 0, count: w * h)
        px.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
            c.setFillColor(CGColor(gray: 1, alpha: 1)); c.addPath(p); c.fillPath(using: .winding)
        }
        return px.filter { $0 > 127 }.count
    }

    func testHeadClipPunchesInnerRegionHoles() {
        let cat = PAGES.first { $0.id == "cat" }!
        let regions = cat.regions.map { (id: $0.id, path: $0.prim.cgPath()) }
        let w = Int(cat.w), h = Int(cat.h)
        guard let composite = mask(regions, "head", w, h) else { return XCTFail("no head clip mask") }
        let headOnly = regions.first { $0.id == "head" }!.path
        let aHead = pathArea(headOnly, w, h)
        let aComposite = area(composite)
        XCTAssertGreaterThan(aHead, 0)
        XCTAssertLessThan(aComposite, aHead, "composite must remove inner-region (eyes/nose) + overlapping-ear area")
        XCTAssertGreaterThan(aHead - aComposite, 800, "holes should remove a meaningful area")
    }

    func testEyeClipHasNoHoles() {
        // Tapping an eye -> clip equals the bare eye (nothing drawn on top of it).
        let cat = PAGES.first { $0.id == "cat" }!
        let regions = cat.regions.map { (id: $0.id, path: $0.prim.cgPath()) }
        let w = Int(cat.w), h = Int(cat.h)
        guard let eye = mask(regions, "eyeL", w, h) else { return XCTFail("no eye clip mask") }
        let eyeOnly = regions.first { $0.id == "eyeL" }!.path
        XCTAssertEqual(area(eye), pathArea(eyeOnly, w, h), accuracy: 4,
                       "eye clip should equal the bare eye (no holes)")
    }

    func testOverlappingHigherIDsIsTopMostOnly() {
        // earL(0), earR(1), head(2), innerL(3)... ; head sits over both ears, ears don't
        // overlap each other. Subtracted set for earL = the higher regions overlapping it.
        let cat = PAGES.first { $0.id == "cat" }!
        let regions = cat.regions.map { (id: $0.id, path: $0.prim.cgPath()) }
        let earLSubs = RegionClip.overlappingHigherIDs(regions: regions, startedId: "earL")
        XCTAssertTrue(earLSubs.contains("head"), "the head (drawn on top) must be subtracted from the ear clip")
        XCTAssertFalse(earLSubs.contains("earR"), "the other ear does not overlap and must NOT be subtracted")
        // The top-most region (nose, last) has nothing above it.
        XCTAssertTrue(RegionClip.overlappingHigherIDs(regions: regions, startedId: "nose").isEmpty)
    }

    // MARK: - synthetic overlap: top-most region owns the overlap pixel.

    func testOverlapBelongsOnlyToTopMostRegion() {
        let w = 200, h = 200
        let bottom = CGPath(ellipseIn: CGRect(x: 30, y: 60, width: 100, height: 100), transform: nil)
        let top    = CGPath(ellipseIn: CGRect(x: 90, y: 60, width: 100, height: 100), transform: nil)
        let regions: [(id: String, path: CGPath)] = [("bottom", bottom), ("top", top)]

        guard let bottomClip = mask(regions, "bottom", w, h),
              let topClip = mask(regions, "top", w, h) else { return XCTFail("no clip masks") }

        let overlapPt = CGPoint(x: 110, y: 110)
        XCTAssertTrue(bottom.contains(overlapPt) && top.contains(overlapPt), "test point must be in the overlap")
        XCTAssertFalse(covers(bottomClip, 110, 110, w),
                       "bottom must NOT own the overlap — the top region is stacked on it")
        XCTAssertTrue(covers(topClip, 110, 110, w), "top region owns the whole overlap")

        // Bottom's own exclusive area (far left, only in `bottom`) stays paintable.
        XCTAssertTrue(bottom.contains(CGPoint(x: 45, y: 110)) && !top.contains(CGPoint(x: 45, y: 110)))
        XCTAssertTrue(covers(bottomClip, 45, 110, w), "bottom's non-overlapping area is still paintable")

        XCTAssertLessThan(area(bottomClip), pathArea(bottom, w, h), "bottom clip loses the overlap wedge")
        XCTAssertEqual(area(topClip), pathArea(top, w, h), accuracy: 4, "top clip equals its bare path")
    }

    /// The real "ear overlapping face" case: cat earL precedes head, so the head is drawn
    /// ON TOP of the ear base. Starting a stroke in the EAR must not let paint reach the
    /// ear∩head wedge (owned by head); starting in the HEAD must not reach the ear area
    /// OUTSIDE the head (the even-odd version failed exactly this).
    func testEarOverHeadOwnership() {
        let cat = PAGES.first { $0.id == "cat" }!
        let regions = cat.regions.map { (id: $0.id, path: $0.prim.cgPath()) }
        let w = Int(cat.w), h = Int(cat.h)
        let earL = regions.first { $0.id == "earL" }!.path
        let head = regions.first { $0.id == "head" }!.path

        // Points computed offline against earL=[[88,130],[70,28],[168,108]], head=circle(180,210,122).
        let wedgePt = CGPoint(x: 150, y: 100)   // in BOTH ear and head (the overlap)
        XCTAssertTrue(earL.contains(wedgePt) && head.contains(wedgePt))

        guard let earClip = mask(regions, "earL", w, h),
              let headClip = mask(regions, "head", w, h) else { return XCTFail("no clip masks") }

        // head is higher-index than earL -> head owns the wedge.
        XCTAssertFalse(covers(earClip, 150, 100, w),
                       "starting in the EAR must NOT paint the ear∩head wedge (head owns it)")
        XCTAssertTrue(covers(headClip, 150, 100, w), "the head clip DOES cover the wedge it owns")

        // The head clip must contain NO pixel that lies outside the head outline. (Even-odd
        // parity wrongly flooded the ear's spilled-out area into the head; rasterised
        // subtraction must keep the head clip strictly within the head.) Area-based so it is
        // robust to the ear triangle being too thin to land a single solid pixel on.
        let headRef = pathArea(head, w, h)
        XCTAssertLessThanOrEqual(area(headClip), headRef,
                                 "head clip must never exceed the head outline (no ear spill)")

        // The ear clip keeps the ear's own exclusive area: it equals the bare ear minus the
        // ear∩head wedge, so it is strictly smaller than the bare ear but still non-trivial.
        let earRef = pathArea(earL, w, h)
        XCTAssertLessThan(area(earClip), earRef, "ear clip drops the wedge owned by the head")
        XCTAssertGreaterThan(area(earClip), earRef / 3, "ear keeps its own exclusive area")
    }

    // MARK: - Colourable paper (page minus the shapes).

    private func paperMask(_ regions: [(id: String, path: CGPath)], _ w: Int, _ h: Int) -> [Bool] {
        RegionClip.paperMaskBytes(regions: regions, pageW: CGFloat(w), pageH: CGFloat(h),
                                  width: w, height: h, applyTransform: { _ in })!.map { $0 > 127 }
    }

    /// A point OUTSIDE all shapes maps to the paper, not to any region (so a tap there must
    /// be handled as a paper fill, never as a region fill).
    func testPointOutsideAllShapesIsNotInAnyRegion() {
        let cat = PAGES.first { $0.id == "cat" }!
        let regions = cat.regions.map { (id: $0.id, path: $0.prim.cgPath()) }
        let corner = CGPoint(x: 8, y: 8)   // top-left corner, far from the kitty
        for (_, path) in regions { XCTAssertFalse(path.contains(corner)) }
    }

    /// The paper mask covers bare paper but NOT the inside of a shape — paper paint stays
    /// out of the shapes, and a shape's interior is still owned by the shape.
    func testPaperMaskExcludesShapeInteriors() {
        let cat = PAGES.first { $0.id == "cat" }!
        let regions = cat.regions.map { (id: $0.id, path: $0.prim.cgPath()) }
        let w = Int(cat.w), h = Int(cat.h)
        let paper = paperMask(regions, w, h)

        // A corner pixel is bare paper -> paper mask ON.
        XCTAssertTrue(covers(paper, 8, 8, w), "the page corner is colourable paper")
        // The head centre is inside a shape -> paper mask OFF (paper can't bleed into it).
        let head = regions.first { $0.id == "head" }!.path
        XCTAssertTrue(head.contains(CGPoint(x: 180, y: 210)))
        XCTAssertFalse(covers(paper, 180, 210, w), "paper mask must exclude the shape interiors")

        // Paper + every region's bare area together should roughly tile the page.
        let paperArea = area(paper)
        XCTAssertGreaterThan(paperArea, 0, "there is paper to colour")
        XCTAssertLessThan(paperArea, w * h, "the shapes occupy some of the page")
    }
}
