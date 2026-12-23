import SwiftUI

/// Clean, intentional scrim behind a full-screen modal card. A soft frosted blur of the
/// scene (`.ultraThinMaterial`) under a *light* warm-ink dim — so the background reads as
/// gently pushed back (not a muddy flat wash) and the white card pops. Pass `tap` to make
/// the backdrop dismiss-on-tap; omit it for non-dismissable scrims.
struct ScrimBackdrop: View {
    var dim: Double = 0.28
    var onTap: (() -> Void)? = nil
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            Color(hex: "2a1d12").opacity(dim)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .modifier(TapDismiss(onTap: onTap))
    }
    private struct TapDismiss: ViewModifier {
        let onTap: (() -> Void)?
        func body(content: Content) -> some View {
            if let onTap { content.onTapGesture(perform: onTap) }
            else { content }
        }
    }
}

/// Simple wrapping flow layout: lays children left-to-right and wraps to a new line when
/// the row is full, so a row of chips is always fully visible (no hidden horizontal scroll).
struct FlowLayout: Layout {
    var spacing: CGFloat = 10
    var lineSpacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, totalW: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW {        // wrap
                y += rowH + lineSpacing; x = 0; rowH = 0
            }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            totalW = max(totalW, x - spacing)
        }
        return CGSize(width: min(totalW, maxW), height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxW = bounds.width
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > maxW {
                y += rowH + lineSpacing; x = 0; rowH = 0
            }
            v.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), anchor: .topLeading,
                    proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

// Chunky "toy" press feedback (scale down on press).
struct ToyPress: ButtonStyle {
    var scale: CGFloat = 0.93
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.18, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Pill button: solid accent or white ghost, with a chunky offset shadow.
struct BigButton: View {
    let title: String
    var solid: Bool = true
    var disabled: Bool = false
    var fontSize: CGFloat = 19
    let action: () -> Void

    // Disabled solid buttons stay clearly VISIBLE (a soft muted pill with legible dark
    // text) rather than fading to a near-invisible ghost, so a child/parent can see the
    // control exists and snaps to a confident coral once it becomes enabled.
    private var fill: Color {
        if disabled && solid { return Color(hex: "ead9d2") }   // muted, still obviously a button
        return solid ? Theme.accentStrong : Color.white
    }
    private var textColor: Color {
        if disabled && solid { return Theme.inkMuted }
        return solid ? .white : Theme.ink
    }

    var body: some View {
        Button(action: { if !disabled { action() } }) {
            Text(title)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .foregroundStyle(textColor)
                .padding(.vertical, 12).padding(.horizontal, 22)
                .background(
                    // Deeper coral behind white text so the CTA meets WCAG AA (4.59:1).
                    Capsule().fill(fill)
                )
                .overlay(
                    Capsule().stroke(Color(hex: "e7e2dc"), lineWidth: solid ? 0 : 2)
                )
                .shadow(color: .black.opacity(solid && !disabled ? 0.12 : 0), radius: 0, x: 0, y: 6)
        }
        .buttonStyle(ToyPress())
        .opacity(disabled && !solid ? 0.4 : 1)
        .disabled(disabled)
    }
}

/// Round white button with a glyph (back, undo, clear, close…).
struct RoundButton: View {
    let glyph: String
    var systemImage: String? = nil   // when set, render a crisp SF Symbol instead of the glyph
    var diameter: CGFloat = 52
    var fontSize: CGFloat = 24
    var glyphColor: Color = Theme.ink
    var ringColor: Color = Color(hex: "efeae3")
    var fillColor: Color = .white
    var accLabel: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let systemImage {
                    Image(systemName: systemImage).font(.system(size: fontSize, weight: .bold))
                } else {
                    Text(glyph).font(.system(size: fontSize, weight: .bold, design: .rounded))
                }
            }
            .foregroundStyle(glyphColor)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(fillColor))
            .overlay(Circle().stroke(ringColor, lineWidth: 2))
            .shadow(color: .black.opacity(0.10), radius: 1.5, x: 0, y: 3)
        }
        .buttonStyle(ToyPress(scale: 0.9))
        .accessibilityLabel(accLabel.isEmpty ? glyph : accLabel)
    }
}

/// Segmented Little / Big toggle.
struct ModeToggle: View {
    @Binding var mode: Mode
    var small: Bool = false
    var onChange: () -> Void = {}
    /// If set, switching INTO Big mode routes through this (the grown-up gate) instead
    /// of flipping immediately. Switching back to Little is always free.
    var requestBig: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 4) {
            seg(.little, "🐣", "Little")
            seg(.big, "🦉", "Big")
        }
        .padding(5)
        .background(Capsule().fill(Color.white))
        .overlay(Capsule().stroke(Color(hex: "efeae3"), lineWidth: 2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Age mode")
    }

    @ViewBuilder private func seg(_ m: Mode, _ emoji: String, _ label: String) -> some View {
        let on = mode == m
        Button {
            if m == .big, mode != .big, let requestBig {
                requestBig()                 // gated; the gate flips the mode on success
            } else {
                Sound.shared.play(.tap); Haptics.light()
                mode = m; onChange()
            }
        } label: {
            HStack(spacing: 6) {
                Text(emoji).font(.system(size: small ? 18 : 18))
                if !small { Text(label).font(.system(size: 17, weight: .bold, design: .rounded)) }
            }
            .foregroundStyle(on ? .white : Color(hex: "9a8f86"))
            .padding(.vertical, 13)
            .padding(.horizontal, small ? 14 : 18)
            .background(Capsule().fill(on ? Theme.accent : .clear))
        }
        .buttonStyle(ToyPress())
        .accessibilityLabel(m == .little ? "Little kid mode" : "Big kid mode")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Music + sound round toggles.
struct AudioToggles: View {
    let muted: Bool
    let musicOn: Bool
    var compact: Bool = false
    let onMusic: () -> Void
    let onSound: () -> Void

    var body: some View {
        HStack(spacing: compact ? 6 : 8) {
            btn(musicOn ? "🎵" : "🎶", on: musicOn, label: musicOn ? "Music on" : "Music off", action: onMusic)
            btn(muted ? "🔇" : "🔊", on: !muted, label: muted ? "Sound off" : "Sound on", action: onSound)
        }
    }

    private func btn(_ glyph: String, on: Bool, label: String, action: @escaping () -> Void) -> some View {
        let d: CGFloat = compact ? 44 : 48
        return Button(action: action) {
            Text(glyph)
                .font(.system(size: compact ? 19 : 22))
                .frame(width: d, height: d)
                .background(Circle().fill(Color.white))
                .overlay(Circle().stroke(on ? Theme.accent : Color(hex: "efeae3"), lineWidth: 2))
                .shadow(color: .black.opacity(0.08), radius: 0, x: 0, y: 4)
                .opacity(on ? 1 : 0.55)
                .grayscale(on ? 0 : 0.4)
        }
        .buttonStyle(ToyPress(scale: 0.9))
        .accessibilityLabel(label)
    }
}
