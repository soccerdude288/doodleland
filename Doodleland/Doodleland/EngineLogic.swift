import UIKit

// Pure, view-independent coloring logic, extracted so it can be unit-tested
// (the live ColoringCanvasView keeps the UIKit/CoreGraphics plumbing).

// MARK: - Progress

enum ColoringProgress {
    /// Regions that count as "colored" = regions brushed past the coverage bar (`painted`)
    /// PLUS regions bucket-filled with a non-white color. White fills never count.
    static func coloredCount(painted: Set<String>, fills: [String: UIColor]) -> Int {
        var set = painted
        for (id, c) in fills where !c.isApproxWhite { set.insert(id) }
        return set.count
    }

    static func percent(colored: Int, total: Int) -> Int {
        guard total > 0 else { return 0 }
        return Int((Double(colored) / Double(total)) * 100)
    }
}

// MARK: - Brush coverage

/// Per-region accumulated brush coverage, so a region only counts as "colored" once a
/// MEANINGFUL fraction of its area is actually painted — not the instant a stroke starts
/// in it (which made 1–2 region pages celebrate after a single dab).
///
/// Coverage is accumulated as painted AREA (stroke length × effective brush width),
/// clamped to the region's own pixel area, then compared to `paintedThreshold`. This is
/// O(segments) per touch — no per-pixel scan — so it stays fast on an iPad.
struct RegionCoverage {
    /// A brush-painted region counts as "colored" once this fraction of its area is
    /// covered. 0.55 ≈ "more than half coloured in" — kid-friendly: a 4–8yo scribbling
    /// inside a shape easily passes it, but a single dab (a few percent) does not. Tuned
    /// against the DL_DEMO scribble run (one back-and-forth scribble clears ~60–100%).
    static let paintedThreshold: CGFloat = 0.55

    /// Pixel area of each region's clip (its own area minus higher overlappers).
    private(set) var regionArea: [String: CGFloat] = [:]
    /// Accumulated painted area per region (clamped to regionArea).
    private(set) var painted: [String: CGFloat] = [:]

    init(regionArea: [String: CGFloat] = [:]) { self.regionArea = regionArea }

    mutating func setRegionAreas(_ areas: [String: CGFloat]) { regionArea = areas }

    /// The most coverage a SINGLE add() (one dab / one touch-move batch) may contribute,
    /// as a fraction of the region's own area. A touch-down dab is one full brush-footprint
    /// SQUARE (see accumulateCoverage), which on a tiny region (a nose ≈ 280 px², eyes ≈ 1500)
    /// is 50–270% of the region — so without this cap one dab instantly cleared it, defeating
    /// the coverage gate. Capped at 0.25, it takes a few dabs/strokes to fill even a
    /// tiny region — matching how a child actually scribbles a shape in — while large regions
    /// (where one footprint is a tiny fraction) are unaffected.
    static let maxPerAddFraction: CGFloat = 0.25

    /// Add painted area to a region. Each call is capped to `maxPerAddFraction` of the region's
    /// area so no single dab can alone cross `paintedThreshold`, and the running total is clamped
    /// to the region's area so coverage can never exceed 100%.
    mutating func add(_ area: CGFloat, to id: String) {
        let cap = regionArea[id] ?? .greatestFiniteMagnitude
        // Cap this single contribution (only when we know the region's area).
        let perAdd: CGFloat
        if let a = regionArea[id] { perAdd = min(max(0, area), a * Self.maxPerAddFraction) }
        else { perAdd = max(0, area) }
        painted[id] = min(cap, (painted[id] ?? 0) + perAdd)
    }

    /// Force a region to fully covered (used when rehydrating a region already in `painted`).
    mutating func markFull(_ id: String) { painted[id] = regionArea[id] ?? 1 }

    /// Reset a region's accumulator (eraser / undo / clear).
    mutating func reset(_ id: String) { painted[id] = 0 }
    mutating func resetAll() { painted.removeAll() }

    func fraction(_ id: String) -> CGFloat {
        guard let a = regionArea[id], a > 0 else { return 0 }
        return (painted[id] ?? 0) / a
    }

    /// Has this region passed the coverage bar?
    func isColored(_ id: String) -> Bool { fraction(id) >= Self.paintedThreshold }
}

// MARK: - Completion

enum Completion {
    /// The celebration must fire exactly once, the first time a page reaches 100%.
    static func shouldFire(pct: Int, alreadyFinished: Bool) -> Bool {
        pct >= 100 && !alreadyFinished
    }

    /// A kid-friendly page-completion rule: a child shouldn't be forced to fill every tiny
    /// sliver (star points, a whale's thin belly) to be celebrated. The page counts as done
    /// once the child has coloured (almost) the whole picture:
    ///   • pages with ≤ 3 regions  → ALL regions (small pages must be fully coloured),
    ///   • larger pages            → at least 85% of regions (rounded up).
    /// `currentPct` reports 100 when this holds, so `shouldFire`'s ">=100" still gates the
    /// celebration and the existing pct:99-doesn't-fire contract is preserved.
    static func pageComplete(coloredCount: Int, total: Int) -> Bool {
        guard total > 0 else { return false }
        if total <= 3 { return coloredCount >= total }
        let needed = Int((Double(total) * 0.85).rounded(.up))
        return coloredCount >= needed
    }

    /// Smallest clip area (in px²) a region must have to count toward `total`. A region
    /// fully occluded by higher overlappers has ~0 clip area and can NEVER be brush-coloured,
    /// so counting it would make the page impossible to complete (the 85%/all-of-≤3 bar could
    /// never be reached). 1.0 is conservative — computeRegionAreas() floors real areas at 1.
    static let minReachableClipArea: CGFloat = 1.0

    /// Page-completion rule that excludes UNREACHABLE regions (zero/near-zero clip area) from
    /// the total, so a fully-occluded region can't make a page impossible to complete.
    /// `regionAreas` is each region's own clip area (its area minus higher overlappers).
    static func pageComplete(coloredCount: Int, regionAreas: [String: CGFloat]) -> Bool {
        let reachable = regionAreas.values.reduce(0) { $0 + ($1 >= minReachableClipArea ? 1 : 0) }
        return pageComplete(coloredCount: coloredCount, total: reachable)
    }
}

// MARK: - Flood fill

enum FloodFill {
    /// Luminance at or above this is paintable; below it is a barrier (the black line art).
    static let barrier: UInt8 = 120

    /// 4-connected flood fill over a luminance map. Returns a boolean mask of every
    /// light pixel connected to `start`, stopping at barrier pixels and the image edges.
    /// Returns an all-false mask if `start` is out of range or on a barrier.
    static func mask(lum: [UInt8], width: Int, height: Int, start: Int) -> [Bool] {
        let n = width * height
        var seen = [Bool](repeating: false, count: max(0, n))
        guard width > 0, height > 0, start >= 0, start < n, lum.count >= n, lum[start] >= barrier else { return seen }
        var stack = [start]
        while let idx = stack.popLast() {
            if seen[idx] || lum[idx] < barrier { continue }
            seen[idx] = true
            let x = idx % width
            if x > 0 { stack.append(idx - 1) }
            if x < width - 1 { stack.append(idx + 1) }
            if idx >= width { stack.append(idx - width) }
            if idx + width < n { stack.append(idx + width) }
        }
        return seen
    }

    /// The BACKGROUND/paper of a raster page: every light pixel connected to the image
    /// BORDER. A multi-seed flood from all border pixels. Used to distinguish the
    /// page-spanning paper (colourable AS paper) from bounded interior shapes — so a tap
    /// inside the line art fills only the interior, and a tap in the exterior fills the paper.
    static func borderBackground(lum: [UInt8], width: Int, height: Int) -> [Bool] {
        let n = width * height
        var seen = [Bool](repeating: false, count: max(0, n))
        guard width > 0, height > 0, lum.count >= n else { return seen }
        var stack: [Int] = []
        func seed(_ i: Int) { if !seen[i] && lum[i] >= barrier { stack.append(i) } }
        for x in 0..<width { seed(x); seed((height - 1) * width + x) }
        for y in 0..<height { seed(y * width); seed(y * width + width - 1) }
        while let idx = stack.popLast() {
            if seen[idx] || lum[idx] < barrier { continue }
            seen[idx] = true
            let x = idx % width
            if x > 0 { stack.append(idx - 1) }
            if x < width - 1 { stack.append(idx + 1) }
            if idx >= width { stack.append(idx - width) }
            if idx + width < n { stack.append(idx + width) }
        }
        return seen
    }
}

// MARK: - Line-art extraction

/// Converts an imported photo/drawing into a clean coloring-page BARRIER: grayscale →
/// threshold → morphological CLOSE, so faint/gappy outlines become solid, closed barriers
/// (paper light, lines dark). Pure array ops so they can be unit-tested without UIKit.
enum LineArt {
    /// Otsu's method: the grayscale threshold that maximises between-class variance.
    /// Robust to a photo being generally darker/lighter than a clean scan.
    static func otsuThreshold(_ lum: [UInt8]) -> UInt8 {
        guard !lum.isEmpty else { return 128 }
        var hist = [Int](repeating: 0, count: 256)
        for v in lum { hist[Int(v)] += 1 }
        let total = lum.count
        var sum = 0.0
        for t in 0..<256 { sum += Double(t) * Double(hist[t]) }
        var sumB = 0.0, wB = 0, best = 0.0
        var threshold = 0
        for t in 0..<256 {
            wB += hist[t]
            if wB == 0 { continue }
            let wF = total - wB
            if wF == 0 { break }
            sumB += Double(t) * Double(hist[t])
            let mB = sumB / Double(wB)
            let mF = (sum - sumB) / Double(wF)
            let between = Double(wB) * Double(wF) * (mB - mF) * (mB - mF)
            if between > best { best = between; threshold = t }
        }
        return UInt8(threshold)
    }

    /// Binarise to a barrier map: pixels ABOVE `threshold` are PAPER (255), at/below are
    /// LINE/barrier (0). Matches Otsu's "foreground > threshold" split and the engine's
    /// "light = paintable, dark = barrier" convention.
    static func binarize(_ lum: [UInt8], threshold: UInt8) -> [UInt8] {
        lum.map { $0 > threshold ? 255 : 0 }
    }

    /// Above this fraction of barrier (dark) pixels, the binarised map is treated as a FAILED
    /// extraction. On a mostly-dark photo Otsu collapses to ~0 and nearly every pixel becomes a
    /// barrier (0): borderBackground is then all-false, every tap lands "on a line," and the
    /// whole page is uncolorable — a dead end for the child.
    static let failedExtractionDarkFraction: CGFloat = 0.85

    /// Binarise, but if the result is almost entirely barrier (> `failedExtractionDarkFraction`)
    /// the extraction failed — fall back to BLANK PAPER (all 255). Blank paper is the kid-safe
    /// choice: the child can always freely paint it (and bucket-fill the whole page), whereas an
    /// all-barrier page can't be coloured at all. Returns the barrier map to feed `close`.
    static func binarizeColorable(_ lum: [UInt8], threshold: UInt8) -> [UInt8] {
        let bin = binarize(lum, threshold: threshold)
        guard !bin.isEmpty else { return bin }
        let darkCount = bin.reduce(0) { $0 + ($1 == 0 ? 1 : 0) }
        let darkFraction = CGFloat(darkCount) / CGFloat(bin.count)
        if darkFraction > failedExtractionDarkFraction {
            return [UInt8](repeating: 255, count: bin.count)   // blank, freely-colorable paper
        }
        return bin
    }

    /// Morphological CLOSE (dilate the dark lines, then erode) over a binary barrier map.
    /// Closes small gaps so an open/gappy outline becomes a sealed barrier — without it, a
    /// tap inside a gappy shape leaks into the exterior.
    /// `radius` is the structuring-element half-width (1 ≈ a 3×3 element).
    static func close(_ bin: [UInt8], width w: Int, height h: Int, radius: Int = 1) -> [UInt8] {
        guard w > 0, h > 0, bin.count >= w * h, radius > 0 else { return bin }
        // On the barrier map dark(0)=line. "Closing the lines" = dilate dark then erode dark,
        // i.e. erode the light(255) then dilate the light. Implemented directly on 0/255.
        let dilatedDark = morph(bin, w: w, h: h, radius: radius, takeMin: true)   // grow dark
        return morph(dilatedDark, w: w, h: h, radius: radius, takeMin: false)     // shrink dark back
    }

    /// One min/max box filter pass (separable would be faster, but imports run once, off the
    /// touch path). `takeMin` grows dark regions (erosion of light), else grows light.
    private static func morph(_ src: [UInt8], w: Int, h: Int, radius: Int, takeMin: Bool) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                var acc: UInt8 = takeMin ? 255 : 0
                for dy in -radius...radius {
                    let yy = y + dy
                    if yy < 0 || yy >= h { continue }
                    for dx in -radius...radius {
                        let xx = x + dx
                        if xx < 0 || xx >= w { continue }
                        let v = src[yy * w + xx]
                        acc = takeMin ? Swift.min(acc, v) : Swift.max(acc, v)
                    }
                }
                out[y * w + x] = acc
            }
        }
        return out
    }
}

// MARK: - Region clip (stay-in-the-lines incl. inner regions & overlapping siblings)

enum RegionClip {
    /// IDs of the regions that must be SUBTRACTED from `startedId`'s clip: every region
    /// stacked ON TOP of it (higher index = drawn later) whose bbox overlaps it. Ownership
    /// is deterministic and matches render + tap-fill order — the TOP-MOST region wins every
    /// shared pixel, so an ear drawn over a head, and the eyes/nose inside the head, are all
    /// carved out of the head's clip. Pure + cheap so it can be unit-tested directly.
    static func overlappingHigherIDs(regions: [(id: String, path: CGPath)], startedId: String) -> [String] {
        guard let i = regions.firstIndex(where: { $0.id == startedId }) else { return [] }
        let baseBox = regions[i].path.boundingBoxOfPath
        var ids: [String] = []
        for j in (i + 1)..<regions.count where regions[j].path.boundingBoxOfPath.intersects(baseBox) {
            ids.append(regions[j].id)
        }
        return ids
    }

    /// Rasterised "stay-in-the-lines" clip mask for a Little-mode brush that started in
    /// `startedId`, sized `w`×`h` device pixels (row 0 = top) under a transform that maps
    /// the viewBox into the buffer via `applyTransform`. The started region is filled opaque
    /// (255), then every higher overlapping region is cleared to 0, so the TOP-MOST region
    /// owns each shared pixel.
    ///
    /// Why rasterise instead of CGPath `subtracting`: the hand-authored polygon vs ellipse
    /// region paths have mixed winding/shared edges that make CGPath boolean ops return
    /// geometrically WRONG (mirrored) results — verified against the real cat ear/head case.
    /// Rasterising the base-minus-overlappers is deterministic and orientation-proof, and it
    /// reuses the same `clip(to:mask:)` primitive the raster pages already rely on. Bounded
    /// to one fill-per-region per stroke start, so it stays fast on an iPad.
    static func maskBytes(regions: [(id: String, path: CGPath)], startedId: String,
                          width w: Int, height h: Int,
                          applyTransform: (CGContext) -> Void) -> [UInt8]? {
        guard w > 0, h > 0, let i = regions.firstIndex(where: { $0.id == startedId }) else { return nil }
        let base = regions[i].path
        let subtractIDs = Set(overlappingHigherIDs(regions: regions, startedId: startedId))
        var bytes = [UInt8](repeating: 0, count: w * h)
        bytes.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            applyTransform(c)
            c.setFillColor(CGColor(gray: 1, alpha: 1)); c.addPath(base); c.fillPath(using: .winding)
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            for (id, path) in regions where subtractIDs.contains(id) { c.addPath(path); c.fillPath(using: .winding) }
        }
        return bytes
    }

    /// Rasterised "paper" clip mask: the page rect (`pageW`×`pageH` in viewBox
    /// units) MINUS the union of every shape, sized `w`×`h` device pixels. So a brush stroke
    /// on bare paper stays OUT of the shapes (stay-in-the-lines in both directions). Same
    /// rasterise-don't-boolean rationale as `maskBytes`.
    static func paperMaskBytes(regions: [(id: String, path: CGPath)], pageW: CGFloat, pageH: CGFloat,
                               width w: Int, height h: Int,
                               applyTransform: (CGContext) -> Void) -> [UInt8]? {
        guard w > 0, h > 0 else { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h)
        bytes.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                    bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            applyTransform(c)
            c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: pageW, height: pageH))
            c.setFillColor(CGColor(gray: 0, alpha: 1))
            for (_, path) in regions { c.addPath(path); c.fillPath(using: .winding) }
        }
        return bytes
    }
}
