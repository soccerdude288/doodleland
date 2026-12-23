import SwiftUI

/// Draws a coloring page's vector art into a SwiftUI Canvas (tinted preview fills
/// + black region outlines + decor), letterboxed to fit. Used for gallery thumbnails.
struct PageArtView: View {
    let page: ColoringPage
    var tinted: Bool = true

    var body: some View {
        Canvas { ctx, size in
            let scale = min(size.width / page.w, size.height / page.h) * 0.94
            let ox = (size.width - page.w * scale) / 2
            let oy = (size.height - page.h * scale) / 2
            ctx.translateBy(x: ox, y: oy)
            ctx.scaleBy(x: scale, y: scale)

            for (i, region) in page.regions.enumerated() {
                ctx.fill(Path(region.prim.cgPath()),
                         with: .color(tinted ? Color(hex: Theme.tints[i % Theme.tints.count]) : .white))
            }
            for region in page.regions {
                ctx.stroke(Path(region.prim.cgPath()), with: .color(Color(hex: Theme.inkHex)),
                           style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            for d in page.decor {
                let path = Path(d.prim.cgPath())
                if let f = d.fill { ctx.fill(path, with: .color(Color(uiColor: f))) }
                if let s = d.stroke, d.sw > 0 {
                    ctx.stroke(path, with: .color(Color(uiColor: s)), style: StrokeStyle(lineWidth: d.sw, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }
}
