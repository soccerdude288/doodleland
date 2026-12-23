import UIKit

/// Persists snapshots of FINISHED colorings — the "My Art" gallery — as PNGs in
/// Documents/myart/ with a small JSON index. Newest first.
final class ArtStore {
    static let shared = ArtStore()

    private let dir: URL
    private let indexURL: URL

    struct Piece: Codable, Identifiable, Equatable { let id: String; let pageId: String; let file: String }

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = docs.appendingPathComponent("myart", isDirectory: true)
        indexURL = dir.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    private func entries() -> [Piece] {
        guard let d = try? Data(contentsOf: indexURL),
              let l = try? JSONDecoder().decode([Piece].self, from: d) else { return [] }
        return l
    }

    /// Save a finished coloring. One entry per `pageId`: re-coloring the same page refreshes
    /// the stored image in place (overwriting its PNG and moving it to the front) rather than
    /// piling up duplicate gallery entries.
    @discardableResult
    func save(pageId: String, image: UIImage) -> Piece {
        // Ensure the directory exists (it may have been removed, e.g. by a test reset).
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var list = entries()
        // Reuse the existing piece for this page if there is one (refresh in place).
        let existing = list.first { $0.pageId == pageId }
        let id = existing?.id ?? "art_\(Int(Date().timeIntervalSince1970 * 1000))"
        let file = existing?.file ?? "\(id).png"
        if let png = image.pngData() { try? png.write(to: dir.appendingPathComponent(file)) }
        let piece = Piece(id: id, pageId: pageId, file: file)
        list.removeAll { $0.pageId == pageId }
        list.insert(piece, at: 0)
        if let d = try? JSONEncoder().encode(list) { try? d.write(to: indexURL) }
        return piece
    }

    /// Load all saved pieces (pruning any whose PNG went missing).
    func load() -> [(piece: Piece, image: UIImage)] {
        let all = entries()
        var result: [(Piece, UIImage)] = []
        var alive: [Piece] = []
        for p in all {
            if let img = UIImage(contentsOfFile: dir.appendingPathComponent(p.file).path) {
                result.append((p, img)); alive.append(p)
            }
        }
        if alive.count != all.count, let d = try? JSONEncoder().encode(alive) { try? d.write(to: indexURL) }
        return result
    }

    func delete(id: String) {
        var list = entries()
        if let p = list.first(where: { $0.id == id }) {
            try? FileManager.default.removeItem(at: dir.appendingPathComponent(p.file))
        }
        list.removeAll { $0.id == id }
        if let d = try? JSONEncoder().encode(list) { try? d.write(to: indexURL) }
    }

    var count: Int { entries().count }
}
