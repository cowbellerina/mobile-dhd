#!/usr/bin/env python3
"""Builds the Stargate layout from measured parameters.

    python3 scripts/gate/build_gate_svg.py

Writes art/gate/gate-layout.svg (the input for scripts/blender/build_gate_scene.py) and
DHD/Artwork/GateArtwork+Paths.swift (chevron outlines and ring radii for the app). Both are generated: change PARAMS
here and re-run, never edit them by hand.

The gate is rebuilt from the line drawing the user supplied (800×800, never committed), not traced. Its parts are
concentric bands and radially repeated details, so each is a circle or a polygon placed by angle. The drawing's
centre (400, 405.5) maps to (450, 450) and its radii scale by 1.08 into the 900×900 artwork space. Angles are
degrees clockwise from the top. Details finer than ~2 px in the drawing are dropped, including the chevron legs that
reach into the glyph band (they would hide the glyph under the top chevron).
"""
from __future__ import annotations

import math
import re
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SIZE = 900
CX = CY = SIZE / 2
KAPPA = 0.5522847498

# Radii in artwork units (drawing radius × 1.08), innermost first.
PARAMS = {
    "lip": (328, 336),  # the thick inner lip line (304–311 in the drawing)
    "tick_band": (336, 348),  # fine radial ticks (312–322)
    "tick_rim": (345.5, 348),
    "tick_count": 234,  # 39 × 6
    "tick_width": 1.3,
    "glyph_band": (348, 382),  # the rotating glyph ring (323–353)
    "glyph_rims": [(348, 350.5), (379.5, 382)],
    "glyph_radius": 365,  # centre of each glyph
    "glyph_scale": 0.5,  # 72-unit chevron tiles → 36 units; the glyphs themselves span ~26
    "divider_width": 2.5,
    "cell_count": 39,
    "outer": (382, 430),  # ribbed bands and the outer rim (354–398)
    "outer_rims": [(382, 385), (396, 398.5), (411, 413), (427, 430)],
    "ribs": (386, 395, 117, 3.0),  # inner, outer, count, width: the scalloped band (354–367)
    "truss": (399, 410, 156, 2.0),  # the cross-braced band (369–381), as plain bars
    "chevron_count": 9,
    "housing": (384, 437, 18, 41),  # inner r, outer r, half-width at each (lateral units)
    "light": (384, 440, 30, 11, 14),  # tip r, outer r, half-width at the top, arm width, tip thickness
    "hub": (392, 7),  # r, radius
}

# Chevron number → angle, as in the show: 1–3 down the right, 4–6 up the left, 7 on top, 8–9 the bottom pair.
CHEVRON_ANGLES = {1: 40, 2: 80, 3: 120, 4: 240, 5: 280, 6: 320, 7: 0, 8: 160, 9: 200}


def fmt(value: float) -> str:
    return f"{value:.3f}".rstrip("0").rstrip(".")


def polar(r: float, angle: float, lateral: float = 0) -> tuple[float, float]:
    """The point `r` out from the centre along `angle`, shifted `lateral` units clockwise across that direction."""
    a = math.radians(angle)
    return (CX + r * math.sin(a) + lateral * math.cos(a), CY - r * math.cos(a) + lateral * math.sin(a))


def polygon(points) -> str:
    head, *rest = points
    return f"M {fmt(head[0])} {fmt(head[1])} " + " ".join(f"L {fmt(x)} {fmt(y)}" for x, y in rest) + " Z"


def circle(r: float, clockwise: bool = True) -> str:
    """A circle as four absolute cubic Béziers (Blender's SVG importer handles these reliably)."""
    k = KAPPA * r
    top, right, bottom, left = (CX, CY - r), (CX + r, CY), (CX, CY + r), (CX - r, CY)
    if clockwise:
        segments = [
            (top, (CX + k, CY - r), (CX + r, CY - k), right),
            (right, (CX + r, CY + k), (CX + k, CY + r), bottom),
            (bottom, (CX - k, CY + r), (CX - r, CY + k), left),
            (left, (CX - r, CY - k), (CX - k, CY - r), top),
        ]
    else:
        segments = [
            (top, (CX - k, CY - r), (CX - r, CY - k), left),
            (left, (CX - r, CY + k), (CX - k, CY + r), bottom),
            (bottom, (CX + k, CY + r), (CX + r, CY + k), right),
            (right, (CX + r, CY - k), (CX + k, CY - r), top),
        ]
    d = f"M {fmt(top[0])} {fmt(top[1])} "
    for _, c1, c2, end in segments:
        d += f"C {fmt(c1[0])} {fmt(c1[1])} {fmt(c2[0])} {fmt(c2[1])} {fmt(end[0])} {fmt(end[1])} "
    return d + "Z"


def annulus(inner: float, outer: float) -> str:
    return circle(outer) + " " + circle(inner, clockwise=False)


def radial_bars(inner: float, outer: float, count: int, width: float, offset: float = 0) -> str:
    step = 360 / count
    return " ".join(
        polygon([polar(inner, a, -width / 2), polar(outer, a, -width / 2),
                 polar(outer, a, width / 2), polar(inner, a, width / 2)])
        for a in (offset + i * step for i in range(count))
    )


def chevron_housing(angle: float, p: dict) -> str:
    inner, outer, inner_half, outer_half = p["housing"]
    return polygon([polar(inner, angle, -inner_half), polar(outer, angle, -outer_half),
                    polar(outer, angle, outer_half), polar(inner, angle, inner_half)])


def chevron_outline(angle: float, p: dict) -> str:
    """The housing, reaching out far enough to hold the whole light: one shape, so it fills solid however it's
    filled (housing and light as two overlapping subpaths would cancel out under the nonzero rule)."""
    inner, _, inner_half, outer_half = p["housing"]
    outer = max(p["housing"][1], p["light"][1]) + 1
    return polygon([polar(inner, angle, -inner_half), polar(outer, angle, -outer_half),
                    polar(outer, angle, outer_half), polar(inner, angle, inner_half)])


def chevron_light(angle: float, p: dict) -> str:
    tip, outer, half, arm, thickness = p["light"]
    return polygon([
        polar(outer, angle, -half), polar(tip, angle), polar(outer, angle, half),
        polar(outer, angle, half - arm), polar(tip + thickness, angle), polar(outer, angle, -half + arm),
    ])


def chevron_hub(angle: float, p: dict) -> str:
    r, radius = p["hub"]
    points = [polar(r + radius * math.cos(math.radians(t)), angle, radius * math.sin(math.radians(t)))
              for t in range(0, 360, 30)]
    return polygon(points)


def build(params: dict, glyph_order: list[str], glyphs: dict[str, list[str]]) -> tuple[str, str]:
    """The layout SVG and the generated Swift, for glyph paths in 72×72 chevron tile units."""
    p = params
    step = 360 / p["cell_count"]
    els: list[str] = [f'<rect id="frame" x="0" y="0" width="{SIZE}" height="{SIZE}" fill="none"/>']

    def path(id_: str, d: str, transform: str | None = None) -> None:
        extra = f' transform="{transform}"' if transform else ""
        els.append(f'<path id="{id_}" d="{d}"{extra}/>')

    # Static: inner lip and tick ring (in GateBase).
    path("lip", annulus(*p["lip"]))
    path("lip-plate", annulus(p["lip"][1], p["tick_band"][1]))  # the floor under the ticks
    path("lip-tickrim", annulus(*p["tick_rim"]))
    path("lip-ticks", radial_bars(p["tick_band"][0] + 2, p["tick_band"][1] - 2.5, p["tick_count"], p["tick_width"]))

    # Rotating: the glyph ring (GateGlyphRing).
    path("glyphring-band", annulus(*p["glyph_band"]))
    for i, (inner, outer) in enumerate(p["glyph_rims"], 1):
        path(f"glyphring-rim-{i}", annulus(inner, outer))
    path("glyphring-dividers", radial_bars(p["glyph_band"][0] + 1, p["glyph_band"][1] - 1, p["cell_count"],
                                           p["divider_width"], offset=step / 2))
    scale = p["glyph_scale"]
    for i, slug in enumerate(glyph_order):
        transform = (f"rotate({i * step:.4f} {fmt(CX)} {fmt(CY)}) "
                     f"translate({fmt(CX - 36 * scale)} {fmt(CY - p['glyph_radius'] - 36 * scale)}) scale({scale})")
        for j, d in enumerate(glyphs[slug]):
            path(f"cell-{i}-glyph" + (f"-{j + 1}" if j else ""), d, transform)

    # Static: outer ring and chevrons (in GateBase).
    path("outer-plate", annulus(*p["outer"]))
    for i, (inner, outer) in enumerate(p["outer_rims"], 1):
        path(f"outer-rim-{i}", annulus(inner, outer))
    inner, outer, count, width = p["ribs"]
    path("outer-ribs", radial_bars(inner, outer, count, width))
    inner, outer, count, width = p["truss"]
    path("outer-truss", radial_bars(inner, outer, count, width))
    for number, angle in CHEVRON_ANGLES.items():
        path(f"chevron-{number}-housing", chevron_housing(angle, p))
        path(f"chevron-{number}-hub", chevron_hub(angle, p))
        path(f"chevron-{number}-light", chevron_light(angle, p))

    svg = ("<!-- Stargate layout, generated by scripts/gate/build_gate_svg.py. The input for "
           "scripts/blender/build_gate_scene.py. -->\n"
           f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {SIZE} {SIZE}" width="{SIZE}" height="{SIZE}">\n'
           + "\n".join("  " + e for e in els) + "\n</svg>\n")

    chevrons = "\n".join(
        f'        GateChevronData(number: {n}, angle: {a}, d: "{chevron_outline(a, p)}",\n'
        f'                        light: "{chevron_light(a, p)}"),'
        for n, a in sorted(CHEVRON_ANGLES.items()))
    order = ",\n".join(f'        "{slug}"' for slug in glyph_order)
    swift = f"""// Generated by scripts/gate/build_gate_svg.py: edit PARAMS there and re-run, never this file.
// Gate geometry in the 900×900 artwork space of art/gate/gate-layout.svg and the rendered gate layers.

import CoreGraphics

extension GateArtwork {{
    static let cellCount = {p["cell_count"]}
    /// Radius of the inner lip: the event horizon and the iris fill this circle.
    static let innerRadius: CGFloat = {fmt(p["lip"][0])}
    static let glyphRingInnerRadius: CGFloat = {fmt(p["glyph_band"][0])}
    static let glyphRingOuterRadius: CGFloat = {fmt(p["glyph_band"][1])}

    /// Glyph slugs in their cells, clockwise from the top. The last cell is blank.
    static let cellOrder: [String] = [
{order},
    ]

    /// Each chevron's outline (housing and light), for clipping the lit layer, and its light (the V) alone.
    static let chevronData: [GateChevronData] = [
{chevrons}
    ]
}}
"""
    return svg, swift


def glyph_order(source: Path) -> list[str]:
    return re.findall(r'Glyph\(slug: "([a-z-]+)"', source.read_text())


def glyph_paths(layout: Path) -> dict[str, list[str]]:
    """Each glyph's paths in tile units, from the chevron layout (ids tile-<slug>-glyph, tile-<slug>-glyph-2, …)."""
    paths: dict[str, list[str]] = {}
    for el in ET.parse(layout).getroot().iter():
        match = re.fullmatch(r"tile-([a-z-]+?)-glyph(?:-(\d+))?", el.get("id") or "")
        if match:
            paths.setdefault(match[1], []).append((int(match[2] or 1), el.get("d")))
    return {slug: [d for _, d in sorted(items)] for slug, items in paths.items()}


def main() -> None:
    order = glyph_order(ROOT / "DHD/Models/Glyph.swift")
    glyphs = glyph_paths(ROOT / "art/chevrons/chevron-layout.svg")
    missing = [slug for slug in order if slug not in glyphs]
    if missing:
        raise SystemExit(f"No chevron artwork for: {', '.join(missing)}")
    svg, swift = build(PARAMS, order, glyphs)
    (ROOT / "art/gate").mkdir(exist_ok=True)
    (ROOT / "art/gate/gate-layout.svg").write_text(svg)
    (ROOT / "DHD/Artwork/GateArtwork+Paths.swift").write_text(swift)
    print(f"Wrote art/gate/gate-layout.svg and DHD/Artwork/GateArtwork+Paths.swift ({len(order)} glyphs)")


if __name__ == "__main__":
    main()
