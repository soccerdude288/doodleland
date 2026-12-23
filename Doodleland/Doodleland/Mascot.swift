import SwiftUI

// MARK: - Pip the mascot (a friendly rounded star-blob, drawn as vector paths)

struct Pip: View {
    enum Mood { case happy, wow }
    var size: CGFloat = 80
    var color: Color = Theme.mascot
    var mood: Mood = .happy

    private static let blobPath = Prim.path("M50 6 C58 6 60 20 70 24 C82 28 90 22 92 34 C94 44 84 50 84 60 C84 72 92 78 84 86 C76 94 68 84 56 88 C46 92 46 98 36 94 C26 90 30 80 22 74 C12 66 4 70 6 58 C8 48 18 46 18 36 C18 24 10 18 20 12 C30 6 38 16 50 6 Z").cgPath()
    private static let smilePath = Prim.path("M40 64 Q50 74 60 64").cgPath()

    var body: some View {
        Canvas { ctx, sz in
            ctx.scaleBy(x: sz.width / 100, y: sz.height / 100)
            func ell(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
                Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry))
            }
            let blob = Path(Self.blobPath)
            ctx.fill(blob, with: .color(color))
            ctx.stroke(blob, with: .color(.black.opacity(0.12)), lineWidth: 2)
            let blink = mood == .wow
            ctx.fill(ell(38, 48, 9, blink ? 9 : 11), with: .color(.white))
            ctx.fill(ell(62, 48, 9, blink ? 9 : 11), with: .color(.white))
            ctx.fill(ell(40, 50, 4.5, 4.5), with: .color(Color(hex: "3a2a14")))
            ctx.fill(ell(64, 50, 4.5, 4.5), with: .color(Color(hex: "3a2a14")))
            ctx.fill(ell(41.5, 48.5, 1.6, 1.6), with: .color(.white))
            ctx.fill(ell(65.5, 48.5, 1.6, 1.6), with: .color(.white))
            ctx.fill(ell(28, 62, 5, 5), with: .color(Color(hex: "ff8a8a").opacity(0.7)))
            ctx.fill(ell(72, 62, 5, 5), with: .color(Color(hex: "ff8a8a").opacity(0.7)))
            if mood == .wow {
                ctx.fill(ell(50, 66, 8, 9), with: .color(Color(hex: "7a4a2a")))
            } else {
                ctx.stroke(Path(Self.smilePath), with: .color(Color(hex: "7a4a2a")),
                           style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Confetti

struct Confetti: View {
    private struct Bit {
        let x: CGFloat, size: CGFloat, color: Color, delay: Double, dur: Double, round: Bool, spin: Double
    }
    private let bits: [Bit]
    @State private var start: Date? = nil

    init(count: Int = 90) {
        let cols = ["ff6b6b", "ffd23e", "4ecdc4", "7a5cff", "ff8fcf", "5ad469", "ff9f43"].map { Color(hex: $0) }
        bits = (0..<count).map { i in
            Bit(x: .random(in: 0...1), size: .random(in: 8...20), color: cols[i % cols.count],
                delay: .random(in: 0...0.6), dur: .random(in: 1.8...3.4), round: Bool.random(),
                spin: .random(in: 1...1.5) * 540)
        }
    }

    var body: some View {
        TimelineView(.animation) { tl in
            Canvas { ctx, sz in
                guard let start else { return }
                let elapsed = tl.date.timeIntervalSince(start)
                for b in bits {
                    let p = (elapsed - b.delay) / b.dur
                    if p < 0 || p > 1.1 { continue }
                    let y = -20 + (sz.height + 60) * CGFloat(min(p, 1))
                    let x = b.x * sz.width
                    let h = b.round ? b.size : b.size * 0.5
                    var rectPath = Path(roundedRect: CGRect(x: -b.size / 2, y: -h / 2, width: b.size, height: h),
                                        cornerRadius: b.round ? b.size / 2 : 2)
                    let tf = CGAffineTransform(translationX: x, y: y).rotated(by: b.spin * .pi / 180 * p)
                    rectPath = rectPath.applying(tf)
                    ctx.fill(rectPath, with: .color(b.color.opacity(0.9)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { start = Date() }
    }
}

// MARK: - Celebration overlay

struct CelebrationView: View {
    let pageName: String
    let sticker: String
    var mascotColor: Color = Theme.mascot
    let onMore: () -> Void
    let onKeep: () -> Void

    @State private var appear = false
    @State private var bob = false

    var body: some View {
        ZStack {
            ScrimBackdrop()   // celebration has no tap-to-dismiss; the buttons are the exit
            Confetti()
            VStack(spacing: 6) {
                Pip(size: 120, color: mascotColor, mood: .wow)
                    .offset(y: bob ? -10 : 0)
                Text(sticker).font(.system(size: 60))
                Text("You did it!")
                    .font(.system(size: 38, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                (Text("Your ").foregroundColor(Theme.inkMuted)
                    + Text(pageName).foregroundColor(Theme.ink).bold()
                    + Text(" looks amazing.").foregroundColor(Theme.inkMuted))
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .padding(.bottom, 16)
                HStack(spacing: 14) {
                    BigButton(title: "More pages", solid: false) { Sound.shared.play(.tap); onMore() }
                    BigButton(title: "Keep coloring", solid: true) { Sound.shared.play(.tap); onKeep() }
                }
            }
            .padding(.vertical, 30).padding(.horizontal, 50)
            .background(RoundedRectangle(cornerRadius: 36).fill(Color.white))
            .shadow(color: .black.opacity(0.35), radius: 40, y: 30)
            .scaleEffect(appear ? 1 : 0.6)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.62)) { appear = true }
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { bob = true }
        }
    }
}

// MARK: - Sticker book overlay

struct StickerBookView: View {
    let stickers: [String]   // earned emoji, newest first
    let onClose: () -> Void

    private let cols = Array(repeating: GridItem(.flexible(), spacing: 14), count: 6)

    var body: some View {
        ZStack {
            ScrimBackdrop(onTap: onClose)
            VStack(spacing: 6) {
                Text("My Sticker Book")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text(stickers.isEmpty
                     ? "Finish a coloring page to earn your first sticker!"
                     : "You've collected \(stickers.count) sticker\(stickers.count > 1 ? "s" : "")!")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.bottom, 12)
                let slots = max(12, Int(ceil(Double(stickers.count) / 6)) * 6)
                ScrollView {
                    LazyVGrid(columns: cols, spacing: 14) {
                        ForEach(0..<slots, id: \.self) { i in
                            let filled = i < stickers.count
                            RoundedRectangle(cornerRadius: 20)
                                .fill(filled ? Color.white : Theme.chip)
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(
                                    Group {
                                        if filled {
                                            Text(stickers[i]).font(.system(size: 38))
                                        } else {
                                            // Faint ghost star so a kid sees the slot is a collectible-to-be.
                                            Image(systemName: "star.fill")
                                                .font(.system(size: 30))
                                                .foregroundStyle(Theme.accent.opacity(0.18))
                                        }
                                    }
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20)
                                        .stroke(filled ? Theme.accent : Theme.accent.opacity(0.18),
                                                style: StrokeStyle(lineWidth: filled ? 3 : 2, dash: filled ? [] : [6, 5]))
                                )
                                .accessibilityElement()
                                .accessibilityLabel(filled ? "Sticker \(stickers[i])" : "Empty sticker slot")
                        }
                    }
                    .padding(4)
                }
                .frame(maxHeight: 360)
            }
            .padding(.vertical, 30).padding(.horizontal, 40)
            .frame(maxWidth: 620)
            .background(RoundedRectangle(cornerRadius: 36).fill(Color.white))
            .shadow(color: .black.opacity(0.35), radius: 40, y: 30)
            .overlay(alignment: .topTrailing) {
                RoundButton(glyph: "✕", diameter: 44, fontSize: 20, accLabel: "Close") { onClose() }
                    .padding(16)
            }
            .padding(40)
        }
    }
}
