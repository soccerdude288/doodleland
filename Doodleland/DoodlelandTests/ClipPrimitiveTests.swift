import XCTest
import UIKit
@testable import Doodleland

/// Ground-truth tests for the CoreGraphics clipping primitives used in the engine's
/// "stay in the lines" pipeline: path hole-punching (even-odd parity, as a CG sanity
/// check) and the clip(to:mask:) value convention used for raster confinement.
/// NOTE: the live brush clip now uses winding-rule boolean subtraction (see RegionClip);
/// these primitive checks verify CoreGraphics semantics, not the engine's clip choice.
final class ClipPrimitiveTests: XCTestCase {

    private func makeCtx(_ w: Int, _ h: Int) -> CGContext {
        CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
    private func alpha(_ img: CGImage, _ x: Int, _ y: Int) -> Int {
        let w = img.width, h = img.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpaceCreateDeviceRGB(),
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return Int(px[(y * w + x) * 4 + 3])
    }

    func testEvenOddPunchesHole() {
        let ctx = makeCtx(100, 100)
        let p = CGMutablePath()
        p.addEllipse(in: CGRect(x: 10, y: 10, width: 80, height: 80)) // outer
        p.addEllipse(in: CGRect(x: 38, y: 38, width: 24, height: 24)) // inner -> hole
        ctx.addPath(p); ctx.clip(using: .evenOdd)
        ctx.setFillColor(UIColor.red.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
        let img = ctx.makeImage()!
        XCTAssertEqual(alpha(img, 50, 50), 0, "center must be a HOLE (unpainted) under even-odd")
        XCTAssertGreaterThan(alpha(img, 50, 18), 200, "ring must be painted")
    }

    func testClipToMaskConvention() {
        let w = 40, h = 40
        var bytes = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { bytes[y * w + x] = x < w / 2 ? 255 : 0 } } // left=255 right=0
        let mask = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                           space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                           provider: CGDataProvider(data: Data(bytes) as CFData)!,
                           decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let ctx = makeCtx(w, h)
        ctx.clip(to: CGRect(x: 0, y: 0, width: w, height: h), mask: mask)
        ctx.setFillColor(UIColor.red.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let img = ctx.makeImage()!
        let leftPainted = alpha(img, 10, 20) > 200
        let rightPainted = alpha(img, 30, 20) > 200
        // Record the convention loudly so the engine can match it.
        print("CLIP_MASK_CONVENTION left255=\(leftPainted) right0=\(rightPainted)")
        XCTAssertTrue(leftPainted != rightPainted, "mask must clip exactly one side; got L=\(leftPainted) R=\(rightPainted)")
    }

    func testMaskClipUnderPaintTransform() {
        // Replicate the paint context: device w×h, CTM = translate(0,h) scale(1,-1) scale(sc,sc),
        // so user space is the viewBox (0..pw, 0..ph), y-down (top-left origin), like the engine.
        let sc: CGFloat = 1.5
        let pw = 40, ph = 40
        let w = Int(CGFloat(pw) * sc), h = Int(CGFloat(ph) * sc)   // 60×60
        // mask row0=top: top-user-half (viewBox y<ph/2) = 255 keep, bottom = 0
        var bytes = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h { for x in 0..<w { bytes[y * w + x] = (y < h / 2) ? 255 : 0 } }
        let mask = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                           space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                           provider: CGDataProvider(data: Data(bytes) as CFData)!,
                           decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: 1, y: -1); ctx.scaleBy(x: sc, y: sc)
        ctx.clip(to: CGRect(x: 0, y: 0, width: pw, height: ph), mask: mask)
        ctx.setFillColor(UIColor.red.cgColor); ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
        let img = ctx.makeImage()!
        // read device pixels (alpha() reads row0=top). mask top-half(255) -> viewBox top -> device top rows.
        let topPainted = alpha(img, w/2, 4) > 200       // near device top
        let botPainted = alpha(img, w/2, h - 4) > 200   // near device bottom
        print("MASK_TRANSFORM topPainted=\(topPainted) botPainted=\(botPainted)")
        XCTAssertTrue(topPainted != botPainted, "mask must confine under the paint transform; T=\(topPainted) B=\(botPainted)")
    }
}

