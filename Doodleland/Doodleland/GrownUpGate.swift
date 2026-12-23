import SwiftUI

/// A "grown-ups only" gate: a simple multiplication a young child can't solve but a
/// grown-up answers instantly. Gates the Little→Big switch and "Add a picture"
/// (which opens the full system Photos library). Tapping the backdrop or Cancel
/// dismisses without unlocking, so there's never a dead-end.
struct GrownUpGateView: View {
    let onPass: () -> Void
    let onCancel: () -> Void

    @State private var a = 7
    @State private var b = 8
    @State private var options: [Int] = [48, 56, 64]
    @State private var shake: CGFloat = 0
    @State private var appear = false

    var body: some View {
        ZStack {
            ScrimBackdrop(onTap: onCancel)

            VStack(spacing: 16) {
                Text("🔒 Grown-ups only")
                    .font(.system(size: 25, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text("Ask a grown-up to tap the answer.")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.inkMuted)
                Text("\(a) × \(b) = ?")
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .padding(.vertical, 4)
                    .modifier(ShakeEffect(travel: shake))
                HStack(spacing: 14) {
                    ForEach(options, id: \.self) { opt in
                        Button { choose(opt) } label: {
                            Text("\(opt)")
                                .font(.system(size: 28, weight: .heavy, design: .rounded))
                                .foregroundStyle(Theme.ink)
                                .frame(width: 100, height: 66)
                                .background(RoundedRectangle(cornerRadius: 18).fill(Theme.chip))
                                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: "e7e2dc"), lineWidth: 2))
                        }
                        .buttonStyle(ToyPress())
                        .accessibilityLabel("\(opt)")
                    }
                }
                BigButton(title: "Cancel", solid: false) { onCancel() }
                    .padding(.top, 4)
            }
            .padding(.vertical, 30).padding(.horizontal, 46)
            .background(RoundedRectangle(cornerRadius: 32).fill(Color.white))
            .shadow(color: .black.opacity(0.3), radius: 30, y: 20)
            // Big, obvious close so a kid who lands here by accident always has an easy way out.
            .overlay(alignment: .topTrailing) {
                RoundButton(glyph: "✕", diameter: 44, fontSize: 20, accLabel: "Close") { onCancel() }
                    .padding(16)
            }
            .scaleEffect(appear ? 1 : 0.8)
            .opacity(appear ? 1 : 0)
            .padding(40)
        }
        .onAppear {
            regenerate()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { appear = true }
        }
    }

    private func regenerate() {
        a = Int.random(in: 6...9)
        b = Int.random(in: 6...9)
        let correct = a * b
        var opts: Set<Int> = [correct]
        let deltas = [-20, -16, -12, -9, -7, 7, 9, 12, 16, 21]
        while opts.count < 3 {
            let v = correct + (deltas.randomElement() ?? 9)
            if v > 0 { opts.insert(v) }
        }
        options = opts.shuffled()
    }

    private func choose(_ opt: Int) {
        if opt == a * b {
            Sound.shared.play(.save); Haptics.success(); onPass()
        } else {
            Sound.shared.play(.erase); Haptics.soft()
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            regenerate()
        }
    }
}

/// Horizontal shake used to reject a wrong gate answer.
struct ShakeEffect: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(travel * .pi * 4), y: 0))
    }
}
