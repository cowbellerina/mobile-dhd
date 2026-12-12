"""Builds art/gate/gate.blend: a 3D Stargate extruded from art/gate/gate-layout.svg, for render_gate_layers.py.

Run inside Blender (or use scripts/render_gate.sh):
    $BLENDER -b -P scripts/blender/build_gate_scene.py -- --svg art/gate/gate-layout.svg --out art/gate/gate.blend [--force]

The .blend is the hand-editable source of the gate's look; this script refuses to overwrite it unless --force is given.
Materials and geometry helpers come from build_dhd_scene.py, so the gate is cast from the same metal as the DHD.

Coordinates: 1 artwork unit = 1 mm; the 900×900 artwork spans 0…0.9 m, viewed from above by the orthographic RenderCam.
Collections: Outer (lip, ticks, outer ring), Chevrons, GlyphRing (the ring the app rotates). Lighting is soft and mostly
from above, so the glyph ring looks the same at any rotation.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_dhd_scene as dhd  # noqa: E402

MM = dhd.MM
ARTWORK_SIZE = dhd.ARTWORK_SIZE

# Per role: (bottom z, top z, bevel) in mm. The outer ring stands proud of the recessed glyph ring; chevrons sit on top.
SHAPES = {
    "lip": (0, 18, 1.4),
    "lip-plate": (0, 11, 0.4),
    "lip-tickrim": (0, 13, 0.4),
    "lip-ticks": (10, 12.5, 0.15),
    "glyphring-band": (0, 9, 0.6),
    "glyphring-rim": (9, 11.5, 0.4),
    "glyphring-dividers": (9, 11, 0.3),
    "glyph": (9, 11.2, 0.35),
    "outer-plate": (0, 14, 1.0),
    "outer-rim": (14, 17, 0.6),
    "outer-ribs": (14, 16.5, 0.4),
    "outer-truss": (14, 16, 0.3),
    "housing": (14, 22, 1.0),
    "hub": (22, 26, 0.6),
    "light": (22, 27, 0.8),
}


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--svg", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--force", action="store_true")
    return parser.parse_args(argv)


def build_materials() -> dict:
    cast = dict(asset="rust_coarse_01", tile=0.22, saturation=0.1, metallic=0.55, normal_strength=0.9)
    materials = {
        "GateMetal": dhd.textured("GateMetal", tint=(0.74, 0.74, 0.74), value=0.3, roughness=(0.45, 0.85),
                                  edge_wear=0.8, grime=0.9, **cast),
        "GateMetalDark": dhd.textured("GateMetalDark", tint=(0.5, 0.5, 0.5), value=0.22, roughness=(0.55, 0.9),
                                      edge_wear=0.5, grime=1.0, **cast),
        "GlyphRingMetal": dhd.textured("GlyphRingMetal", tint=(0.55, 0.55, 0.55), value=0.22, roughness=(0.5, 0.9),
                                       edge_wear=0.6, grime=0.9, **cast),
        "GlyphInlay": dhd.textured("GlyphInlay", tint=(0.8, 0.8, 0.8), value=0.46, roughness=(0.35, 0.75),
                                   edge_wear=1.0, grime=0.6, **cast),
        "ChevronMetal": dhd.textured("ChevronMetal", tint=(0.7, 0.62, 0.55), value=0.36, roughness=(0.4, 0.8),
                                     edge_wear=0.9, grime=0.7, **cast),
        # Lit chevron: dark amber metal under a strong orange glow, mottled by the texture, so it reads as light
        # coming through the chevron rather than paint (a bright base colour washes out to peach under AgX).
        "ChevronLit": dhd.textured("ChevronLit", tint=(1.0, 0.45, 0.08), value=0.2, roughness=(0.35, 0.7),
                                   edge_wear=0.5, grime=0.4, **cast),
    }
    dhd.add_glow(materials["ChevronLit"], (1.0, 0.24, 0.0), strength=3.0, modulate_with_texture=True)
    return materials


def role(name: str) -> str:
    if name.startswith("cell-"):
        return "glyph"
    if name.startswith("chevron-"):
        return name.split("-")[2]  # chevron-<n>-housing|hub|light
    if name.startswith(("glyphring-rim", "outer-rim")):
        return name.rsplit("-", 1)[0]
    return name


ROLE_MATERIALS = {
    "lip": "GateMetal", "lip-plate": "GateMetalDark", "lip-tickrim": "GateMetal", "lip-ticks": "GateMetal",
    "glyphring-band": "GlyphRingMetal", "glyphring-rim": "GlyphRingMetal", "glyphring-dividers": "GlyphRingMetal",
    "glyph": "GlyphInlay",
    "outer-plate": "GateMetalDark", "outer-rim": "GateMetal", "outer-ribs": "GateMetal", "outer-truss": "GateMetal",
    "housing": "GateMetal", "hub": "GateMetal", "light": "ChevronMetal",
}


def material_for(role_: str, materials: dict):
    return materials[ROLE_MATERIALS[role_]]


def shape(obj, bottom: float, top: float, bevel: float) -> None:
    dhd.shape(obj, bottom, top, bevel)
    obj.data.resolution_u = 24  # smooth circles at 2048 px


def build_geometry(svg: Path, materials: dict) -> None:
    bpy.ops.import_curve.svg(filepath=str(svg))
    imported = [o for o in bpy.data.objects if o.type == "CURVE"]
    frame = bpy.data.objects["frame"]
    dhd.normalize(imported, frame)
    bpy.data.objects.remove(frame)
    for collection in list(bpy.data.collections):
        if collection.name.endswith(".svg"):
            bpy.data.collections.remove(collection)

    groups = {name: bpy.data.collections.new(name) for name in ("Outer", "Chevrons", "GlyphRing")}
    for collection in groups.values():
        bpy.context.scene.collection.children.link(collection)
    for obj in [o for o in bpy.data.objects if o.type == "CURVE"]:
        name = obj.name.split(".")[0]
        group = ("GlyphRing" if name.startswith(("glyphring-", "cell-"))
                 else "Chevrons" if name.startswith("chevron-") else "Outer")
        groups[group].objects.link(obj)
        obj.data.materials.clear()
        obj.data.materials.append(material_for(role(name), materials))
        shape(obj, *SHAPES[role(name)])
    dhd.convert_to_meshes([o for o in bpy.data.objects if o.type == "CURVE"])


def build_stage() -> None:
    """Orthographic top-down camera framing the 900 frame; soft, even light from above."""
    scene = bpy.context.scene
    center = ARTWORK_SIZE / 2

    camera = bpy.data.objects.new("RenderCam", bpy.data.cameras.new("RenderCam"))
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = ARTWORK_SIZE
    camera.data.clip_end = 10
    camera.location = (center, center, 2)
    scene.collection.objects.link(camera)
    scene.camera = camera

    def aim(obj, location) -> None:
        obj.location = location
        direction = Vector((center, center, 0)) - Vector(location)
        obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(obj)

    # A large soft box straight above, plus a weaker one from the upper left for gentle relief. Shadows stay short,
    # so rotating the glyph ring in the app doesn't make its lighting look wrong.
    top = bpy.data.objects.new("TopLight", bpy.data.lights.new("TopLight", "AREA"))
    top.data.energy = 70
    top.data.size = 2.2
    top.data.color = (1.0, 0.98, 0.95)
    aim(top, (center, center, 1.6))

    side = bpy.data.objects.new("SideLight", bpy.data.lights.new("SideLight", "AREA"))
    side.data.energy = 35
    side.data.size = 1.2
    side.data.color = (1.0, 0.96, 0.92)
    aim(side, (-0.3, 1.2, 1.1))

    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    nodes, links = world.node_tree.nodes, world.node_tree.links
    environment = nodes.new("ShaderNodeTexEnvironment")
    environment.image = bpy.data.images.load(str(dhd.ASSETS / "studio_small_08/hdri.exr"), check_existing=True)
    links.new(environment.outputs["Color"], nodes["Background"].inputs["Color"])
    nodes["Background"].inputs["Strength"].default_value = 0.15
    scene.world = world

    scene.render.engine = "CYCLES"
    scene.render.resolution_x = scene.render.resolution_y = 2048
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.cycles.samples = 256
    scene.cycles.use_denoising = True


def main() -> None:
    args = parse_args()
    if args.out.exists() and not args.force:
        sys.exit(f"{args.out} exists; it may hold hand edits. Pass --force to rebuild it.")

    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials = build_materials()
    build_geometry(args.svg, materials)
    build_stage()
    counts = {name: len(bpy.data.collections[name].objects) for name in ("Outer", "Chevrons", "GlyphRing")}
    print("OBJECTS", counts)

    args.out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.out.resolve()), compress=True)


if __name__ == "__main__":
    try:
        main()
    except SystemExit as error:
        if error.code not in (None, 0):
            print(error.code if isinstance(error.code, str) else f"exit {error.code}", file=sys.stderr)
            sys.stdout.flush()
            import os

            os._exit(1)  # Blender swallows SystemExit from -P scripts; make the failure reach the shell
        raise
