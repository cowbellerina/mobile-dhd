"""Renders the gate layers from art/gate/gate.blend into the app's asset catalog. Never saves the .blend.

Run inside Blender (or use scripts/render_gate.sh):
    $BLENDER -b --python-exit-code 1 -P scripts/blender/render_gate_layers.py -- \
        --blend art/gate/gate.blend --assets DHD/Resources/Assets.xcassets [--samples 256] [--resolution 2048]

Layers, all from the same orthographic RenderCam so they stay pixel-aligned with GateArtwork's geometry:
- GateBase:        the outer ring and the chevrons, unlit (the glyph ring hidden, so its band is transparent)
- GateGlyphRing:   the glyph ring alone; the app rotates it about the centre, behind GateBase
- GateChevronsLit: GateBase with every chevron lit; the app clips it to the locked chevrons' outlines

Chevron lights neither cast nor receive bounce light in any layer, so lighting them changes no pixels outside their
outlines (GateRenderAlignmentTests checks this).
"""

import argparse
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
from render_dhd_layers import render, swap_materials, use_metal  # noqa: E402

LIGHT_SWAPS = {"ChevronMetal": "ChevronLit"}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", required=True, type=Path)
    parser.add_argument("--assets", required=True, type=Path)
    parser.add_argument("--samples", type=int, default=256)
    parser.add_argument("--resolution", type=int, default=2048)
    return parser.parse_args(argv)


def open_scene(args: argparse.Namespace) -> None:
    bpy.ops.wm.open_mainfile(filepath=str(args.blend.resolve()))
    scene = bpy.context.scene
    scene.cycles.samples = args.samples
    scene.render.resolution_x = scene.render.resolution_y = args.resolution
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.compression = 100
    for flag in [name for name in dir(scene.render) if name.startswith("use_stamp")]:
        setattr(scene.render, flag, False)
    use_metal(scene)
    for obj in lights():
        obj.visible_diffuse = False
        obj.visible_glossy = False


def lights() -> list:
    return [o for o in bpy.data.collections["Chevrons"].objects if o.name.split(".")[0].endswith("-light")]


def show(*collections: str) -> None:
    for name in ("Outer", "Chevrons", "GlyphRing"):
        for obj in bpy.data.collections[name].objects:
            obj.hide_render = name not in collections


def main() -> None:
    args = parse_args()

    open_scene(args)
    show("Outer", "Chevrons")
    render("GateBase", args.assets)

    show("GlyphRing")
    render("GateGlyphRing", args.assets)

    show("Outer", "Chevrons")
    swap_materials(lights(), LIGHT_SWAPS)
    render("GateChevronsLit", args.assets)


main()
