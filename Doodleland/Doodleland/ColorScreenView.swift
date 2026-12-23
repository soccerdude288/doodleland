import SwiftUI

struct ColorScreenView: View {
    @EnvironmentObject var app: AppState
    let page: ColoringPage

    @State private var tool: Tool = .crayon
    @State private var colorHex = "ff5a5a"
    @State private var size: CGFloat = 16
    @State private var pct = 0
    @State private var showClearConfirm = false
    @StateObject private var engine = EngineController()

    private var hint: String {
        if app.mode == .big { return "Big-kid mode: color anywhere you like!" }
        return page.bg != nil
            ? "Pick a color and scribble away!"
            : "Tap inside a shape, or color — it stays in the lines!"
    }

    var body: some View {
        ZStack {
            VStack(spacing: 8) {
                topBar
                HStack(spacing: 12) {
                    toolRail
                    stage
                    sizeRail
                }
                .padding(.horizontal, 16)
                colorTray
            }
            .padding(.top, 12)

            if showClearConfirm { clearConfirm.transition(.opacity) }
            if app.blankNudge { blankNudge.transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.2), value: app.blankNudge)
        .onAppear {
            Haptics.prepare()
            #if DEBUG
            if ProcessInfo.processInfo.environment["DL_CLEARCONFIRM"] != nil { showClearConfirm = true }
            #endif
        }
        .animation(.easeInOut(duration: 0.2), value: showClearConfirm)
    }

    // Brief, friendly nudge when "Done!" is tapped on a blank page (no reward given).
    private var blankNudge: some View {
        VStack {
            Spacer()
            HStack(spacing: 10) {
                Pip(size: 40, mood: .wow)
                Text("Color a little first! 🎨")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
            }
            .padding(.vertical, 12).padding(.horizontal, 20)
            .background(Capsule().fill(Color.white))
            .shadow(color: Color(hex: "3c2820").opacity(0.2), radius: 14, y: 8)
            .padding(.bottom, 96)
        }
        .allowsHitTesting(false)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { app.blankNudge = false } }
    }

    // Kid-friendly confirm so an accidental tap on the trash doesn't wipe the picture.
    private var clearConfirm: some View {
        ZStack {
            ScrimBackdrop(dim: 0.4, onTap: { showClearConfirm = false })
            VStack(spacing: 12) {
                Pip(size: 76, mood: .wow)
                Text("Start over?")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                Text("This clears your whole picture.")
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.inkMuted)
                    .padding(.bottom, 6)
                HStack(spacing: 14) {
                    BigButton(title: "Keep my picture", solid: true) {
                        Sound.shared.play(.tap); showClearConfirm = false
                    }
                    BigButton(title: "Clear it", solid: false) {
                        showClearConfirm = false; engine.clear()
                    }
                }
            }
            .padding(.vertical, 28).padding(.horizontal, 44)
            .background(RoundedRectangle(cornerRadius: 32).fill(Color.white))
            .shadow(color: .black.opacity(0.3), radius: 30, y: 20)
        }
    }

    // MARK: top bar

    private var topBar: some View {
        HStack(spacing: 12) {
            RoundButton(glyph: "←", systemImage: "arrow.backward", diameter: 48, accLabel: "Back to pages") { app.goHome() }
            Text(page.name)
                .font(.system(size: 24, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .fixedSize()
            modeBadge
            progressBar
                .layoutPriority(-1)

            // Destructive "Start over" lives in its own cluster, deliberately spaced away
            // from Undo so a child can't mis-tap the trash while undoing a single stroke.
            RoundButton(glyph: "🗑", diameter: 46, fontSize: 21,
                        ringColor: Color(hex: "ffb3a8"), fillColor: Color(hex: "fff0ee"),
                        accLabel: "Start over") {
                if pct > 0 { Sound.shared.play(.tap); showClearConfirm = true } else { engine.clear() }
            }
            .padding(.leading, 4)

            // Safe action cluster: grouped audio toggles, Undo, then the primary Done.
            HStack(spacing: 10) {
                AudioToggles(muted: app.muted, musicOn: app.musicOn, compact: true,
                             onMusic: { Sound.shared.play(.tap); app.toggleMusic() },
                             onSound: { Sound.shared.play(.tap); app.toggleMute() })
                RoundButton(glyph: "↶", systemImage: "arrow.uturn.backward", diameter: 46, accLabel: "Undo") { engine.undo() }
                BigButton(title: "Done!", solid: true, fontSize: 19) {
                    // Raster/imported pages have no region progress, so fall back to "any art drawn".
                    // Vector pages MUST use real coverage-gated pct — otherwise a single tiny stroke
                    // (which sets hasArt() but leaves pct == 0 until a region crosses the coverage bar)
                    // would trigger a full celebration, re-opening the "celebration too easy" issue.
                    let effPct = pct > 0 ? pct : (page.bg != nil && engine.hasArt() ? 100 : 0)
                    if effPct > 0 {
                        engine.markFinished()
                        app.finishPage(pageId: page.id, pct: effPct, art: engine.renderFinishedArt())
                    } else {
                        app.finishPage(pageId: page.id, pct: 0)   // truly blank -> gentle nudge
                    }
                }
            }
            .padding(.leading, 8)
            .fixedSize()
        }
        .padding(.horizontal, 16)
    }

    private var modeBadge: some View {
        let little = app.mode == .little
        return Text(little ? "✨ Stays in the lines" : "🎨 Color anywhere")
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(little ? Color(hex: "2f9e57") : Color(hex: "5a6cff"))
            .padding(.vertical, 7).padding(.horizontal, 12)
            .background(Capsule().fill(little ? Color(hex: "eaf7ee") : Color(hex: "eef2ff")))
            .lineLimit(1)
            .fixedSize()
    }

    private var progressBar: some View {
        // A chunky rounded track with a soft neutral fill and a darker stroke, so it is
        // visible at 0% on the light bar. The accent fill is inset so the track frames it,
        // and keep a minimum visible nub once any progress exists.
        GeometryReader { geo in
            let trackW = geo.size.width
            let frac = max(0, min(1, CGFloat(pct) / 100))
            // Once colouring has begun, never let the fill shrink below a legible nub.
            let fillW = pct > 0 ? max(14, (trackW - 4) * frac) : 0
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.black.opacity(0.08))
                    .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.22), lineWidth: 1.5))
                Capsule()
                    .fill(Theme.accent)
                    .frame(width: fillW)
                    .padding(2)   // inset the fill so the rounded track reads as a frame around it
            }
            .animation(.easeOut(duration: 0.35), value: pct)
        }
        .frame(height: 18)        // chunky, clearly-visible rounded bar (was a thin hairline)
        .frame(minWidth: 120)     // real room so progress is legible, not starved
        .accessibilityElement()
        .accessibilityLabel("How colorful")
        .accessibilityValue("\(pct) percent")
    }

    // MARK: rails + stage

    private var toolRail: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 7) {
                ForEach(Tool.allCases) { t in
                    Button {
                        tool = t
                        Sound.shared.play(t == .eraser ? .erase : .tool); Haptics.light()
                    } label: {
                        VStack(spacing: 2) {
                            Text(t.icon).font(.system(size: 26))
                            Text(t.label)
                                .font(.system(size: 13, weight: .bold, design: .rounded))
                                .foregroundStyle(tool == t ? .white : Color(hex: "8b8178"))
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 18).fill(tool == t ? Theme.accent : Color.white))
                        .shadow(color: .black.opacity(tool == t ? 0.14 : 0.06), radius: 0, y: tool == t ? 5 : 4)
                    }
                    .buttonStyle(ToyPress(scale: 0.94))
                    .accessibilityLabel(t.label)
                    .accessibilityAddTraits(tool == t ? .isSelected : [])
                }
            }
            .padding(.horizontal, 4).padding(.vertical, 2)
        }
        .frame(width: 112)
    }

    private var stage: some View {
        ZStack(alignment: .topLeading) {
            ColoringEngineView(page: page, mode: app.mode, tool: tool, colorHex: colorHex, size: size,
                               controller: engine, onProgress: { pct = $0 },
                               onFinish: { p, art in app.finishPage(pageId: page.id, pct: p, art: art) })
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 10) {
                Pip(size: 44)
                Text(hint)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8).padding(.trailing, 8)
            .background(Capsule().fill(Color.white))
            .shadow(color: Color(hex: "3c2820").opacity(0.16), radius: 8, y: 6)
            .frame(maxWidth: 360, alignment: .leading)
            .padding(.top, 2).padding(.leading, 8)
        }
    }

    private var sizeRail: some View {
        VStack(spacing: 12) {
            Text("SIZE")
                .font(.system(size: 12, weight: .heavy, design: .rounded))
                .foregroundStyle(Color(hex: "8b8178"))
                .accessibilityHidden(true)
            ForEach([8, 16, 28], id: \.self) { sz in
                let on = Int(size) == sz
                Button {
                    size = CGFloat(sz); Sound.shared.play(.tap)
                } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18).fill(on ? Theme.accent : Color.white)
                            .frame(width: 62, height: 62)
                            .shadow(color: .black.opacity(on ? 0.14 : 0.06), radius: 0, y: on ? 5 : 4)
                            .overlay(on ? RoundedRectangle(cornerRadius: 18).stroke(Theme.accent, lineWidth: 3) : nil)
                        VStack(spacing: 3) {
                            dot(diameter: CGFloat(sz) * 0.7 + 6)
                            // A clear S / M / L label so the size control isn't just three subtle dots.
                            Text(sz == 8 ? "S" : (sz == 16 ? "M" : "L"))
                                .font(.system(size: 12, weight: .heavy, design: .rounded))
                                .foregroundStyle(on ? .white : Color(hex: "8b8178"))
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(ToyPress(scale: 0.92))
                .accessibilityLabel(sz == 8 ? "Small brush" : (sz == 16 ? "Medium brush" : "Large brush"))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .frame(width: 78)
    }

    @ViewBuilder private func dot(diameter: CGFloat) -> some View {
        if tool == .eraser {
            Circle().fill(Color(hex: "cfcfcf")).frame(width: diameter, height: diameter)
        } else if tool == .rainbow {
            Circle().fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .red], center: .center))
                .frame(width: diameter, height: diameter)
        } else {
            Circle().fill(Color(hex: colorHex)).frame(width: diameter, height: diameter)
        }
    }

    // MARK: color tray

    private var colorTray: some View {
        HStack(spacing: 12) {
            ForEach(Theme.palette, id: \.self) { hex in
                let on = colorHex == hex
                Button {
                    colorHex = hex; Sound.shared.play(.color); Haptics.light()
                } label: {
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 50, height: 50)
                        .overlay(Circle().stroke(Color(hex: "dddddd"), lineWidth: hex == "ffffff" ? 2 : 0))
                        .overlay(on ? Circle().stroke(Theme.accent, lineWidth: 4).padding(-6) : nil)
                        .scaleEffect(on ? 1.18 : 1)
                        .shadow(color: .black.opacity(0.10), radius: 0, y: 4)
                        .animation(.spring(response: 0.2, dampingFraction: 0.6), value: on)
                }
                .accessibilityLabel(Theme.colorName(hex))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            if tool == .rainbow {
                Text("🌈 Rainbow picks its own colors!")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.accent)
                    .padding(.leading, 8)
            }
        }
        .padding(.vertical, 12).padding(.horizontal, 22)
    }
}
