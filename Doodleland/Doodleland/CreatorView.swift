import SwiftUI
import UIKit

enum CreatorTool: Equatable { case draw, erase, stamp(String) }

final class CreatorController: ObservableObject {
    weak var view: CreatorCanvasView?
    @Published var isEmpty = true
    func undo() { view?.doUndo() }
    func clear() { view?.doClear() }
    func export() -> UIImage? { view?.exportImage() }
}

struct CreatorView: View {
    @EnvironmentObject var app: AppState
    @StateObject private var c = CreatorController()
    @State private var tool: CreatorTool = .draw
    @State private var size: CGFloat = 9

    private let stamps: [(id: String, glyph: String)] = [
        ("circle", "○"), ("square", "□"), ("triangle", "△"),
        ("star", "☆"), ("heart", "♡"), ("flower", "✿"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            topBar
            HStack(spacing: 16) {
                rail
                stage
            }
            .padding(.horizontal, 22).padding(.bottom, 22)
        }
        .padding(.top, 14)
        .onAppear { Haptics.prepare() }
    }

    private var topBar: some View {
        HStack(spacing: 18) {
            RoundButton(glyph: "←", systemImage: "arrow.backward", diameter: 48, accLabel: "Back to pages") { Sound.shared.play(.tap); app.screen = .home }
            HStack(spacing: 12) {
                Pip(size: 42)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Make a page").font(.system(size: 24, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink)
                    Text("Draw with thick black lines so it's easy to color later!")
                        .font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(Theme.inkMuted)
                }
            }
            Spacer()
            RoundButton(glyph: "↶", systemImage: "arrow.uturn.backward", diameter: 46, accLabel: "Undo") { c.undo() }
            RoundButton(glyph: "🗑", diameter: 46, fontSize: 21,
                        ringColor: Color(hex: "ffb3a8"), fillColor: Color(hex: "fff0ee"), accLabel: "Clear") { c.clear() }
            BigButton(title: "Save & color", solid: true, disabled: c.isEmpty) {
                if let img = c.export() { app.saveCreatedPage(img) }
            }
        }
        .padding(.horizontal, 22).padding(.bottom, 12)
    }

    private var rail: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                railButton("✏️", "Outline", isOn: tool == .draw) { tool = .draw }
                railButton("🧽", "Erase", isOn: tool == .erase) { tool = .erase }
                Text("STAMPS").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: "8b8178")).padding(.top, 12)
                // Chunky 2-up stamp grid sized to match the coloring screen's tool rail.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2), spacing: 10) {
                    ForEach(stamps, id: \.id) { s in
                        let on = tool == .stamp(s.id)
                        Button {
                            tool = .stamp(s.id); Sound.shared.play(.tool); Haptics.light()
                        } label: {
                            Text(s.glyph).font(.system(size: 40))
                                .foregroundStyle(on ? .white : Theme.ink)
                                .frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
                                .background(RoundedRectangle(cornerRadius: 18).fill(on ? Theme.accent : Color.white))
                                .shadow(color: .black.opacity(on ? 0.14 : 0.06), radius: 0, y: on ? 5 : 4)
                        }
                        .buttonStyle(ToyPress(scale: 0.94))
                        .accessibilityLabel("\(s.id) stamp")
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                Text("SIZE").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: "8b8178")).padding(.top, 12)
                // Big size swatches matching the coloring screen's 62pt size rail.
                HStack(spacing: 12) {
                    ForEach([5, 9, 16], id: \.self) { sz in
                        let on = Int(size) == sz
                        Button { size = CGFloat(sz); Sound.shared.play(.tap); Haptics.light() } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 18).fill(Color.white).frame(width: 62, height: 62)
                                    .overlay(on ? RoundedRectangle(cornerRadius: 18).stroke(Theme.accent, lineWidth: 3) : nil)
                                    .shadow(color: .black.opacity(0.06), radius: 0, y: 4)
                                Circle().fill(Theme.ink).frame(width: CGFloat(sz) * 1.4 + 8, height: CGFloat(sz) * 1.4 + 8)
                            }
                        }
                        .buttonStyle(ToyPress(scale: 0.92))
                        .accessibilityLabel(sz == 5 ? "Thin" : (sz == 9 ? "Medium" : "Thick"))
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            .padding(4)
        }
        .frame(width: 220)
    }

    private func railButton(_ icon: String, _ label: String, isOn: Bool, _ action: @escaping () -> Void) -> some View {
        Button { action(); Sound.shared.play(.tool); Haptics.light() } label: {
            HStack(spacing: 10) {
                Text(icon).font(.system(size: 22))
                Text(label).font(.system(size: 17, weight: .bold, design: .rounded))
                Spacer()
            }
            .foregroundStyle(isOn ? .white : Color(hex: "8b8178"))
            .padding(.vertical, 12).padding(.horizontal, 14)
            .background(RoundedRectangle(cornerRadius: 16).fill(isOn ? Theme.accent : Color.white))
            .shadow(color: .black.opacity(0.06), radius: 0, y: 4)
        }
        .buttonStyle(ToyPress(scale: 0.96))
    }

    private var stage: some View {
        CreatorCanvas(tool: tool, size: size, controller: c)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 24).fill(Color.white.opacity(0.4)))
            // Faint "draw here" ghost so a young child knows the empty canvas is for drawing.
            // Disappears the moment the first stroke lands; never blocks touches.
            .overlay {
                if c.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "scribble.variable")
                            .font(.system(size: 64, weight: .regular))
                            .foregroundStyle(Theme.ink.opacity(0.14))
                        Text("Draw here!")
                            .font(.system(size: 26, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.ink.opacity(0.18))
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            // The underlying CreatorCanvasView already exposes the "Drawing canvas"
            // accessibility element; don't add a second matching label here (the overlay
            // stops the two from auto-merging, which would yield a duplicate element).
    }
}

struct CreatorCanvas: UIViewRepresentable {
    var tool: CreatorTool
    var size: CGFloat
    let controller: CreatorController

    func makeUIView(context: Context) -> CreatorCanvasView {
        let v = CreatorCanvasView()
        v.controller = controller
        controller.view = v
        v.tool = tool; v.brushSize = size
        return v
    }
    func updateUIView(_ v: CreatorCanvasView, context: Context) {
        v.tool = tool; v.brushSize = size; controller.view = v
    }
}

final class CreatorCanvasView: UIView {
    static let CW: CGFloat = 1040, CH: CGFloat = 720
    private let sc: CGFloat = 1.5
    private var ctx: CGContext?
    private var image: UIImage?
    private var built = false
    private var drawing = false
    private var last = CGPoint.zero
    private var undoStack: [(image: UIImage?, isEmpty: Bool)] = []

    var tool: CreatorTool = .draw
    var brushSize: CGFloat = 9
    weak var controller: CreatorController?

    override init(frame: CGRect) { super.init(frame: frame); commonInit() }
    required init?(coder: NSCoder) { super.init(coder: coder); commonInit() }
    private func commonInit() {
        backgroundColor = .clear; isMultipleTouchEnabled = false; contentMode = .redraw
        isAccessibilityElement = true; accessibilityLabel = "Drawing canvas"; accessibilityTraits = .allowsDirectInteraction
    }
    override var isOpaque: Bool { get { false } set {} }

    override func layoutSubviews() { super.layoutSubviews(); buildIfNeeded() }
    private func buildIfNeeded() {
        guard !built, bounds.width > 1 else { return }
        built = true
        let wPx = Int(Self.CW * sc), hPx = Int(Self.CH * sc)
        guard let c = CGContext(data: nil, width: wPx, height: hPx, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        c.translateBy(x: 0, y: CGFloat(hPx)); c.scaleBy(x: 1, y: -1); c.scaleBy(x: sc, y: sc)
        c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: Self.CW, height: Self.CH))
        c.setLineCap(.round); c.setLineJoin(.round)
        ctx = c; refresh(); setNeedsDisplay()
    }
    private func refresh() { if let cg = ctx?.makeImage() { image = UIImage(cgImage: cg) } }

    private func fit() -> (s: CGFloat, ox: CGFloat, oy: CGFloat) {
        let s = min(bounds.width / Self.CW, bounds.height / Self.CH)
        return (s, (bounds.width - Self.CW * s) / 2, (bounds.height - Self.CH * s) / 2)
    }
    private func toCanvas(_ p: CGPoint) -> CGPoint { let f = fit(); return CGPoint(x: (p.x - f.ox) / f.s, y: (p.y - f.oy) / f.s) }

    override func draw(_ rect: CGRect) {
        let f = fit()
        image?.draw(in: CGRect(x: f.ox, y: f.oy, width: Self.CW * f.s, height: Self.CH * f.s))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, let c = ctx else { return }
        snapshot()
        if controller?.isEmpty == true { controller?.isEmpty = false }
        let p = toCanvas(t.location(in: self))
        switch tool {
        case .draw, .erase:
            drawing = true; last = p; strokeSeg(c, p, CGPoint(x: p.x + 0.1, y: p.y + 0.1))
        case .stamp(let kind):
            drawStamp(c, kind, p, 16 + brushSize * 4)
        }
        refresh(); setNeedsDisplay()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard drawing, let t = touches.first, let c = ctx else { return }
        for ct in (event?.coalescedTouches(for: t) ?? [t]) {
            let p = toCanvas(ct.location(in: self)); strokeSeg(c, last, p); last = p
        }
        refresh(); setNeedsDisplay()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { drawing = false }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { drawing = false }

    private func strokeSeg(_ c: CGContext, _ a: CGPoint, _ b: CGPoint) {
        if case .erase = tool { c.setStrokeColor(UIColor.white.cgColor); c.setLineWidth(brushSize * 3) }
        else { c.setStrokeColor(UIColor(hex: "2b2b2b").cgColor); c.setLineWidth(brushSize) }
        c.beginPath(); c.move(to: a); c.addLine(to: b); c.strokePath()
    }
    private func drawStamp(_ c: CGContext, _ kind: String, _ p: CGPoint, _ r: CGFloat) {
        c.setStrokeColor(UIColor(hex: "2b2b2b").cgColor); c.setLineWidth(7)
        let path = CGMutablePath()
        switch kind {
        case "circle": path.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        case "square": path.addRect(CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        case "triangle":
            path.move(to: CGPoint(x: p.x, y: p.y - r)); path.addLine(to: CGPoint(x: p.x + r, y: p.y + r))
            path.addLine(to: CGPoint(x: p.x - r, y: p.y + r)); path.closeSubpath()
        case "star":
            for i in 0..<10 {
                let ang = -CGFloat.pi / 2 + CGFloat(i) * CGFloat.pi / 5
                let rad = i % 2 == 1 ? r * 0.45 : r
                let pt = CGPoint(x: p.x + cos(ang) * rad, y: p.y + sin(ang) * rad)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.closeSubpath()
        case "heart":
            path.move(to: CGPoint(x: p.x, y: p.y + r * 0.7))
            path.addCurve(to: CGPoint(x: p.x, y: p.y - r * 0.35), control1: CGPoint(x: p.x - r * 1.3, y: p.y - r * 0.4), control2: CGPoint(x: p.x - r * 0.4, y: p.y - r))
            path.addCurve(to: CGPoint(x: p.x, y: p.y + r * 0.7), control1: CGPoint(x: p.x + r * 0.4, y: p.y - r), control2: CGPoint(x: p.x + r * 1.3, y: p.y - r * 0.4))
            path.closeSubpath()
        case "flower":
            for i in 0..<6 {
                let a = CGFloat(i) * CGFloat.pi / 3
                path.addEllipse(in: CGRect(x: p.x + cos(a) * r * 0.6 - r * 0.4, y: p.y + sin(a) * r * 0.6 - r * 0.4, width: r * 0.8, height: r * 0.8))
            }
            path.addEllipse(in: CGRect(x: p.x - r * 0.32, y: p.y - r * 0.32, width: r * 0.64, height: r * 0.64))
        default: break
        }
        c.addPath(path); c.strokePath()
    }

    private func snapshot() {
        undoStack.append((image, controller?.isEmpty ?? true))
        if undoStack.count > 16 { undoStack.removeFirst() }
    }
    private func restore(to img: UIImage?) {
        guard let c = ctx else { return }
        let wPx = c.width, hPx = c.height
        c.saveGState(); c.concatenate(c.ctm.inverted())
        c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: wPx, height: hPx))
        if let cg = img?.cgImage { c.translateBy(x: 0, y: CGFloat(hPx)); c.scaleBy(x: 1, y: -1); c.draw(cg, in: CGRect(x: 0, y: 0, width: wPx, height: hPx)) }
        c.restoreGState()
        image = img
    }
    func doUndo() {
        guard let previous = undoStack.popLast() else { return }
        restore(to: previous.image)
        controller?.isEmpty = previous.isEmpty
        Sound.shared.play(.tap); setNeedsDisplay()
    }
    func doClear() {
        snapshot()
        guard let c = ctx else { return }
        let wPx = c.width, hPx = c.height
        c.saveGState(); c.concatenate(c.ctm.inverted())
        c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 0, y: 0, width: wPx, height: hPx))
        c.restoreGState()
        refresh(); controller?.isEmpty = true
        Sound.shared.play(.tap); setNeedsDisplay()
    }
    func exportImage() -> UIImage? {
        guard let cg = ctx?.makeImage() else { return image }
        return UIImage(cgImage: cg)
    }
}
