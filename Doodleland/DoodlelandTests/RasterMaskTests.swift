import XCTest
import UIKit
@testable import Doodleland

/// Verifies the raster "stay in the lines" pipeline: build a luminance map from a
/// page's line-art exactly as the engine does, flood from inside a region, and check
/// the flood is BOUNDED (not the whole image) and that a mask image can be built.
final class RasterMaskTests: XCTestCase {

    func testRasterFloodBoundsOnLineArt() {
        let cat = PAGES.first { $0.id == "cat" }!
        let img = cat.lineArtImage()
        guard let cg = img.cgImage else { return XCTFail("no cgImage") }
        let sc: CGFloat = 1.5
        let w = Int(cat.w * sc), h = Int(cat.h * sc)

        // Replicate buildBgLum
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        rgba.withUnsafeMutableBytes { raw in
            let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                              bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var lum = [UInt8](repeating: 255, count: w * h)
        for i in 0..<(w * h) {
            let o = i * 4
            let r = Double(rgba[o]) * 0.3
            let g = Double(rgba[o + 1]) * 0.59
            let b = Double(rgba[o + 2]) * 0.11
            lum[i] = UInt8(min(255.0, r + g + b))
        }
        let sx = Int(180 * sc), sy = Int(144 * sc)
        let startLum = lum[sy * w + sx]
        let mask = FloodFill.mask(lum: lum, width: w, height: h, start: sy * w + sx)
        let count = mask.filter { $0 }.count
        print("RASTER_FLOOD startLum=\(startLum) count=\(count) total=\(w * h) frac=\(Double(count)/Double(w*h))")

        XCTAssertGreaterThanOrEqual(Int(startLum), 120, "start point (head interior) must be light")
        XCTAssertGreaterThan(count, 100, "flood should fill a real region")
        XCTAssertLessThan(count, w * h * 85 / 100, "flood must be BOUNDED by the head outline, not ~the whole image")

        var bytes = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) where mask[i] { bytes[i] = 255 }
        let maskImg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                              provider: CGDataProvider(data: Data(bytes) as CFData)!,
                              decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        XCTAssertNotNil(maskImg, "grayscale mask CGImage must build")
    }

    // MARK: - Bounded interior, background detection, and gap-sealing close.

    /// Build a synthetic page: white paper, a black ring (outline) enclosing a white interior.
    /// `gap` punches a hole in the outline (to exercise the morphological close).
    private func ringLum(_ w: Int, _ h: Int, gap: Bool) -> [UInt8] {
        var lum = [UInt8](repeating: 255, count: w * h)   // all paper
        let cx = w / 2, cy = h / 2, rOuter = min(w, h) / 2 - 4, rInner = rOuter - 6
        for y in 0..<h { for x in 0..<w {
            let d2 = (x - cx) * (x - cx) + (y - cy) * (y - cy)
            if d2 <= rOuter * rOuter && d2 >= rInner * rInner { lum[y * w + x] = 0 }   // ring outline = barrier
        } }
        if gap {   // erase a small chunk of the ring on its right side -> interior leaks out
            for y in (cy - 2)...(cy + 2) { for x in cx...(cx + rOuter) {
                if x >= 0 && x < w && y >= 0 && y < h { lum[y * w + x] = 255 }
            } }
        }
        return lum
    }

    func testInteriorFloodIsBoundedByOutline() {
        let w = 80, h = 80
        let lum = ringLum(w, h, gap: false)
        let center = (h / 2) * w + (w / 2)
        let interior = FloodFill.mask(lum: lum, width: w, height: h, start: center)
        let count = interior.filter { $0 }.count
        XCTAssertGreaterThan(count, 50, "interior flood fills the bounded centre")
        // A corner (exterior) must NOT be reached from the interior.
        XCTAssertFalse(interior[0], "interior flood must not leak to the page corner")
        XCTAssertLessThan(count, w * h / 2, "interior is a bounded region, not the whole page")
    }

    func testBorderPixelRecognizedAsBackground() {
        let w = 80, h = 80
        let lum = ringLum(w, h, gap: false)
        let bg = FloodFill.borderBackground(lum: lum, width: w, height: h)
        XCTAssertTrue(bg[0], "the corner is border-connected background/paper")
        XCTAssertFalse(bg[(h / 2) * w + (w / 2)], "the bounded interior is NOT background")
        // Every border pixel that is light must be background.
        XCTAssertTrue(bg[w / 2])              // top edge, paper
        XCTAssertTrue(bg[(h - 1) * w + w / 2])// bottom edge, paper
    }

    /// A tiny gap in the outline leaks interior->exterior BEFORE the close pass, and the close
    /// pass seals it so the interior becomes its own bounded component again.
    func testCloseSealsGapSoInteriorStaysBounded() {
        let w = 80, h = 80
        let gappy = ringLum(w, h, gap: true)
        let center = (h / 2) * w + (w / 2)

        // Before sealing: the interior flood escapes through the gap to the corner.
        let leaked = FloodFill.mask(lum: gappy, width: w, height: h, start: center)
        XCTAssertTrue(leaked[0], "the open outline leaks interior -> exterior before the close pass")

        // Close the barrier (dark lines grow to bridge the gap, then shrink back).
        let bin = LineArt.binarize(gappy, threshold: 128)
        let closed = LineArt.close(bin, width: w, height: h, radius: 3)
        let sealed = FloodFill.mask(lum: closed, width: w, height: h, start: center)
        XCTAssertFalse(sealed[0], "after the morphological close the interior no longer leaks to the corner")
        XCTAssertGreaterThan(sealed.filter { $0 }.count, 30, "interior is still a real, fillable region")
    }

    // MARK: - An all-dark imported photo must NOT become an uncolorable page.

    /// A mostly-dark photo drives Otsu toward 0, so plain `binarize` turns nearly every pixel
    /// into a barrier (0) and `borderBackground` becomes all-false — the whole page is a dead
    /// end. The colorable-guarded binarise must instead fall back to a page that HAS a
    /// background/paper component the child can colour.
    func testAllDarkImageDoesNotProduceAllBarrierPage() {
        let w = 40, h = 40, n = w * h
        // A mostly-dark photo: ~92% dark pixels (a bimodal dark cluster) and a small bright
        // minority. Otsu separates the two modes, so the threshold lands ABOVE the dark cluster
        // and `binarize` turns the dark ~92% into barriers — a page that can't be colored.
        var dark = [UInt8](repeating: 40, count: n)
        for i in 0..<n where i % 6 == 0 { dark[i] = 50 }     // a little spread in the dark mode
        // ~6% bright minority placed in the INTERIOR only (so every border pixel stays dark and
        // borderBackground has no light seed -> finds zero paper on the naive map).
        for y in (h/2 - 2)...(h/2 + 2) { for x in (w/2 - 4)...(w/2 + 4) { dark[y * w + x] = 230 } }
        let t = LineArt.otsuThreshold(dark)

        // Demonstrate the bug the fallback fixes: plain binarize -> almost entirely barrier.
        let naive = LineArt.binarize(dark, threshold: t)
        let naiveDarkFrac = Double(naive.filter { $0 == 0 }.count) / Double(n)
        XCTAssertGreaterThan(naiveDarkFrac, 0.85, "plain binarize makes a mostly-dark photo almost all barrier")
        let naiveBg = FloodFill.borderBackground(lum: naive, width: w, height: h)
        XCTAssertEqual(naiveBg.filter { $0 }.count, 0,
                       "the border is all-barrier, so borderBackground finds NO colorable paper (dead end)")

        // The guarded binarise falls back to a colorable result.
        let guarded = LineArt.binarizeColorable(dark, threshold: t)
        let paperCount = guarded.filter { $0 == 255 }.count
        XCTAssertGreaterThan(paperCount, 0, "guarded binarise must leave colorable paper")
        let bg = FloodFill.borderBackground(lum: guarded, width: w, height: h)
        XCTAssertGreaterThan(bg.filter { $0 }.count, 0,
                             "the imported page must have a colorable background/paper component")
    }

    /// A >90%-dark image (above the 0.85 cutoff) also falls back to blank paper.
    func testMostlyDarkImageFallsBackToColorablePaper() {
        let w = 30, h = 30, n = w * h
        var lum = [UInt8](repeating: 0, count: n)         // 92% dark
        for i in 0..<(n / 12) { lum[i] = 255 }
        let guarded = LineArt.binarizeColorable(lum, threshold: 128)
        XCTAssertEqual(guarded.filter { $0 == 255 }.count, n, "above the dark-fraction cutoff -> all blank paper")
        let bg = FloodFill.borderBackground(lum: guarded, width: w, height: h)
        XCTAssertEqual(bg.filter { $0 }.count, n, "blank paper is fully colorable")
    }

    /// A NORMAL line-art image (light paper, some dark lines, well under the cutoff) is
    /// unaffected by the fallback — it still produces real barriers.
    func testNormalLineArtUnaffectedByDarkFallback() {
        let w = 40, h = 40, n = w * h
        var lum = [UInt8](repeating: 255, count: n)       // paper
        for i in 0..<(n / 5) { lum[i] = 10 }              // 20% lines, well under 0.85
        let guarded = LineArt.binarizeColorable(lum, threshold: 128)
        XCTAssertEqual(guarded.filter { $0 == 0 }.count, n / 5, "normal line-art keeps its real barriers")
        XCTAssertEqual(guarded.filter { $0 == 255 }.count, n - n / 5)
    }

    func testOtsuSeparatesDarkLineFromLightPaper() {
        // Bimodal: mostly-light paper (240) with some dark line pixels (20).
        var lum = [UInt8](repeating: 240, count: 1000)
        for i in 0..<200 { lum[i] = 20 }
        let t = LineArt.otsuThreshold(lum)
        XCTAssertGreaterThanOrEqual(Int(t), 20, "threshold sits at/above the dark line value")
        XCTAssertLessThan(Int(t), 240, "and below the light paper value")
        let bin = LineArt.binarize(lum, threshold: t)
        XCTAssertEqual(bin[0], 0, "dark pixel (20) -> barrier")
        XCTAssertEqual(bin[999], 255, "light pixel (240) -> paper")
    }
}
