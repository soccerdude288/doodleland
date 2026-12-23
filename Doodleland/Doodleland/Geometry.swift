import CoreGraphics
import UIKit

// MARK: - Shape primitive

enum Prim {
    case circle(cx: CGFloat, cy: CGFloat, r: CGFloat)
    case ellipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, rot: CGFloat) // rot in degrees
    case rect(x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, rx: CGFloat)
    case poly([CGPoint])
    case path(String) // SVG path `d`

    func cgPath() -> CGPath {
        switch self {
        case let .circle(cx, cy, r):
            return CGPath(ellipseIn: CGRect(x: cx - r, y: cy - r, width: 2 * r, height: 2 * r), transform: nil)
        case let .ellipse(cx, cy, rx, ry, rot):
            let rect = CGRect(x: cx - rx, y: cy - ry, width: 2 * rx, height: 2 * ry)
            if rot == 0 {
                return CGPath(ellipseIn: rect, transform: nil)
            }
            var t = CGAffineTransform(translationX: cx, y: cy)
                .rotated(by: rot * .pi / 180)
                .translatedBy(x: -cx, y: -cy)
            return CGPath(ellipseIn: rect, transform: &t)
        case let .rect(x, y, w, h, rx):
            let r = min(rx, w / 2, h / 2)
            return CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                          cornerWidth: r, cornerHeight: r, transform: nil)
        case let .poly(points):
            let p = CGMutablePath()
            guard let first = points.first else { return p }
            p.move(to: first)
            for pt in points.dropFirst() { p.addLine(to: pt) }
            p.closeSubpath()
            return p
        case let .path(d):
            return SVGPath.parse(d)
        }
    }
}

// MARK: - Page model

struct Region: Identifiable {
    let id: String
    let prim: Prim
}

struct Decor {
    let prim: Prim
    var fill: UIColor?
    var stroke: UIColor?
    var sw: CGFloat
}

struct ColoringPage: Identifiable {
    let id: String
    let theme: String
    let name: String
    let w: CGFloat
    let h: CGFloat
    let regions: [Region]
    let decor: [Decor]
    var bg: UIImage? = nil   // raster background for created / imported pages
}

extension ColoringPage {
    /// Render this page's line art (black outlines + decor on white, no fills) to a
    /// raster "blank coloring page" — used to test flood fill and as a clean export.
    func lineArtImage(scale: CGFloat = 2) -> UIImage {
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = scale; fmt.opaque = true
        let r = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt)
        return r.image { rctx in
            let ctx = rctx.cgContext
            ctx.setFillColor(UIColor.white.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.setStrokeColor(UIColor(hex: "2b2b2b").cgColor); ctx.setLineWidth(6)
            for reg in regions { ctx.addPath(reg.prim.cgPath()); ctx.strokePath() }
            for d in decor {
                let p = d.prim.cgPath()
                if let f = d.fill { ctx.addPath(p); ctx.setFillColor(f.cgColor); ctx.fillPath() }
                if let s = d.stroke, d.sw > 0 { ctx.addPath(p); ctx.setStrokeColor(s.cgColor); ctx.setLineWidth(d.sw); ctx.strokePath() }
            }
        }
    }
}

// MARK: - SVG path parser  (M,m,L,l,H,h,V,v,C,c,S,s,Q,q,T,t,A,a,Z,z)

enum SVGPath {
    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        let tokens = tokenize(d)
        var i = 0
        var cmd: Character = " "
        var current = CGPoint.zero
        var start = CGPoint.zero
        var lastCubic: CGPoint? = nil
        var lastQuad: CGPoint? = nil

        func num() -> CGFloat {
            defer { i += 1 }
            return i < tokens.count ? (tokens[i].value ?? 0) : 0
        }
        func isCommandNext() -> Bool { i < tokens.count && tokens[i].cmd != nil }

        while i < tokens.count {
            if let c = tokens[i].cmd { cmd = c; i += 1 }
            let rel = cmd.isLowercase
            switch Character(cmd.lowercased()) {
            case "m":
                var x = num(); var y = num()
                if rel { x += current.x; y += current.y }
                current = CGPoint(x: x, y: y); start = current
                path.move(to: current)
                lastCubic = nil; lastQuad = nil
                // additional pairs after a moveto are implicit linetos
                while !isCommandNext() && i < tokens.count {
                    var lx = num(); var ly = num()
                    if rel { lx += current.x; ly += current.y }
                    current = CGPoint(x: lx, y: ly)
                    path.addLine(to: current)
                }
                lastCubic = nil; lastQuad = nil
            case "l":
                repeat {
                    var x = num(); var y = num()
                    if rel { x += current.x; y += current.y }
                    current = CGPoint(x: x, y: y); path.addLine(to: current)
                } while !isCommandNext() && i < tokens.count
                lastCubic = nil; lastQuad = nil
            case "h":
                repeat {
                    var x = num(); if rel { x += current.x }
                    current = CGPoint(x: x, y: current.y); path.addLine(to: current)
                } while !isCommandNext() && i < tokens.count
                lastCubic = nil; lastQuad = nil
            case "v":
                repeat {
                    var y = num(); if rel { y += current.y }
                    current = CGPoint(x: current.x, y: y); path.addLine(to: current)
                } while !isCommandNext() && i < tokens.count
                lastCubic = nil; lastQuad = nil
            case "c":
                repeat {
                    var x1 = num(); var y1 = num(); var x2 = num(); var y2 = num(); var x = num(); var y = num()
                    if rel { x1 += current.x; y1 += current.y; x2 += current.x; y2 += current.y; x += current.x; y += current.y }
                    let c1 = CGPoint(x: x1, y: y1), c2 = CGPoint(x: x2, y: y2), end = CGPoint(x: x, y: y)
                    path.addCurve(to: end, control1: c1, control2: c2)
                    current = end; lastCubic = c2; lastQuad = nil
                } while !isCommandNext() && i < tokens.count
            case "s":
                repeat {
                    var x2 = num(); var y2 = num(); var x = num(); var y = num()
                    if rel { x2 += current.x; y2 += current.y; x += current.x; y += current.y }
                    let c1 = reflect(lastCubic, about: current)
                    let c2 = CGPoint(x: x2, y: y2), end = CGPoint(x: x, y: y)
                    path.addCurve(to: end, control1: c1, control2: c2)
                    current = end; lastCubic = c2; lastQuad = nil
                } while !isCommandNext() && i < tokens.count
            case "q":
                repeat {
                    var x1 = num(); var y1 = num(); var x = num(); var y = num()
                    if rel { x1 += current.x; y1 += current.y; x += current.x; y += current.y }
                    let c1 = CGPoint(x: x1, y: y1), end = CGPoint(x: x, y: y)
                    path.addQuadCurve(to: end, control: c1)
                    current = end; lastQuad = c1; lastCubic = nil
                } while !isCommandNext() && i < tokens.count
            case "t":
                repeat {
                    var x = num(); var y = num()
                    if rel { x += current.x; y += current.y }
                    let c1 = reflect(lastQuad, about: current)
                    let end = CGPoint(x: x, y: y)
                    path.addQuadCurve(to: end, control: c1)
                    current = end; lastQuad = c1; lastCubic = nil
                } while !isCommandNext() && i < tokens.count
            case "a":
                repeat {
                    let rx = num(); let ry = num(); let rot = num()
                    let large = num() != 0; let sweep = num() != 0
                    var x = num(); var y = num()
                    if rel { x += current.x; y += current.y }
                    let end = CGPoint(x: x, y: y)
                    addArc(path, from: current, rx: rx, ry: ry, phiDeg: rot, largeArc: large, sweep: sweep, to: end)
                    current = end; lastCubic = nil; lastQuad = nil
                } while !isCommandNext() && i < tokens.count
            case "z":
                path.closeSubpath(); current = start; lastCubic = nil; lastQuad = nil
            default:
                i += 1 // skip unknown
            }
        }
        return path
    }

    private static func reflect(_ ctrl: CGPoint?, about p: CGPoint) -> CGPoint {
        guard let c = ctrl else { return p }
        return CGPoint(x: 2 * p.x - c.x, y: 2 * p.y - c.y)
    }

    private struct Token { var cmd: Character?; var value: CGFloat? }

    private static func tokenize(_ d: String) -> [Token] {
        var spaced = ""
        for ch in d {
            if "MLHVCSQTAZmlhvcsqtaz".contains(ch) {
                spaced += " \(ch) "
            } else if ch == "," || ch == "\n" || ch == "\t" {
                spaced += " "
            } else {
                spaced.append(ch)
            }
        }
        return spaced.split(separator: " ").map { piece -> Token in
            if piece.count == 1, let c = piece.first, "MLHVCSQTAZmlhvcsqtaz".contains(c) {
                return Token(cmd: c, value: nil)
            }
            return Token(cmd: nil, value: CGFloat(Double(piece) ?? 0))
        }
    }

    /// Append an SVG elliptical arc to `path`, approximated with cubic beziers.
    private static func addArc(_ path: CGMutablePath, from: CGPoint, rx rxIn: CGFloat, ry ryIn: CGFloat,
                               phiDeg: CGFloat, largeArc: Bool, sweep: Bool, to: CGPoint) {
        if from == to { return }
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 { path.addLine(to: to); return }
        let phi = phiDeg * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (from.x - to.x) / 2, dy = (from.y - to.y) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 { let s = sqrt(lambda); rx *= s; ry *= s }
        let sign: CGFloat = (largeArc != sweep) ? 1 : -1
        var numr = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
        let den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        if numr < 0 { numr = 0 }
        let co = sign * sqrt(numr / den)
        let cxp = co * (rx * y1p / ry)
        let cyp = co * (-ry * x1p / rx)
        let cx = cosPhi * cxp - sinPhi * cyp + (from.x + to.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (from.y + to.y) / 2

        func angle(_ ux: CGFloat, _ uy: CGFloat, _ vx: CGFloat, _ vy: CGFloat) -> CGFloat {
            let dot = ux * vx + uy * vy
            let len = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            var a = acos(max(-1, min(1, dot / len)))
            if ux * vy - uy * vx < 0 { a = -a }
            return a
        }
        let ux = (x1p - cxp) / rx, uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx, vy = (-y1p - cyp) / ry
        let theta1 = angle(1, 0, ux, uy)
        var dtheta = angle(ux, uy, vx, vy)
        if !sweep && dtheta > 0 { dtheta -= 2 * .pi }
        if sweep && dtheta < 0 { dtheta += 2 * .pi }

        let segs = max(1, Int(ceil(abs(dtheta) / (.pi / 2))))
        let delta = dtheta / CGFloat(segs)
        let tterm = 4.0 / 3.0 * tan(delta / 4)
        var ang = theta1
        func map(_ a: CGFloat) -> CGPoint {
            let x = rx * cos(a), y = ry * sin(a)
            return CGPoint(x: cosPhi * x - sinPhi * y + cx, y: sinPhi * x + cosPhi * y + cy)
        }
        func deriv(_ a: CGFloat) -> CGPoint {
            let x = -rx * sin(a), y = ry * cos(a)
            return CGPoint(x: cosPhi * x - sinPhi * y, y: sinPhi * x + cosPhi * y)
        }
        for _ in 0..<segs {
            let a2 = ang + delta
            let p1 = map(ang), p2 = map(a2)
            let d1 = deriv(ang), d2 = deriv(a2)
            let cp1 = CGPoint(x: p1.x + tterm * d1.x, y: p1.y + tterm * d1.y)
            let cp2 = CGPoint(x: p2.x - tterm * d2.x, y: p2.y - tterm * d2.y)
            path.addCurve(to: p2, control1: cp1, control2: cp2)
            ang = a2
        }
    }
}

// MARK: - star helper

func starPoints(cx: CGFloat, cy: CGFloat, n: Int, ro: CGFloat, ri: CGFloat, rot: CGFloat = -CGFloat.pi / 2) -> Prim {
    var pts: [CGPoint] = []
    for k in 0..<(n * 2) {
        let r = (k % 2 == 1) ? ri : ro
        let a = rot + CGFloat(k) * .pi / CGFloat(n)
        pts.append(CGPoint(x: cx + cos(a) * r, y: cy + sin(a) * r))
    }
    return .poly(pts)
}
