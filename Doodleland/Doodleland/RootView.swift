import SwiftUI

struct RootView: View {
    @StateObject private var app = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bg1, Theme.bg2], startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            Group {
                switch app.screen {
                case .home:
                    HomeView()
                case .color:
                    if let page = app.current { ColorScreenView(page: page) }
                case .create:
                    CreatorView()
                }
            }

            if app.celebrate, let page = app.current {
                CelebrationView(pageName: page.name, sticker: app.earnedSticker, mascotColor: Theme.mascot,
                                onMore: { app.celebrate = false; app.goHome() },
                                onKeep: { app.celebrate = false })
                    .transition(.opacity)
            }
            if app.showStickers {
                StickerBookView(stickers: app.stickers) { app.showStickers = false }
                    .transition(.opacity)
            }
            if app.showArt {
                MyArtView { app.showArt = false }
                    .transition(.opacity)
            }
            if app.gatePending {
                GrownUpGateView(onPass: { app.gatePassed() }, onCancel: { app.gateCancelled() })
                    .transition(.opacity)
            }
        }
        .environmentObject(app)
        .onAppear {
            Sound.shared.setMuted(app.muted)
            if app.musicOn { Sound.shared.setMusic(true) }
            #if DEBUG
            applyTestScene()
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Sound.shared.foregrounded()
            case .background, .inactive:
                PaintStore.shared.flush()   // never lose a child's in-progress art
                app.lockGrownUp()           // close the grown-up window when we leave the foreground
            @unknown default: break
            }
        }
        .animation(.easeInOut(duration: 0.25), value: app.celebrate)
        .animation(.easeInOut(duration: 0.2), value: app.showStickers)
        .animation(.easeInOut(duration: 0.2), value: app.showArt)
        .animation(.easeInOut(duration: 0.2), value: app.gatePending)
        .animation(.easeInOut(duration: 0.25), value: app.screen)
    }

    // Test-only auto-pilot, gated behind env vars (set via SIMCTL_CHILD_* / XCUITest
    // launchEnvironment) AND compiled out of release builds entirely.
    #if DEBUG
    private func applyTestScene() {
        let env = ProcessInfo.processInfo.environment
        if env["DL_RESET"] != nil {                       // deterministic state for UI tests
            let d = UserDefaults.standard
            ["dl_mode", "dl_muted", "dl_music", "dl_stickers", "dl_completed"].forEach { d.removeObject(forKey: $0) }
            PaintStore.shared.states.removeAll()
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            for sub in ["progress", "myart", "userpages"] {
                try? FileManager.default.removeItem(at: docs.appendingPathComponent(sub))
            }
            app.mode = .little; app.muted = false; app.musicOn = true
            app.stickers = []; app.completedPages = []; app.userPages = []
        }
        if let m = env["DL_MODE"] { app.mode = (m == "big") ? .big : .little }
        if let pid = env["DL_OPEN"], let pg = PAGES.first(where: { $0.id == pid }) {
            app.current = pg
            app.screen = .color
        }
        if env["DL_CREATE"] != nil { app.screen = .create }
        if let iid = env["DL_IMPORTTEST"], let base = PAGES.first(where: { $0.id == iid }) {
            app.addImagePage(base.lineArtImage())
        }
        if let bid = env["DL_BGTEST"], let base = PAGES.first(where: { $0.id == bid }) {
            let img = base.lineArtImage()
            app.current = ColoringPage(id: "mine_test", theme: "mine", name: "My Picture",
                                       w: img.size.width, h: img.size.height, regions: [], decor: [], bg: img)
            app.screen = .color
        }
        if env["DL_STICKERS"] != nil {
            app.stickers = ["🌟", "🌈", "🎉", "💖", "🦄", "⭐", "🎀"]
            app.showStickers = true
        }
        if let cid = env["DL_CELEBRATE"], let pg = PAGES.first(where: { $0.id == cid }) {
            app.current = pg; app.screen = .color
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { app.finishPage(pageId: pg.id, pct: 100, art: nil) }
        }
        if env["DL_GATE"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { app.requestGrownUp {} }
        }
        if env["DL_ART"] != nil {
            for id in ["cat", "rocket", "fish"] where PAGES.contains(where: { $0.id == id }) {
                ArtStore.shared.save(pageId: id, image: PAGES.first { $0.id == id }!.lineArtImage())
            }
            app.showArt = true
        }
    }
    #endif
}
