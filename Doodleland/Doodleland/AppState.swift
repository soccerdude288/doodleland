import SwiftUI

enum Screen { case home, color, create }

final class AppState: ObservableObject {
    @Published var screen: Screen = .home
    @Published var current: ColoringPage? = nil
    @Published var userPages: [ColoringPage] = []

    @Published var mode: Mode { didSet { UserDefaults.standard.set(mode.rawValue, forKey: "dl_mode") } }
    @Published var muted: Bool { didSet { UserDefaults.standard.set(muted, forKey: "dl_muted"); Sound.shared.setMuted(muted) } }
    @Published var musicOn: Bool { didSet { UserDefaults.standard.set(musicOn, forKey: "dl_music"); Sound.shared.setMusic(musicOn) } }
    @Published var stickers: [String] { didSet { UserDefaults.standard.set(stickers, forKey: "dl_stickers") } }
    /// Pages a sticker has already been awarded for, so a page can't farm stickers.
    @Published var completedPages: Set<String> { didSet { UserDefaults.standard.set(Array(completedPages), forKey: "dl_completed") } }
    /// Transient: shows a gentle "color a little first" nudge when Done is tapped on a blank page.
    @Published var blankNudge = false
    /// Bumped after a completion so the Home gallery refreshes its My Art count.
    @Published var artVersion = 0

    @Published var celebrate = false
    @Published var earnedSticker = "⭐"
    @Published var showStickers = false
    @Published var showArt = false                 // My Art gallery overlay

    // Grown-up gate: a queued action runs only after the math challenge is passed.
    @Published var gatePending = false
    @Published var photoPickerPending = false      // bound to the system PhotosPicker, set only after the gate
    private var gateAction: (() -> Void)?
    /// In-memory unlock window so a grown-up isn't re-challenged for every gated action in
    /// quick succession. Never persisted (resets on relaunch) and eagerly closed on Home /
    /// backgrounding so a stray later tap can't slip through to Photos.
    private var grownUpUntil: Date? = nil

    func requestGrownUp(_ action: @escaping () -> Void) {
        if let until = grownUpUntil, until > Date() {     // still unlocked -> run immediately
            Sound.shared.play(.tap)
            action()
            return
        }
        Sound.shared.play(.tap)
        gateAction = action
        gatePending = true
    }
    func gatePassed() {
        gatePending = false
        grownUpUntil = Date().addingTimeInterval(120)     // open a 2-minute unlock window
        let a = gateAction; gateAction = nil
        a?()
    }
    func gateCancelled() {
        gatePending = false
        gateAction = nil
        Sound.shared.play(.tap)
    }

    init() {
        let d = UserDefaults.standard
        mode = Mode(rawValue: d.string(forKey: "dl_mode") ?? "little") ?? .little
        muted = d.bool(forKey: "dl_muted")
        musicOn = (d.object(forKey: "dl_music") as? Bool) ?? true
        stickers = d.stringArray(forKey: "dl_stickers") ?? []
        completedPages = Set(d.stringArray(forKey: "dl_completed") ?? [])
        userPages = UserPageStore.shared.load()
    }

    /// Import a photo / file as a coloring page and open it. The photo is downscaled, then run
    /// through line-art extraction (grayscale -> threshold -> morphological close) so the child
    /// colours a clean, properly-bounded outline instead of flooding the whole sheet.
    func addImagePage(_ image: UIImage) {
        let barrier = image.downscaled(max: 1100).lineArt()
        let page = UserPageStore.shared.save(name: "My Picture", theme: "mine", image: barrier)
        userPages.insert(page, at: 0)
        Sound.shared.play(.save)
        current = page; screen = .color
    }

    /// Save a drawing made in the Creator as a page and open it.
    func saveCreatedPage(_ image: UIImage) {
        let page = UserPageStore.shared.save(name: "My Drawing", theme: "mine", image: image)
        userPages.insert(page, at: 0)
        Sound.shared.play(.save)
        current = page; screen = .color
    }

    func startCreator() { Sound.shared.play(.tap); screen = .create }

    func open(_ page: ColoringPage) {
        Sound.shared.play(.open)
        current = page
        celebrate = false
        screen = .color
    }

    func goHome() {
        Sound.shared.play(.tap)
        grownUpUntil = nil          // leaving the canvas closes the grown-up window
        screen = .home
    }

    /// Close the grown-up unlock window (called on background/inactive) so a backgrounded,
    /// then-resumed app can't expose Photos with a single tap.
    func lockGrownUp() { grownUpUntil = nil }

    /// Complete a page. Guards against re-entrancy (Done spam / auto+manual double-fire),
    /// refuses to reward a blank page, and awards at most one sticker per page id.
    func finishPage(pageId: String, pct: Int, art: UIImage? = nil) {
        guard !celebrate else { return }                  // overlay already up -> ignore extra taps
        guard pct > 0 else {                              // nothing colored -> gentle nudge, no reward
            blankNudge = true
            Sound.shared.play(.tap)
            return
        }
        if completedPages.insert(pageId).inserted {       // first completion of this page
            let s = Theme.stickers.randomElement() ?? "⭐"
            earnedSticker = s
            stickers.insert(s, at: 0)
        } else {
            earnedSticker = "🎉"                           // already earned; celebrate without farming
        }
        // Always (re)save the latest artwork to My Art — even on a repeat completion — so a
        // child who keeps coloring a finished page sees the newer version in the gallery.
        // The sticker is still awarded only once per page id (above), so this never farms stickers.
        if let art {
            ArtStore.shared.save(pageId: pageId, image: art)
            artVersion += 1
        }
        Sound.shared.play(.win)
        Haptics.success()
        celebrate = true
    }

    func toggleMode() { Sound.shared.play(.tap); Haptics.light(); mode = (mode == .little) ? .big : .little }
    func toggleMute() { muted.toggle() }
    func toggleMusic() { musicOn.toggle() }
}
