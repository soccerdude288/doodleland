import SwiftUI
import UIKit

// MARK: - Tools

enum Tool: String, CaseIterable, Identifiable {
    case crayon, pencil, marker, paint, rainbow, glitter, fill, eraser
    var id: String { rawValue }
    var label: String {
        switch self {
        case .crayon: return "Crayon"; case .pencil: return "Pencil"; case .marker: return "Marker"
        case .paint: return "Paint"; case .rainbow: return "Rainbow"; case .glitter: return "Glitter"
        case .fill: return "Fill"; case .eraser: return "Eraser"
        }
    }
    var icon: String {
        switch self {
        case .crayon: return "🖍️"; case .pencil: return "✏️"; case .marker: return "🖊️"
        case .paint: return "🖌️"; case .rainbow: return "🌈"; case .glitter: return "✨"
        case .fill: return "🪣"; case .eraser: return "🧽"
        }
    }
}

/// Lets the SwiftUI top bar call undo / start-over on the live canvas.
final class EngineController: ObservableObject {
    weak var view: ColoringCanvasView?
    func undo() { view?.doUndo() }
    func clear() { view?.doClear() }
    /// Mark the live page complete so the auto-100% celebration can't ALSO fire after a manual Done.
    func markFinished() { view?.markFinished() }
    func hasArt() -> Bool { view?.hasArt() ?? false }
    /// Snapshot of the finished coloring for the "My Art" gallery.
    func renderFinishedArt() -> UIImage? { view?.renderFinishedArt() }
}

/// Per-page coloring cache that ALSO persists to Documents/progress so a child's
/// in-progress artwork survives app TERMINATION (not just navigation). Mirrors how
/// UserPageStore persists user pages. RAM dict is the fast path; disk is the backstop.
final class PaintStore {
    static let shared = PaintStore()
    /// `bgFill` is the colourable paper colour, persisted as a hex string. nil = white paper.
    var states: [String: (fills: [String: UIColor], painted: Set<String>, image: UIImage?, bgFill: UIColor?)] = [:]

    private let dir: URL
    private let io = DispatchQueue(label: "doodleland.paintstore.io")
    // `bgFill` is optional so older saved files (no key) decode cleanly as nil (white paper).
    private struct Saved: Codable { var fills: [String: String]; var painted: [String]; var bgFill: String? }

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = docs.appendingPathComponent("progress", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    private func jsonURL(_ id: String) -> URL { dir.appendingPathComponent("\(id).json") }
    private func pngURL(_ id: String) -> URL { dir.appendingPathComponent("\(id).png") }

    /// Latest coloring for a page: RAM first, else load from disk (and cache it).
    func hydrate(_ id: String) -> (fills: [String: UIColor], painted: Set<String>, image: UIImage?, bgFill: UIColor?)? {
        if let s = states[id] { return s }
        guard let data = try? Data(contentsOf: jsonURL(id)),
              let saved = try? JSONDecoder().decode(Saved.self, from: data) else { return nil }
        let state = (saved.fills.mapValues { UIColor(hex: $0) }, Set(saved.painted),
                     UIImage(contentsOfFile: pngURL(id).path), saved.bgFill.map { UIColor(hex: $0) })
        states[id] = state
        return state
    }

    /// Update the RAM cache and asynchronously write through to disk.
    func persist(id: String, fills: [String: UIColor], painted: Set<String>, image: UIImage?, bgFill: UIColor?) {
        states[id] = (fills, painted, image, bgFill)
        write(id: id, fills: fills, painted: painted, image: image, bgFill: bgFill, sync: false)
    }

    /// Synchronously flush every cached page to disk (call before the app is suspended).
    func flush() {
        for (id, s) in states { write(id: id, fills: s.fills, painted: s.painted, image: s.image, bgFill: s.bgFill, sync: true) }
    }

    private func write(id: String, fills: [String: UIColor], painted: Set<String>, image: UIImage?, bgFill: UIColor?, sync: Bool) {
        let saved = Saved(fills: fills.mapValues { $0.hexString }, painted: Array(painted), bgFill: bgFill?.hexString)
        let png = image?.pngData()
        let jurl = jsonURL(id), purl = pngURL(id), dir = self.dir
        let work = {
            // Recreate the dir defensively in case it was removed (keeps writes robust).
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            if let d = try? JSONEncoder().encode(saved) { try? d.write(to: jurl) }
            if let png { try? png.write(to: purl) } else { try? FileManager.default.removeItem(at: purl) }
        }
        if sync { io.sync(execute: work) } else { io.async(execute: work) }
    }
}

// MARK: - SwiftUI bridge

struct ColoringEngineView: UIViewRepresentable {
    let page: ColoringPage
    var mode: Mode
    var tool: Tool
    var colorHex: String
    var size: CGFloat
    let controller: EngineController
    var onProgress: (Int) -> Void
    var onFinish: (Int, UIImage?) -> Void

    func makeUIView(context: Context) -> ColoringCanvasView {
        let v = ColoringCanvasView()
        v.onProgress = onProgress
        v.onFinish = onFinish
        v.configure(page: page)
        push(into: v)
        controller.view = v
        return v
    }

    func updateUIView(_ v: ColoringCanvasView, context: Context) {
        v.onProgress = onProgress
        v.onFinish = onFinish
        if v.pageId != page.id { v.configure(page: page); controller.view = v }
        push(into: v)
    }

    private func push(into v: ColoringCanvasView) {
        v.mode = mode
        v.tool = tool
        v.currentColor = UIColor(hex: colorHex)
        v.brushSize = size
    }
}

// MARK: - The canvas

final class ColoringCanvasView: UIView {
    private(set) var pageId = ""
    private var page: ColoringPage!
    private var regionPaths: [(id: String, path: CGPath)] = []
    private var fills: [String: UIColor] = [:]
    private var painted: Set<String> = []
    private var finished = false
    private var sc: CGFloat = 2.6
    private var paintImage: UIImage?
    private var paintCtx: CGContext?    // persistent supersampled paint surface (top-left)
    private var bgLum: [UInt8]?         // luminance map of a raster page's line art (flood-fill barrier)
    private var bgOuter: [Bool]?        // raster: light pixels connected to the BORDER = paper/background
    /// Per-region brush coverage. A region only joins `painted` (and so counts toward the
    /// celebration) once a meaningful fraction of its area is actually coloured.
    private var coverage = RegionCoverage()
    /// Colourable paper colour. The page background can be coloured
    /// too: a bucket-tap or brush stroke OUTSIDE every shape colours the paper. Engine-
    /// local (not a region) so it never inflates progress, and persisted via PaintStore.
    private var bgFill: UIColor?
    /// Cached "paper" clip mask = the whole page MINUS the union of all shapes, in paint-buffer
    /// index space. Confines Little-mode paper strokes so they can't bleed into the shapes.
    private var paperMask: [Bool]?

    var mode: Mode = .little
    var tool: Tool = .crayon
    var currentColor: UIColor = UIColor(hex: "ff5a5a")
    var brushSize: CGFloat = 16
    var onProgress: ((Int) -> Void)?
    var onFinish: ((Int, UIImage?) -> Void)?

    private var drawing = false
    private var last = CGPoint.zero
    private var strokeRegion: String?   // Little-mode: the region this stroke is confined to
    private var clipPath: CGPath?
    private var rasterMask: [Bool]?    // raster pages: flood-region of the tapped point (pixel-indexed)
    private var scratchCtx: CGContext? // a stroke is drawn here, then masked-composited onto paintCtx
    private var hue: CGFloat = 0

    private struct Snapshot { let fills: [String: UIColor]; let painted: Set<String>; let image: UIImage?; let coverage: RegionCoverage; let bgFill: UIColor? }
    private var undoStack: [Snapshot] = []

    override init(frame: CGRect) { super.init(frame: frame); common() }
    required init?(coder: NSCoder) { super.init(coder: coder); common() }
    private func common() {
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        contentMode = .redraw
        isAccessibilityElement = true
        accessibilityLabel = "Coloring canvas"
        accessibilityTraits = .allowsDirectInteraction
    }
    override var isOpaque: Bool { get { false } set {} }

    // MARK: test-only auto demo (env-gated, compiled out of release builds)
    override func layoutSubviews() {
        super.layoutSubviews()
        #if DEBUG
        runDemoIfNeeded()
        #endif
    }
    #if DEBUG
    private var demoRan = false
    private func runDemoIfNeeded() {
        guard !demoRan, let page, bounds.width > 1 else { return }
        guard let d = ProcessInfo.processInfo.environment["DL_DEMO"] else { return }
        let parts = d.split(separator: ":").map(String.init)
        guard parts.first == page.id else { return }
        demoRan = true
        let kind = parts.count > 1 ? parts[1] : "fill"
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.performDemo(kind) }
    }
    private func performDemo(_ kind: String) {
        guard page != nil else { return }
        snapshot()
        let pal = ["ff5a5a", "ffd23e", "7ed957", "4aa8ff", "a86bff", "ff6fc1", "ff8a3d", "3fc4b0"].map { UIColor(hex: $0) }
        switch kind {
        case "fill", "full":
            let limit = (kind == "full") ? regionPaths.count : max(1, regionPaths.count - 1)
            for (i, (id, _)) in regionPaths.enumerated() where i < limit { fills[id] = pal[i % pal.count]; painted.insert(id) }
        case "scribble":
            tool = .marker; currentColor = UIColor(hex: "4aa8ff"); brushSize = 24
            let largest = regionPaths.max { a, b in
                a.path.boundingBox.width * a.path.boundingBox.height < b.path.boundingBox.width * b.path.boundingBox.height
            }
            if let (id, path) = largest {
                let box = path.boundingBox
                clipPath = nil
                rasterMask = (mode == .little) ? regionClipMask(for: id) : nil
                painted.insert(id)
                var segs: [(CGPoint, CGPoint)] = []
                var prev = CGPoint(x: box.midX, y: box.midY)
                let n = 60
                for i in 0...n {
                    let t = CGFloat(i) / CGFloat(n)
                    let x = box.minX - box.width * 0.4 + box.width * 1.8 * t
                    let y = box.midY + sin(t * .pi * 6) * box.height * 0.9
                    let p = CGPoint(x: x, y: y); segs.append((prev, p)); prev = p
                }
                applySegments(segs)
            }
        case "sampler":
            clipPath = nil
            let strokes: [(Tool, String)] = [(.crayon, "ff5a5a"), (.pencil, "8b5a2b"), (.marker, "4aa8ff"),
                                             (.paint, "a86bff"), (.rainbow, "ffffff"), (.glitter, "ff6fc1")]
            let n = strokes.count
            for (i, (tl, hex)) in strokes.enumerated() {
                tool = tl
                if !hex.isEmpty { currentColor = UIColor(hex: hex) }
                brushSize = 22
                let y = page.h * (0.16 + 0.68 * CGFloat(i) / CGFloat(n - 1))
                var segs: [(CGPoint, CGPoint)] = []
                var prev = CGPoint(x: page.w * 0.1, y: y)
                let steps = 36
                for k in 1...steps {
                    let t = CGFloat(k) / CGFloat(steps)
                    let p = CGPoint(x: page.w * (0.1 + 0.8 * t), y: y + sin(t * .pi * 3) * 7)
                    segs.append((prev, p)); prev = p
                }
                applySegments(segs)
            }
        case "bgfill":
            let pts: [(CGPoint, String)] = [
                (CGPoint(x: page.w * 0.5, y: page.h * 0.6), "7ed957"),
                (CGPoint(x: page.w * 0.28, y: page.h * 0.22), "ff5a5a"),
                (CGPoint(x: page.w * 0.72, y: page.h * 0.22), "ffd23e"),
            ]
            for (pt, hex) in pts { floodFill(atViewBox: pt, color: UIColor(hex: hex)) }
        case "innercheck":   // vector: brush across a head over the eyes -> eyes must stay clean
            mode = .little
            tool = .marker; currentColor = UIColor(hex: "ff8a3d"); brushSize = 30
            clipPath = nil
            rasterMask = (mode == .little) ? regionClipMask(for: "head") : nil
            if let head = regionPaths.first(where: { $0.id == "head" })?.path {
                let box = head.boundingBox
                painted.insert("head")
                var segs: [(CGPoint, CGPoint)] = []
                var prev = CGPoint(x: box.minX, y: box.midY - box.height * 0.06)
                for k in 1...50 {
                    let t = CGFloat(k) / 50
                    let pt = CGPoint(x: box.minX + box.width * t,
                                     y: box.midY - box.height * 0.06 + sin(t * .pi * 4) * box.height * 0.13)
                    segs.append((prev, pt)); prev = pt
                }
                applySegments(segs)
            }
        case "stayline":     // raster: wide stroke from a LOW point must confine to that region; red dot = touch
            mode = .little
            tool = .marker; currentColor = UIColor(hex: "4aa8ff"); brushSize = 26
            let sp = CGPoint(x: page.w * 0.5, y: page.h * 0.72)
            rasterMask = makeFloodMask(fromViewBox: sp)
            var segs: [(CGPoint, CGPoint)] = []
            var prev = CGPoint(x: page.w * 0.04, y: sp.y)
            for k in 1...40 { let t = CGFloat(k) / 40; let pt = CGPoint(x: page.w * (0.04 + 0.92 * t), y: sp.y); segs.append((prev, pt)); prev = pt }
            applySegments(segs)
            rasterMask = nil
        case "erase":
            for (i, (id, _)) in regionPaths.enumerated() { fills[id] = pal[i % pal.count]; painted.insert(id) }
            tool = .eraser; brushSize = 34; clipPath = nil
            let y = page.h * 0.52
            var segs: [(CGPoint, CGPoint)] = []
            var prev = CGPoint(x: page.w * 0.05, y: y)
            for k in 1...30 { let t = CGFloat(k) / 30; let p = CGPoint(x: page.w * (0.05 + 0.9 * t), y: y); segs.append((prev, p)); prev = p }
            applySegments(segs)
        default: break
        }
        finished = true   // demo screenshots: don't pop the celebration over the canvas
        reportProgress(); setNeedsDisplay()
    }
    #endif

    func configure(page: ColoringPage) {
        self.page = page
        pageId = page.id
        regionPaths = page.regions.map { ($0.id, $0.prim.cgPath()) }
        sc = page.bg != nil ? 1.5 : 2.6
        fills = [:]; painted = []; finished = false; undoStack = []; paintImage = nil; bgFill = nil
        makePaintContext()
        buildBgLum()
        computeRegionAreas()
        computePaperMask()
        if let s = PaintStore.shared.hydrate(page.id) {    // restore in-progress artwork (RAM or disk)
            fills = s.fills; painted = s.painted; paintImage = s.image; bgFill = s.bgFill
            restorePaintCtx(from: s.image)
        }
        // `painted` is the persisted source of truth; a region in it was already coloured
        // past the bar, so seed its coverage to full so continued painting doesn't double-count.
        coverage.resetAll()
        for id in painted { coverage.markFull(id) }
        finished = currentPct() >= 100   // don't re-fire celebration on a finished page
        reportProgress()
        setNeedsDisplay()
    }

    /// Precompute each VECTOR region's fillable pixel area (its clip = own area minus higher
    /// overlappers) in viewBox units — the denominator for brush coverage. One
    /// rasterisation per region at configure time; never per touch.
    private func computeRegionAreas() {
        var areas: [String: CGFloat] = [:]
        guard let page, page.bg == nil, !regionPaths.isEmpty else { coverage.setRegionAreas(areas); return }
        // Use a modest resolution (viewBox) — coverage only needs a fraction, not exact pixels.
        let w = max(1, Int(page.w)), h = max(1, Int(page.h))
        for (id, _) in regionPaths {
            guard let bytes = RegionClip.maskBytes(regions: regionPaths, startedId: id,
                                                   width: w, height: h, applyTransform: { _ in }) else { continue }
            let n = bytes.reduce(0) { $0 + ($1 > 127 ? 1 : 0) }
            areas[id] = CGFloat(max(1, n))
        }
        coverage.setRegionAreas(areas)
    }

    /// Precompute the "paper" clip mask: the whole page MINUS the union of every
    /// shape, in the paint-buffer index space, so a Little-mode stroke on bare paper stays
    /// OUT of the shapes (just as shape strokes stay out of the paper). Vector pages only.
    private func computePaperMask() {
        paperMask = nil
        guard let page, page.bg == nil, let ctx = paintCtx, !regionPaths.isEmpty else { return }
        let w = ctx.width, h = ctx.height, sc = self.sc
        guard let bytes = RegionClip.paperMaskBytes(regions: regionPaths, pageW: page.w, pageH: page.h,
                                                    width: w, height: h, applyTransform: { c in
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1); c.scaleBy(x: sc, y: sc)
        }) else { return }
        paperMask = bytes.map { $0 > 127 }
    }

    private func makePaintContext() {
        guard let page else { paintCtx = nil; scratchCtx = nil; return }
        let wPx = max(1, Int(page.w * sc)), hPx = max(1, Int(page.h * sc))
        func surface() -> CGContext? {
            guard let c = CGContext(data: nil, width: wPx, height: hPx, bitsPerComponent: 8,
                                    bytesPerRow: wPx * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            c.translateBy(x: 0, y: CGFloat(hPx)); c.scaleBy(x: 1, y: -1); c.scaleBy(x: sc, y: sc)
            c.setLineCap(.round); c.setLineJoin(.round)
            return c
        }
        paintCtx = surface()
        scratchCtx = surface()
    }

    /// Reset the persistent paint surface to `image` (or clear it if nil).
    private func restorePaintCtx(from image: UIImage?) {
        guard let ctx = paintCtx else { return }
        let wPx = ctx.width, hPx = ctx.height
        ctx.saveGState()
        ctx.concatenate(ctx.ctm.inverted())   // back to device space
        ctx.clear(CGRect(x: 0, y: 0, width: wPx, height: hPx))
        if let cg = image?.cgImage {
            ctx.translateBy(x: 0, y: CGFloat(hPx)); ctx.scaleBy(x: 1, y: -1)
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: wPx, height: hPx))
        }
        ctx.restoreGState()
    }

    private func persist() {
        guard let page else { return }
        PaintStore.shared.persist(id: page.id, fills: fills, painted: painted, image: paintImage, bgFill: bgFill)
    }

    /// Mark the page finished so reportProgress won't re-fire the auto celebration.
    func markFinished() { finished = true }

    /// Has anything actually been colored? (Raster pages have no regions/progress, so
    /// Done relies on this instead of percent.) Includes a coloured paper background.
    func hasArt() -> Bool {
        paintImage != nil || fills.values.contains { !$0.isApproxWhite } || (bgFill.map { !$0.isApproxWhite } ?? false)
    }

    /// Composite the current page (white + region fills + paint layer + line art / decor)
    /// into a standalone image, used for the "My Art" gallery snapshot on completion.
    func renderFinishedArt(scale: CGFloat = 2) -> UIImage? {
        guard let page else { return nil }
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = scale; fmt.opaque = true
        let r = UIGraphicsImageRenderer(size: CGSize(width: page.w, height: page.h), format: fmt)
        return r.image { rctx in
            let ctx = rctx.cgContext
            let pr = CGRect(x: 0, y: 0, width: page.w, height: page.h)
            ctx.setFillColor((bgFill ?? .white).cgColor); ctx.fill(pr)   // colourable paper
            for (id, path) in regionPaths {
                ctx.addPath(path); ctx.setFillColor((fills[id] ?? .white).cgColor); ctx.fillPath()
            }
            paintImage?.draw(in: pr)
            if let bg = page.bg { bg.draw(in: pr, blendMode: .multiply, alpha: 1) }
            if page.bg == nil {
                ctx.setLineCap(.round); ctx.setLineJoin(.round)
                ctx.setStrokeColor(UIColor(hex: "2b2b2b").cgColor); ctx.setLineWidth(6)
                for (_, path) in regionPaths { ctx.addPath(path); ctx.strokePath() }
                for d in page.decor {
                    let p = d.prim.cgPath()
                    if let fc = d.fill { ctx.addPath(p); ctx.setFillColor(fc.cgColor); ctx.fillPath() }
                    if let st = d.stroke, d.sw > 0 { ctx.addPath(p); ctx.setStrokeColor(st.cgColor); ctx.setLineWidth(d.sw); ctx.strokePath() }
                }
            }
        }
    }

    // MARK: flood fill (raster pages)

    private func buildBgLum() {
        bgLum = nil; bgOuter = nil
        guard let page, let bg = page.bg, let cg = bg.cgImage, let ctx = paintCtx else { return }
        let w = ctx.width, h = ctx.height
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        rgba.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)   // row 0 = top
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var lum = [UInt8](repeating: 255, count: w * h)
        for i in 0..<(w * h) {
            let o = i * 4
            let red = Double(rgba[o]) * 0.3
            let grn = Double(rgba[o + 1]) * 0.59
            let blu = Double(rgba[o + 2]) * 0.11
            let v = min(255.0, red + grn + blu)
            lum[i] = UInt8(v)
        }
        bgLum = lum
        // Identify the paper/background = light pixels connected to the image border.
        // A tap there fills the paper; a tap in a bounded interior fills only that interior.
        bgOuter = FloodFill.borderBackground(lum: lum, width: w, height: h)
    }

    private func floodFill(atViewBox p: CGPoint, color: UIColor) {
        guard let ctx = paintCtx, let bgLum else { return }
        let w = ctx.width, h = ctx.height
        let sx = Int(p.x * sc), sy = Int(p.y * sc)
        guard sx >= 0, sy >= 0, sx < w, sy < h else { return }
        let start = sy * w + sx
        if bgLum[start] < FloodFill.barrier { return }   // tapped on a line
        guard let cg = ctx.makeImage() else { return }
        var px = [UInt8](repeating: 0, count: w * h * 4)
        px.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1)
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let R = UInt8(max(0.0, min(255.0, r * 255.0)))
        let G = UInt8(max(0.0, min(255.0, g * 255.0)))
        let B = UInt8(max(0.0, min(255.0, b * 255.0)))
        // A tap in the BACKGROUND (border-connected paper) fills the paper itself
        // (that whole component). A tap in a bounded INTERIOR fills just that interior — the
        // morphological close at import time keeps interiors from leaking into the paper.
        let seen: [Bool]
        if let bgOuter, bgOuter[start] {
            seen = bgOuter
        } else {
            seen = FloodFill.mask(lum: bgLum, width: w, height: h, start: start)
        }
        for idx in 0..<(w * h) where seen[idx] {
            let o = idx * 4
            px[o] = R; px[o + 1] = G; px[o + 2] = B; px[o + 3] = 255
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(px) as CFData),
              let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else { return }
        let ui = UIImage(cgImage: img)
        paintImage = ui
        restorePaintCtx(from: ui)
    }

    private func currentPct() -> Int {
        guard let page, !page.regions.isEmpty else { return 0 }
        let colored = ColoringProgress.coloredCount(painted: painted, fills: fills)
        // Report 100 once the kid-friendly page-completion rule is met (so a child needn't
        // fill every tiny sliver), otherwise the honest fraction. `shouldFire`'s ">=100"
        // gate is unchanged. (See Completion.pageComplete.)
        // When we have per-region clip areas (vector pages), exclude unreachable
        // (fully-occluded, ~0-area) regions from the total so they can't make a page
        // impossible to complete. Fall back to the raw region count if areas aren't computed.
        let areas = coverage.regionArea
        let total = areas.isEmpty ? page.regions.count : areas.values.reduce(0) { $0 + ($1 >= Completion.minReachableClipArea ? 1 : 0) }
        if Completion.pageComplete(coloredCount: colored, total: total) { return 100 }
        return min(99, ColoringProgress.percent(colored: colored, total: total))
    }

    /// Effective painted width of the current brush in viewBox units (matches the widths in
    /// `renderSegment`). Used only to estimate coverage area — not for actual rendering.
    private var effectiveBrushWidth: CGFloat {
        switch tool {
        case .pencil:  return brushSize * 0.4
        case .marker:  return brushSize * 1.15
        case .paint:   return brushSize * 1.5
        case .rainbow: return brushSize * 1.1
        case .glitter: return brushSize * 0.7
        case .crayon:  return brushSize        // scattered ellipses ~ one brush width
        case .eraser, .fill: return 0
        }
    }

    /// Accrue brush coverage (≈ stroke length × brush width) to `id`, then promote the region
    /// into `painted` once it crosses the coverage bar. Brush strokes therefore only
    /// count after a meaningful fraction is coloured — a single dab never does. Bucket fills
    /// (in `touchesBegan`) bypass this and count immediately.
    private func accumulateCoverage(_ segs: [(CGPoint, CGPoint)], region id: String?) {
        guard let id else { return }
        let wWidth = effectiveBrushWidth
        guard wWidth > 0 else { return }
        var length: CGFloat = 0
        for (a, b) in segs { length += hypot(b.x - a.x, b.y - a.y) }
        // A touch-down dab is a ~0-length segment, so it contributes ~one brush footprint —
        // far below the threshold for any real region. Real scribbling racks up area fast.
        let area = max(wWidth * wWidth, length * wWidth)
        coverage.add(area, to: id)
        if coverage.isColored(id) { painted.insert(id) }
    }

    private var pageRect: CGRect { CGRect(x: 0, y: 0, width: page.w, height: page.h) }

    private func fit() -> (scale: CGFloat, ox: CGFloat, oy: CGFloat) {
        let s = min(bounds.width / page.w, bounds.height / page.h)
        return (s, (bounds.width - page.w * s) / 2, (bounds.height - page.h * s) / 2)
    }
    private func toViewBox(_ p: CGPoint) -> CGPoint {
        let f = fit()
        return CGPoint(x: (p.x - f.ox) / f.scale, y: (p.y - f.oy) / f.scale)
    }
    private func regionAt(_ p: CGPoint) -> String? {
        guard page.bg == nil else { return nil }
        for (id, path) in regionPaths.reversed() where path.contains(p) { return id }
        return nil
    }
    /// Boolean "stay-in-the-lines" mask for a Little-mode brush on a VECTOR page, in the
    /// exact w*h paint-buffer index space (row 0 = top, scaled by `sc`) — so it flows through
    /// the same deterministic masked-scratch compositor the raster pages use. The mask is the
    /// started region MINUS every higher overlapping region (eyes/nose inside a head, and an
    /// ear drawn over the head), so the TOP-MOST region owns each shared pixel. See RegionClip.
    private func regionClipMask(for id: String?) -> [Bool]? {
        guard let id, let ctx = paintCtx else { return nil }
        let w = ctx.width, h = ctx.height
        let sc = self.sc
        guard let bytes = RegionClip.maskBytes(regions: regionPaths, startedId: id, width: w, height: h,
                                               applyTransform: { c in
            // Match the paint context: device pixels, row 0 = top, user space = viewBox.
            c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: 1, y: -1); c.scaleBy(x: sc, y: sc)
        }) else { return nil }
        return bytes.map { $0 > 127 }
    }

    /// Grayscale mask (inside = white) of the connected light region around `p`, for
    /// confining brush strokes on raster (imported / created) pages in Little mode.
    /// Boolean flood-region mask of the tapped point, indexed exactly like the paint /
    /// scratch pixel buffers and bgLum (all w*h, same row order) so NO coordinate
    /// conversion is ever needed — this is what makes raster confinement orientation-proof.
    private func makeFloodMask(fromViewBox p: CGPoint) -> [Bool]? {
        guard let bgLum, let ctx = paintCtx else { return nil }
        let w = ctx.width, h = ctx.height
        let sx = Int(p.x * sc), sy = Int(p.y * sc)
        guard sx >= 0, sy >= 0, sx < w, sy < h else { return nil }
        let start = sy * w + sx
        guard bgLum[start] >= FloodFill.barrier else { return nil }   // started on a line
        return FloodFill.mask(lum: bgLum, width: w, height: h, start: start)
    }

    /// Source-over composite the scratch buffer onto the paint buffer, but only at pixels
    /// inside `mask`. scratch, paint and mask all share the same w*h index space.
    private func compositeMaskedScratch(_ mask: [Bool], c0: Int, c1: Int, r0: Int, r1: Int) {
        guard let pctx = paintCtx, let sctx = scratchCtx, let pd = pctx.data, let sd = sctx.data else { return }
        let w = pctx.width
        let count = mask.count
        let p = pd.assumingMemoryBound(to: UInt8.self)
        let s = sd.assumingMemoryBound(to: UInt8.self)
        for r in max(0, r0)..<max(0, r1) {
            let rowBase = r * w
            for c in max(0, c0)..<max(0, c1) {
                let i = rowBase + c
                if i >= count || !mask[i] { continue }
                let o = i * 4
                let sa = Int(s[o + 3]); if sa == 0 { continue }
                let inv = 255 - sa
                p[o]     = UInt8(min(255, Int(s[o])     + Int(p[o])     * inv / 255))
                p[o + 1] = UInt8(min(255, Int(s[o + 1]) + Int(p[o + 1]) * inv / 255))
                p[o + 2] = UInt8(min(255, Int(s[o + 2]) + Int(p[o + 2]) * inv / 255))
                p[o + 3] = UInt8(min(255, sa            + Int(p[o + 3]) * inv / 255))
            }
        }
    }

    // MARK: render

    override func draw(_ rect: CGRect) {
        guard let page, let ctx = UIGraphicsGetCurrentContext() else { return }
        let f = fit()
        ctx.saveGState()
        ctx.translateBy(x: f.ox, y: f.oy)
        ctx.scaleBy(x: f.scale, y: f.scale)

        let rounded = UIBezierPath(roundedRect: pageRect, cornerRadius: 18).cgPath
        ctx.saveGState()
        ctx.addPath(rounded); ctx.clip()
        ctx.setFillColor((bgFill ?? .white).cgColor); ctx.fill(pageRect)   // colourable paper
        for (id, path) in regionPaths {
            ctx.addPath(path)
            ctx.setFillColor((fills[id] ?? .white).cgColor)
            ctx.fillPath()
        }
        paintImage?.draw(in: pageRect)
        // Raster pages: composite the line art on top with multiply so painted areas
        // show through the white and the black lines stay crisp.
        if let bg = page.bg { bg.draw(in: pageRect, blendMode: .multiply, alpha: 1) }
        ctx.restoreGState()

        if page.bg == nil {
            ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.setStrokeColor(UIColor(hex: "2b2b2b").cgColor); ctx.setLineWidth(6)
            for (_, path) in regionPaths { ctx.addPath(path); ctx.strokePath() }
            for d in page.decor {
                let p = d.prim.cgPath()
                if let fc = d.fill { ctx.addPath(p); ctx.setFillColor(fc.cgColor); ctx.fillPath() }
                if let st = d.stroke, d.sw > 0 {
                    ctx.addPath(p); ctx.setStrokeColor(st.cgColor); ctx.setLineWidth(d.sw); ctx.strokePath()
                }
            }
        }
        ctx.restoreGState()
    }

    // MARK: touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, page != nil else { return }
        let p = toViewBox(t.location(in: self))
        let region = regionAt(p)
        if tool == .fill {
            if page.bg != nil {                    // raster page: flood fill
                snapshot()
                floodFill(atViewBox: p, color: currentColor)
                Sound.shared.play(.pop); Haptics.light()
                reportProgress(); persist(); setNeedsDisplay()
                return
            }
            snapshot()
            if let region {
                fills[region] = currentColor            // vector page: region fill
            } else {
                bgFill = currentColor                   // tap outside all shapes -> colour the paper
            }
            Sound.shared.play(.pop); Haptics.light()
            reportProgress(); persist(); setNeedsDisplay()
            return
        }
        // Build the Little-mode confinement mask FIRST so a stroke that can't be confined is a
        // clean no-op (no dead/empty undo entry, no unclipped paint). The masked-scratch path:
        //   raster page               -> flood-region mask of the tapped point (nil on a line),
        //   vector tap inside a shape  -> region-ownership mask (region minus higher overlappers),
        //   vector tap on bare paper   -> paper mask (page minus all shapes).
        // Big mode and the eraser are unclipped.
        var mask: [Bool]? = nil
        if mode == .little && tool != .eraser {
            if page.bg != nil { mask = makeFloodMask(fromViewBox: p) }
            else if let region { mask = regionClipMask(for: region) }
            else { mask = paperMask }
            // No usable confinement (e.g. started on a line, or a degenerate page) -> no-op,
            // so a Little-mode brush can never escape the lines.
            if mask == nil { Sound.shared.play(.tap); Haptics.light(); return }
        }
        snapshot()
        drawing = true
        last = p
        hue = CGFloat.random(in: 0...360)
        clipPath = nil
        rasterMask = mask
        strokeRegion = (mode == .little) ? region : nil
        if tool == .eraser, let region {
            // Eraser clears both the fill and the brush coverage so progress can go DOWN.
            fills.removeValue(forKey: region); painted.remove(region); coverage.reset(region)
        }
        if tool == .eraser { Sound.shared.play(.erase) }
        let initial = [(p, CGPoint(x: p.x + 0.1, y: p.y + 0.1))]
        applySegments(initial)
        // Accrue coverage instead of marking the region painted on touch-down:
        // the started region only counts once it is meaningfully coloured in.
        if mode == .little, tool != .eraser { accumulateCoverage(initial, region: region) }
        reportProgress(); setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drawing, let t = touches.first else { return }
        let pts = event?.coalescedTouches(for: t) ?? [t]
        var segs: [(CGPoint, CGPoint)] = []
        // Big mode: paint isn't confined, so accrue coverage to whatever region each segment
        // lands in. Little mode: the whole stroke accrues to the region it is confined to.
        var bigSegsByRegion: [String: [(CGPoint, CGPoint)]] = [:]
        for ct in pts {
            let p = toViewBox(ct.location(in: self))
            segs.append((last, p))
            if mode == .big, tool != .eraser, let r = regionAt(p) { bigSegsByRegion[r, default: []].append((last, p)) }
            last = p
        }
        applySegments(segs)
        if mode == .little, tool != .eraser { accumulateCoverage(segs, region: strokeRegion) }
        else { for (r, rsegs) in bigSegsByRegion { accumulateCoverage(rsegs, region: r) } }
        reportProgress()   // promote a region to "painted" mid-stroke once it crosses the bar
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { endStroke() }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { endStroke() }
    private func endStroke() { if drawing { drawing = false; strokeRegion = nil; reportProgress(); persist() } }

    // MARK: paint compositing (supersampled, top-left via UIGraphicsImageRenderer)

    // Draw only the NEW segments into the persistent surface (no full recomposite),
    // then snapshot one image for display.
    private func applySegments(_ segs: [(CGPoint, CGPoint)]) {
        guard !segs.isEmpty, let ctx = paintCtx else { return }
        if let rasterMask, let scratch = scratchCtx {
            // Raster pages: draw into a scratch surface, then copy ONLY the flood-region
            // pixels onto the paint surface (deterministic; no clip-orientation issues).
            // All work is bounded to the brush's bbox so it stays fast on big imports.
            var minX = CGFloat.greatestFiniteMagnitude, minY = CGFloat.greatestFiniteMagnitude
            var maxX = -CGFloat.greatestFiniteMagnitude, maxY = -CGFloat.greatestFiniteMagnitude
            for (a, b) in segs {
                minX = min(minX, a.x, b.x); minY = min(minY, a.y, b.y)
                maxX = max(maxX, a.x, b.x); maxY = max(maxY, a.y, b.y)
            }
            let pad = brushSize * 2 + 4   // covers stroke width + crayon/glitter scatter + paint blur
            let box = CGRect(x: minX - pad, y: minY - pad, width: (maxX - minX) + 2 * pad, height: (maxY - minY) + 2 * pad)
            scratch.clear(box)
            for (a, b) in segs { renderSegment(scratch, a, b) }
            let w = scratch.width, h = scratch.height
            let c0 = max(0, Int(box.minX * sc)), c1 = min(w, Int((box.maxX * sc).rounded(.up)))
            let r0 = max(0, Int(box.minY * sc)), r1 = min(h, Int((box.maxY * sc).rounded(.up)))
            compositeMaskedScratch(rasterMask, c0: c0, c1: c1, r0: r0, r1: r1)
        } else {
            ctx.saveGState()
            // clipPath is already the subtracted (own-minus-overlappers) region, so the
            // winding rule fills exactly it — holes for inner/overlapping regions are baked in.
            if let clipPath { ctx.addPath(clipPath); ctx.clip(using: .winding) }
            for (a, b) in segs {
                ctx.saveGState(); renderSegment(ctx, a, b); ctx.restoreGState()
            }
            ctx.restoreGState()
        }
        if let cg = ctx.makeImage() { paintImage = UIImage(cgImage: cg) }
    }

    private func line(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint) {
        ctx.beginPath(); ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
    }

    private func renderSegment(_ ctx: CGContext, _ a: CGPoint, _ b: CGPoint) {
        let size = brushSize
        let color = currentColor
        let dx = b.x - a.x, dy = b.y - a.y
        let dist = max(0.001, hypot(dx, dy))
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        ctx.setBlendMode(.normal); ctx.setAlpha(1)

        switch tool {
        case .pencil:
            ctx.setAlpha(0.8); ctx.setStrokeColor(color.cgColor); ctx.setLineWidth(size * 0.4); line(ctx, a, b)
        case .marker:
            ctx.setBlendMode(.multiply); ctx.setAlpha(0.82); ctx.setStrokeColor(color.cgColor)
            ctx.setLineWidth(size * 1.15); line(ctx, a, b)
        case .paint:
            ctx.setAlpha(0.5); ctx.setStrokeColor(color.cgColor); ctx.setLineWidth(size * 1.5)
            ctx.setShadow(offset: .zero, blur: size * 0.5, color: color.cgColor); line(ctx, a, b)
        case .eraser:
            ctx.setBlendMode(.clear); ctx.setStrokeColor(UIColor.black.cgColor); ctx.setLineWidth(size * 1.4); line(ctx, a, b)
        case .crayon:
            ctx.setAlpha(0.16); ctx.setFillColor(color.cgColor)
            let steps = max(1, Int(dist / 2))
            let r = size * 0.18
            for i in 0...steps {
                let px = a.x + dx * CGFloat(i) / CGFloat(steps), py = a.y + dy * CGFloat(i) / CGFloat(steps)
                for _ in 0..<5 {
                    let ang = CGFloat.random(in: 0...(2 * .pi)), rr = CGFloat.random(in: 0...(size * 0.5))
                    ctx.fillEllipse(in: CGRect(x: px + cos(ang) * rr - r, y: py + sin(ang) * rr - r, width: 2 * r, height: 2 * r))
                }
            }
        case .rainbow:
            hue = (hue + dist * 0.9).truncatingRemainder(dividingBy: 360)
            ctx.setStrokeColor(hsl(hue, 0.9, 0.58).cgColor); ctx.setLineWidth(size * 1.1); line(ctx, a, b)
        case .glitter:
            ctx.setStrokeColor(color.cgColor); ctx.setAlpha(0.5); ctx.setLineWidth(size * 0.7); line(ctx, a, b)
            let steps = max(1, Int(dist / 5))
            for i in 0...steps {
                let px = a.x + dx * CGFloat(i) / CGFloat(steps) + CGFloat.random(in: -size/2...size/2)
                let py = a.y + dy * CGFloat(i) / CGFloat(steps) + CGFloat.random(in: -size/2...size/2)
                ctx.setAlpha(0.9)
                ctx.setFillColor((Bool.random() ? UIColor.white : color).cgColor)
                let s = CGFloat.random(in: 0...(size * 0.22)) + 1
                let star = CGMutablePath()
                star.move(to: CGPoint(x: px, y: py - s))
                star.addLine(to: CGPoint(x: px + s * 0.3, y: py - s * 0.3))
                star.addLine(to: CGPoint(x: px + s, y: py))
                star.addLine(to: CGPoint(x: px + s * 0.3, y: py + s * 0.3))
                star.addLine(to: CGPoint(x: px, y: py + s))
                star.addLine(to: CGPoint(x: px - s * 0.3, y: py + s * 0.3))
                star.addLine(to: CGPoint(x: px - s, y: py))
                star.addLine(to: CGPoint(x: px - s * 0.3, y: py - s * 0.3))
                star.closeSubpath()
                ctx.addPath(star); ctx.fillPath()
            }
        case .fill:
            break
        }
    }

    private func hsl(_ h: CGFloat, _ s: CGFloat, _ l: CGFloat) -> UIColor {
        let c = (1 - abs(2 * l - 1)) * s
        let hp = h / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        switch Int(hp) {
        case 0: (r, g, b) = (c, x, 0)
        case 1: (r, g, b) = (x, c, 0)
        case 2: (r, g, b) = (0, c, x)
        case 3: (r, g, b) = (0, x, c)
        case 4: (r, g, b) = (x, 0, c)
        default: (r, g, b) = (c, 0, x)
        }
        let m = l - c / 2
        return UIColor(red: r + m, green: g + m, blue: b + m, alpha: 1)
    }

    // MARK: undo / clear / progress

    private func snapshot() {
        // Capture bgFill too: the colourable paper colour is part of the page state,
        // so Undo must restore the prior paper colour, not leave the new one behind.
        undoStack.append(Snapshot(fills: fills, painted: painted, image: paintImage, coverage: coverage, bgFill: bgFill))
        if undoStack.count > 12 { undoStack.removeFirst() }
    }
    func doUndo() {
        guard let s = undoStack.popLast() else { return }
        fills = s.fills; painted = s.painted; paintImage = s.image; coverage = s.coverage; bgFill = s.bgFill; finished = false
        restorePaintCtx(from: s.image)
        Sound.shared.play(.tap)
        reportProgress(); persist(); setNeedsDisplay()
    }
    func doClear() {
        snapshot()
        // Reset the colourable paper too: otherwise Start Over leaves the paper
        // coloured and persist() writes the stale bgFill, so it survives relaunch.
        fills = [:]; painted = []; paintImage = nil; bgFill = nil; finished = false
        coverage.resetAll()
        restorePaintCtx(from: nil)
        Sound.shared.play(.tap)
        reportProgress(); persist(); setNeedsDisplay()
    }
    private func reportProgress() {
        guard let page else { return }
        guard !page.regions.isEmpty else { onProgress?(0); accessibilityValue = nil; return }
        let pct = currentPct()
        onProgress?(pct)
        accessibilityValue = "\(pct) percent colored"
        if Completion.shouldFire(pct: pct, alreadyFinished: finished) {
            finished = true
            let art = renderFinishedArt()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in self?.onFinish?(pct, art) }
        }
    }
}
