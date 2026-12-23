import XCTest
import UIKit
@testable import Doodleland

final class PersistenceTests: XCTestCase {

    private func solidImage(_ w: CGFloat, _ h: CGFloat, _ color: UIColor = .red) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1; fmt.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { ctx in
            color.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
    }

    func testUserPageStoreRoundTrip() {
        let store = UserPageStore.shared
        let before = store.load().count
        let page = store.save(name: "RoundTrip", theme: "mine", image: solidImage(80, 60))
        defer { store.delete(id: page.id) }

        let loaded = store.load()
        XCTAssertEqual(loaded.count, before + 1)
        guard let found = loaded.first(where: { $0.id == page.id }) else {
            return XCTFail("saved page not found after reload")
        }
        XCTAssertEqual(found.name, "RoundTrip")
        XCTAssertEqual(found.theme, "mine")
        XCTAssertNotNil(found.bg)
        XCTAssertEqual(found.w, 80, accuracy: 0.5)
        XCTAssertEqual(found.h, 60, accuracy: 0.5)
    }

    func testDeleteRemovesPage() {
        let store = UserPageStore.shared
        let page = store.save(name: "ToDelete", theme: "mine", image: solidImage(40, 40))
        store.delete(id: page.id)
        XCTAssertNil(store.load().first(where: { $0.id == page.id }))
    }

    func testDownscaledCapsLongSide() {
        let big = solidImage(2000, 1000).downscaled(max: 1100)
        XCTAssertEqual(max(big.size.width, big.size.height), 1100, accuracy: 0.5)
        XCTAssertEqual(big.size.width, 1100, accuracy: 0.5)
        XCTAssertEqual(big.size.height, 550, accuracy: 0.5)
    }

    func testDownscaledDoesNotUpscaleSmallImage() {
        let small = solidImage(50, 40).downscaled(max: 1100)
        XCTAssertEqual(small.size.width, 50, accuracy: 0.5)
        XCTAssertEqual(small.size.height, 40, accuracy: 0.5)
    }

    // MARK: - Colourable paper (bgFill) round-trips, and a cleared page persists nil.

    /// Documents/progress dir used by PaintStore, so we can inspect the raw JSON on disk.
    private func progressJSONURL(_ id: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("progress", isDirectory: true)
            .appendingPathComponent("\(id).json")
    }

    /// A coloured paper colour must survive a persist→hydrate cycle (the "survives relaunch"
    /// path). This is the persisted source of truth that the Snapshot/undo/clear fixes feed.
    func testBgFillRoundTripsThroughPaintStore() {
        let store = PaintStore.shared
        let id = "test-bgfill-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(at: progressJSONURL(id)) }

        let paper = UIColor(hex: "a86bff")
        store.flush()                       // sync the RAM write below to disk
        store.persist(id: id, fills: [:], painted: [], image: nil, bgFill: paper)
        store.flush()

        // Hydrate (RAM) returns the colour.
        let hydrated = store.hydrate(id)
        XCTAssertNotNil(hydrated?.bgFill, "persisted paper colour must hydrate back")
        XCTAssertEqual(hydrated?.bgFill?.hexString, paper.hexString)

        // And it was actually written to disk (survives relaunch / RAM eviction).
        let data = try? Data(contentsOf: progressJSONURL(id))
        XCTAssertNotNil(data, "progress JSON must exist on disk")
        let json = String(data: data ?? Data(), encoding: .utf8) ?? ""
        XCTAssertTrue(json.contains("bgFill"), "disk JSON must carry the bgFill key")
    }

    /// Start Over resets bgFill to nil and persists. The saved state must come back with
    /// NO paper colour, so a cleared page isn't coloured again after relaunch.
    func testClearedPagePersistsNilBgFill() {
        let store = PaintStore.shared
        let id = "test-clear-\(UUID().uuidString)"
        defer { try? FileManager.default.removeItem(at: progressJSONURL(id)) }

        // Colour the paper, then "Start Over" (doClear) resets bgFill to nil and persists.
        store.persist(id: id, fills: [:], painted: [], image: nil, bgFill: UIColor(hex: "7ed957"))
        store.flush()
        store.persist(id: id, fills: [:], painted: [], image: nil, bgFill: nil)   // <- doClear
        store.flush()

        let hydrated = store.hydrate(id)
        XCTAssertNil(hydrated?.bgFill, "after Start Over the paper colour must be gone (nil)")

        // Disk must not encode a non-null bgFill value (it's nil → key omitted/null).
        let json = String(data: (try? Data(contentsOf: progressJSONURL(id))) ?? Data(), encoding: .utf8) ?? ""
        XCTAssertFalse(json.contains("7ed957"), "stale paper colour must not survive on disk")
    }

    func testLineArtImageSizeAndNonNil() {
        let cat = PAGES.first { $0.id == "cat" }!
        let img = cat.lineArtImage(scale: 1)
        XCTAssertEqual(img.size.width, cat.w, accuracy: 0.5)
        XCTAssertEqual(img.size.height, cat.h, accuracy: 0.5)
        XCTAssertNotNil(img.cgImage)
    }
}
