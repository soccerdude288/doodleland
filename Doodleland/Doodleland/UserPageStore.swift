import UIKit

/// Persists kid-created & imported coloring pages as PNGs in Documents/userpages/
/// with a small JSON index, so they survive app restarts.
final class UserPageStore {
    static let shared = UserPageStore()

    private let dir: URL
    private let indexURL: URL

    private struct Entry: Codable {
        let id: String; let name: String; let theme: String
        let w: CGFloat; let h: CGFloat; let file: String
    }

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = docs.appendingPathComponent("userpages", isDirectory: true)
        indexURL = dir.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func entries() -> [Entry] {
        guard let data = try? Data(contentsOf: indexURL),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return list
    }

    func load() -> [ColoringPage] {
        let all = entries()
        // Drop (and rewrite out) any index entry whose PNG has gone missing.
        let alive = all.filter { FileManager.default.fileExists(atPath: dir.appendingPathComponent($0.file).path) }
        if alive.count != all.count, let data = try? JSONEncoder().encode(alive) { try? data.write(to: indexURL) }
        return alive.compactMap { e in
            guard let img = UIImage(contentsOfFile: dir.appendingPathComponent(e.file).path) else { return nil }
            return ColoringPage(id: e.id, theme: e.theme, name: e.name, w: e.w, h: e.h,
                                regions: [], decor: [], bg: img)
        }
    }

    func save(name: String, theme: String, image: UIImage) -> ColoringPage {
        let id = "mine_\(Int(Date().timeIntervalSince1970 * 1000))"
        let file = "\(id).png"
        if let png = image.pngData() { try? png.write(to: dir.appendingPathComponent(file)) }
        var list = entries()
        list.insert(Entry(id: id, name: name, theme: theme,
                          w: image.size.width, h: image.size.height, file: file), at: 0)
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: indexURL) }
        return ColoringPage(id: id, theme: theme, name: name, w: image.size.width, h: image.size.height,
                            regions: [], decor: [], bg: image)
    }

    /// Remove a user page (its PNG + index entry). Used by tests and a future
    /// "delete my page" affordance.
    func delete(id: String) {
        var list = entries()
        if let e = list.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(e.file))
        }
        list.removeAll { $0.id == id }
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: indexURL) }
    }
}

extension UIImage {
    /// Downscale so the longest side is <= cap, compositing onto white (handles
    /// transparency) so the result is a clean coloring-page background.
    func downscaled(max cap: CGFloat) -> UIImage {
        let longest = Swift.max(size.width, size.height)
        let scale = longest > cap ? cap / longest : 1
        let newSize = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: newSize, format: fmt).image { _ in
            UIColor.white.setFill()
            UIRectFill(CGRect(origin: .zero, size: newSize))
            draw(in: CGRect(origin: .zero, size: newSize))
        }
    }

    /// Convert an imported photo/drawing into a clean coloring-page BARRIER:
    /// grayscale -> Otsu threshold -> morphological CLOSE, guaranteeing the page-wide polarity
    /// the flood fill needs (paper light, lines dark) and sealing faint/gappy outlines so a
    /// shape's interior is properly bounded. Without this, a tap inside an open outline leaks
    /// into the exterior. Falls back to self if rasterising fails.
    func lineArt() -> UIImage {
        guard let cg = cgImage else { return self }
        let w = cg.width, h = cg.height
        guard w > 0, h > 0 else { return self }
        // 1) grayscale luminance over a white-composited copy (handles transparency).
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        rgba.withUnsafeMutableBytes { raw in
            guard let c = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                    bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
            c.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        var lum = [UInt8](repeating: 255, count: w * h)
        for i in 0..<(w * h) {
            let o = i * 4
            let red = Double(rgba[o]) * 0.3
            let grn = Double(rgba[o + 1]) * 0.59
            let blu = Double(rgba[o + 2]) * 0.11
            lum[i] = UInt8(Swift.min(255.0, red + grn + blu))
        }
        // 2) Otsu threshold -> binary barrier, then 3) morphological close to seal gaps.
        let t = LineArt.otsuThreshold(lum)
        // Use the colorable-guarded binarise: a mostly-dark photo (Otsu ≈ 0) would otherwise
        // become an all-barrier, uncolorable page; it falls back to blank paper instead.
        let bin = LineArt.binarizeColorable(lum, threshold: t)
        let closed = LineArt.close(bin, width: w, height: h, radius: Swift.max(1, Swift.min(w, h) / 400))
        // 4) back to an opaque grayscale UIImage (paper white, lines black).
        var out = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) { out[i] = closed[i] }
        guard let provider = CGDataProvider(data: Data(out) as CFData),
              let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return self }
        return UIImage(cgImage: img)
    }
}