import SwiftUI

/// The Stargate's geometry in its 900×900 artwork space: ring radii, glyph cells and chevron outlines. The generated
/// data lives in GateArtwork+Paths.swift (from scripts/gate/build_gate_svg.py), alongside art/gate/gate-layout.svg,
/// the input for the rendered gate layers. Angles are degrees clockwise from the top.
enum GateArtwork {
    static let size: CGFloat = 900
    static let center = CGPoint(x: 450, y: 450)

    /// Chevrons 1…9 with their angles and outlines.
    static let chevrons: [GateChevron] = chevronData.map(GateChevron.init)

    private static let cellIndices = Dictionary(uniqueKeysWithValues: cellOrder.enumerated().map { ($1, $0) })

    /// The angle of the cell holding `slug` on the unturned glyph ring, or nil for an unknown slug.
    static func cellAngle(of slug: String) -> Double? {
        cellIndices[slug].map { Double($0) * 360 / Double(cellCount) }
    }
}

struct GateChevronData: Sendable {
    let number: Int
    let angle: Double
    /// Housing and light.
    let d: String
    /// The light (the V) alone.
    let light: String
}

struct GateChevron: @unchecked Sendable { // Path is immutable value storage, but not marked Sendable in the iOS 17 SDK.
    let number: Int
    let angle: Double
    /// Housing and light: what the lit layer is clipped to.
    let outline: Path
    /// The part that glows when the chevron is lit.
    let light: Path

    init(_ data: GateChevronData) {
        number = data.number
        angle = data.angle
        outline = Self.parse(data.d)
        light = Self.parse(data.light)
    }

    private static func parse(_ d: String) -> Path {
        do {
            return try SVGPath.parse(d)
        } catch {
            assertionFailure("Invalid gate chevron path data: \(error)")
            return Path()
        }
    }
}
