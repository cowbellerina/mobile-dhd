import SwiftUI
import UIKit
import XCTest
@testable import DHD

/// Renders `GateView` itself: its layers must stay pixel-aligned with the chevron outlines that clip the lit layer,
/// whatever else the view stacks around them (a larger overlay once scaled every layer and left the chevrons half lit).
@MainActor
final class GateViewRenderTests: XCTestCase {
    private static let side = 450

    func testLockedChevronsLightAcrossTheirWholeLight() throws {
        let dark = try render(lockedChevrons: 0)
        let lit = try render(lockedChevrons: 7)
        let scale = CGFloat(Self.side) / GateArtwork.size
        for chevron in GateArtwork.chevrons where chevron.number <= 7 {
            let region = chevron.light.applying(CGAffineTransform(scaleX: scale, y: scale))
            var inside = 0, changed = 0
            for y in 0..<Self.side {
                for x in 0..<Self.side where region.contains(CGPoint(x: CGFloat(x) + 0.5, y: CGFloat(y) + 0.5)) {
                    inside += 1
                    let i = (y * Self.side + x) * 4
                    let distance = abs(Int(lit[i]) - Int(dark[i])) + abs(Int(lit[i + 1]) - Int(dark[i + 1]))
                        + abs(Int(lit[i + 2]) - Int(dark[i + 2]))
                    if distance > 40 { changed += 1 }
                }
            }
            XCTAssertGreaterThan(inside, 0, "chevron \(chevron.number)")
            XCTAssertGreaterThanOrEqual(Double(changed) / Double(max(inside, 1)), 0.8, "chevron \(chevron.number)")
        }
    }

    /// A closed iris covers the whole lip with metal.
    func testClosedIrisCoversTheLip() throws {
        let open = try render(lockedChevrons: 0)
        let closed = try render(lockedChevrons: 0, isIrisClosed: true)
        let scale = CGFloat(Self.side) / GateArtwork.size
        let radius = GateArtwork.innerRadius * scale * 0.97
        let centre = CGFloat(Self.side) / 2
        var inside = 0, covered = 0
        for y in 0..<Self.side {
            for x in 0..<Self.side {
                let dx = CGFloat(x) + 0.5 - centre, dy = CGFloat(y) + 0.5 - centre
                guard dx * dx + dy * dy < radius * radius else { continue }
                inside += 1
                let i = (y * Self.side + x) * 4
                let brightening = (Int(closed[i]) + Int(closed[i + 1]) + Int(closed[i + 2]))
                    - (Int(open[i]) + Int(open[i + 1]) + Int(open[i + 2]))
                if brightening > 45 { covered += 1 }
            }
        }
        XCTAssertGreaterThanOrEqual(Double(covered) / Double(inside), 0.97)
    }

    private func render(lockedChevrons: Int, isIrisClosed: Bool = false) throws -> [UInt8] {
        let view = GateView(lockedChevrons: lockedChevrons, ringAngle: 0, isEngaging: false, isOpen: false,
                            isIrisClosed: isIrisClosed, kawooshes: 0, shutdowns: 0, showsKawoosh: false)
            .frame(width: CGFloat(Self.side), height: CGFloat(Self.side))
            .background(.black)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        let image = try XCTUnwrap(renderer.cgImage)
        var pixels = [UInt8](repeating: 0, count: Self.side * Self.side * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: Self.side, height: Self.side, bitsPerComponent: 8,
                                    bytesPerRow: Self.side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.side, height: Self.side))
        }
        return pixels
    }
}
