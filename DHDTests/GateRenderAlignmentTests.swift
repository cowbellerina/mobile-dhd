import SwiftUI
import UIKit
import XCTest
@testable import DHD

/// The Blender renders (scripts/render_gate.sh) must line up with `GateArtwork`'s geometry: the app clips the lit
/// chevrons to their outlines and rotates the glyph ring about the artwork's centre.
final class GateRenderAlignmentTests: XCTestCase {
    private static let side = 512
    private static let changeThreshold = 0.08
    private static let names = ["GateBase", "GateGlyphRing", "GateChevronsLit"]

    func testLayersExistAndAreSquare2048() throws {
        for name in Self.names {
            let image = try XCTUnwrap(UIImage(named: name), name)
            XCTAssertEqual(image.size.width * image.scale, 2048, name)
            XCTAssertEqual(image.size.height * image.scale, 2048, name)
        }
    }

    func testLitChevronsDifferOnlyInsideChevrons() throws {
        let changed = try changedPixels()
        // Not dilated much: a dilation wide enough to cover a thin shape would hide a hole in the outline.
        let chevrons = mask { context in
            for chevron in GateArtwork.chevrons { fill(chevron.outline, dilatedBy: 1.5, in: context) }
        }
        let total = changed.filter { $0 }.count
        let inside = zip(changed, chevrons).filter { $0 && $1 }.count
        XCTAssertGreaterThan(total, 0, "lit layer doesn't differ from base")
        XCTAssertGreaterThanOrEqual(Double(inside) / Double(max(total, 1)), 0.97,
                                    "\(total - inside) of \(total) changed pixels are outside the chevrons")
    }

    func testEveryChevronLightsUp() throws {
        let changed = try changedPixels()
        for chevron in GateArtwork.chevrons {
            let region = mask { fill(chevron.light, dilatedBy: 0, in: $0) }
            let total = region.filter { $0 }.count
            let lit = zip(region, changed).filter { $0 && $1 }.count
            XCTAssertGreaterThan(total, 0, "chevron \(chevron.number)")
            XCTAssertGreaterThanOrEqual(Double(lit) / Double(max(total, 1)), 0.5, "chevron \(chevron.number)")
        }
    }

    /// The app spins the glyph ring about the artwork centre; an off-centre render would wobble.
    func testGlyphRingIsCentred() throws {
        let ring = alpha(try XCTUnwrap(UIImage(named: "GateGlyphRing")))
        let side = Self.side
        var overlap = 0, total = 0
        for y in 0..<side {
            for x in 0..<side where ring[y * side + x] {
                total += 1
                if ring[(side - 1 - y) * side + (side - 1 - x)] { overlap += 1 }
            }
        }
        XCTAssertGreaterThan(total, 0)
        XCTAssertGreaterThanOrEqual(Double(overlap) / Double(max(total, 1)), 0.95)
    }

    /// The event horizon and iris show through the base inside the lip, and the glyph ring through its band, except
    /// where the chevrons reach over it.
    func testBaseIsTransparentInsideTheLipAndOverTheGlyphRing() throws {
        let base = alpha(try XCTUnwrap(UIImage(named: "GateBase")))
        let chevrons = mask { context in
            for chevron in GateArtwork.chevrons { fill(chevron.outline, dilatedBy: 4, in: context) }
        }
        let scale = CGFloat(Self.side) / GateArtwork.size
        func opaqueFraction(from inner: CGFloat, to outer: CGFloat) -> Double {
            var opaque = 0, total = 0
            for y in 0..<Self.side {
                for x in 0..<Self.side where !chevrons[y * Self.side + x] {
                    let dx = (CGFloat(x) + 0.5) / scale - GateArtwork.center.x
                    let dy = (CGFloat(y) + 0.5) / scale - GateArtwork.center.y
                    let r = (dx * dx + dy * dy).squareRoot()
                    guard r >= inner, r <= outer else { continue }
                    total += 1
                    if base[y * Self.side + x] { opaque += 1 }
                }
            }
            return Double(opaque) / Double(max(total, 1))
        }
        XCTAssertLessThanOrEqual(opaqueFraction(from: 0, to: GateArtwork.innerRadius - 4), 0.01, "inside the lip")
        XCTAssertLessThanOrEqual(opaqueFraction(from: GateArtwork.glyphRingInnerRadius + 4,
                                                to: GateArtwork.glyphRingOuterRadius - 4), 0.01, "glyph band")
    }

    // MARK: - Helpers

    /// Pixels where `GateChevronsLit` differs from `GateBase` (RGB distance). The layers are compared directly, not
    /// stacked: `GateChevronsLit` is a whole gate, and stacking two half-transparent edge pixels would count every
    /// anti-aliased ring edge as changed.
    private func changedPixels() throws -> [Bool] {
        let base = try XCTUnwrap(UIImage(named: "GateBase"))
        let lit = try XCTUnwrap(UIImage(named: "GateChevronsLit"))
        return zip(rgb(base), rgb(lit)).map { a, b in
            sqrt(pow(a.0 - b.0, 2) + pow(a.1 - b.1, 2) + pow(a.2 - b.2, 2)) > Self.changeThreshold
        }
    }

    private func rgb(_ images: UIImage...) -> [(Double, Double, Double)] {
        let rgba = render { _ in
            for image in images { image.draw(in: CGRect(x: 0, y: 0, width: Self.side, height: Self.side)) }
        }
        return stride(from: 0, to: rgba.count, by: 4).map { i in
            (Double(rgba[i]) / 255, Double(rgba[i + 1]) / 255, Double(rgba[i + 2]) / 255)
        }
    }

    private func alpha(_ image: UIImage) -> [Bool] {
        let rgba = render { _ in image.draw(in: CGRect(x: 0, y: 0, width: Self.side, height: Self.side)) }
        return stride(from: 0, to: rgba.count, by: 4).map { rgba[$0 + 3] > 127 }
    }

    private func mask(_ draw: (CGContext) -> Void) -> [Bool] {
        let rgba = render { context in
            let scale = CGFloat(Self.side) / GateArtwork.size
            context.scaleBy(x: scale, y: scale)
            context.setFillColor(UIColor.white.cgColor)
            context.setStrokeColor(UIColor.white.cgColor)
            draw(context)
        }
        return stride(from: 0, to: rgba.count, by: 4).map { rgba[$0 + 3] > 127 }
    }

    private func fill(_ path: Path, dilatedBy amount: CGFloat, in context: CGContext) {
        context.addPath(path.cgPath)
        context.fillPath()
        if amount > 0 {
            context.addPath(path.cgPath)
            context.setLineWidth(amount * 2)
            context.strokePath()
        }
    }

    /// Draws into a `side`×`side` RGBA buffer with a top-left origin (UIKit and artwork coordinates).
    private func render(_ draw: (CGContext) -> Void) -> [UInt8] {
        var pixels = [UInt8](repeating: 0, count: Self.side * Self.side * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: Self.side, height: Self.side, bitsPerComponent: 8,
                                    bytesPerRow: Self.side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.translateBy(x: 0, y: CGFloat(Self.side))
            context.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(context)
            draw(context)
            UIGraphicsPopContext()
        }
        return pixels
    }
}
