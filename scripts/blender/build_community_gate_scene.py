"""Builds art/gate/community.blend, the rendered gate's scene, from the "Stargate" model by erickjohnp
(https://erickjohnp.gumroad.com/l/lsrWym; art/gate/source/Stargate24FinalGumroad.blend, a Blender 2.93 file), and writes the app's gate geometry,
DHD/Artwork/GateArtwork+Paths.swift, measured from it. render_gate_layers.py renders the scene.

Run inside Blender (or use scripts/render_gate.sh):
    $BLENDER -b -P scripts/blender/build_community_gate_scene.py -- \
        --source art/gate/source/Stargate24FinalGumroad.blend --out art/gate/community.blend \
        --swift DHD/Artwork/GateArtwork+Paths.swift [--force]

The model is bought: its licence allows using it in apps, games and other projects, but it isn't ours to publish, so neither it nor the .blend built from it is in git (see .gitignore); only the
renders are. The source is only read, never saved. The .blend is the hand-editable source of the look; this script
refuses to overwrite it unless --force is given. The Swift file is rewritten every time.

The model, as authored: the gate stands in the XZ plane facing -Y, centred at (0, 0, 3.35), 6.7 m across. Its parts:
- Stargate.001 (body, lip, outer ring), Garbble.001 (the rough stone round the chevrons), StargateBack.001 (the plate
  behind the glyph ring);
- Lock.001: the nine chevrons, each with its own light material Light1…9 (Light1 on top, then clockwise every 40°). A
  light is lit when its material's Mix factor is 1;
- Ring.001 and Glyphs.001, the glyph ring, turned by the RingRotation empty (animated in the model; the animation is
  dropped here, the app turns the ring).

The scene keeps the model in its own units and puts our stage around it: an orthographic RenderCam framing the 900-unit
artwork square (1 unit = 1/SCALE m), the gate's centre at the artwork's centre, and the lights of build_gate_scene.py
scaled up to match. Collections, objects and materials follow build_gate_scene.py, so render_gate_layers.py needs no
changes: Outer (the body and stone), Chevrons (the housings, and one `chevron-<n>-light` object per light, in our
numbering), GlyphRing (the ring, its glyphs and the plate behind it); the lights wear ChevronMetal, swapped for ChevronLit.

The glyph ring has 39 glyphs, centred half a cell off the top chevron; 38 are our DHD's (matched by shape), and one, at
cell 32 of the model, isn't. The ring is turned so cell CELL_AT_TOP sits under the top chevron, which puts that 39th glyph
last, where GateArtwork expects its blank cell; CELL_ORDER lists our slugs clockwise from there.
"""

import argparse
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_dhd_scene as dhd  # noqa: E402

ARTWORK = 900
SCALE = 445 / 3.35          # artwork units per model metre: the gate's outer edge (3.35 m) is 445 units out
CENTRE = Vector((0, 0, 3.35))
CELLS = 39
CELL_OFFSET = 360 / CELLS / 2  # the model's cells are centred half a cell clockwise of the top chevron
CELL_AT_TOP = 33               # the model's cell turned under the top chevron (the 39th glyph, cell 32, comes last)

# Our slugs clockwise from CELL_AT_TOP, matched to the model's glyphs by shape (silhouette overlap 0.41–0.78; the
# runner-up never above 0.42). The model's cell 32 holds the 39th glyph, which isn't on our DHD.
CELL_ORDER = [
    "mic", "capricorn", "pisces-austrinius", "equuleus", "aquarius", "pegasus", "sculptor", "pisces", "andromeda",
    "triangulum", "aries", "perseus", "cetus", "taurus", "auriga", "eridanus", "orion", "canis-minor", "monoceros",
    "gemini", "hydra", "lynx", "cancer", "sextans", "leo", "leo-minor", "earth", "crater", "virgo", "bootes",
    "centaurus", "libra", "serpens-caput", "norma", "scorpio", "cra", "scutum", "sagittarius",
]

# The model's lights, Light1…9 clockwise from the top, in our numbering: 1–3 down the right, 4–6 up the left, 7 on top.
CHEVRONS = {1: 7, 2: 1, 3: 2, 4: 3, 5: 8, 6: 9, 7: 4, 8: 5, 9: 6}  # LightN → our chevron number
ANGLES = {number: (light - 1) * 40 for light, number in CHEVRONS.items()}  # our chevron number → degrees clockwise

EXPOSURE = -1.6  # stops

OUTER = ("Stargate.001", "Garbble.001")
GLYPH_RING = ("Ring.001", "Glyphs.001", "StargateBack.001")
HOUSINGS = "Lock.001"


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--swift", required=True, type=Path)
    parser.add_argument("--force", action="store_true")
    return parser.parse_args(argv)


def import_model(source: Path) -> None:
    with bpy.data.libraries.load(str(source.resolve()), link=False) as (data_from, data_to):
        data_to.objects = list(data_from.objects)
    names = {obj.name for obj in data_to.objects if obj}
    missing = {*OUTER, *GLYPH_RING, HOUSINGS, "RingRotation"} - names
    if missing:
        sys.exit(f"{source} has no {', '.join(sorted(missing))}; is it the community gate?")
    groups = {name: bpy.data.collections.new(name) for name in ("Outer", "Chevrons", "GlyphRing", "Rig")}
    for collection in groups.values():
        bpy.context.scene.collection.children.link(collection)
    for obj in data_to.objects:
        name = obj.name
        group = ("Outer" if name in OUTER else "GlyphRing" if name in GLYPH_RING
                 else "Chevrons" if name == HOUSINGS else "Rig")
        groups[group].objects.link(obj)
    # The light mask is referenced relative to the source; make it absolute so it survives the move (saving remaps it).
    for image in bpy.data.images:
        if image.filepath.startswith("//"):
            image.filepath = str((source.parent / image.filepath[2:]).resolve())
    ring = bpy.data.objects["RingRotation"]
    ring.animation_data_clear()
    # RingRotation turns about its local Y, the gate's axis; positive is clockwise as seen from the front.
    ring.rotation_euler = (0, -math.radians(CELL_OFFSET + CELL_AT_TOP * 360 / CELLS), 0)
    bpy.context.view_layer.update()


def light_materials():
    """ChevronMetal (dark) and ChevronLit, from the model's own light material."""
    source = bpy.data.materials["Light1"]
    materials = {}
    for name, factor in (("ChevronMetal", 0.0), ("ChevronLit", 1.0)):
        material = source.copy()
        material.name = name
        material.node_tree.nodes["Mix"].inputs["Factor"].default_value = factor
        material.use_fake_user = True  # ChevronLit is only swapped in at render time; keep it in the saved file
        materials[name] = material
    return materials


def split_lights(materials: dict) -> None:
    """Moves each chevron's light out of Lock.001 into its own `chevron-<n>-light` object, wearing ChevronMetal."""
    housings = bpy.data.objects[HOUSINGS]
    chevrons = bpy.data.collections["Chevrons"]
    slots = {i: slot.material.name for i, slot in enumerate(housings.material_slots) if slot.material}
    light_slots = {i: int(name[len("Light"):]) for i, name in slots.items() if name.startswith("Light")}
    for index, light in light_slots.items():
        obj = housings.copy()
        obj.data = housings.data.copy()
        obj.name = obj.data.name = f"chevron-{CHEVRONS[light]}-light"
        keep_faces(obj, {index})
        obj.data.materials.clear()
        obj.data.materials.append(materials["ChevronMetal"])
        for polygon in obj.data.polygons:
            polygon.material_index = 0
        chevrons.objects.link(obj)
    keep_faces(housings, set(slots) - set(light_slots))


def keep_faces(obj, material_indices: set) -> None:
    mesh = bmesh.new()
    mesh.from_mesh(obj.data)
    bmesh.ops.delete(mesh, geom=[f for f in mesh.faces if f.material_index not in material_indices], context="FACES")
    bmesh.ops.delete(mesh, geom=[v for v in mesh.verts if not v.link_faces], context="VERTS")
    mesh.to_mesh(obj.data)
    mesh.free()


def build_stage() -> None:
    """build_gate_scene.build_stage, in the model's units: the camera looks at the gate's face, the lights scaled up."""
    scene = bpy.context.scene
    metres = 1 / SCALE * 1000  # model metres per metre of our gate scene (where 1 unit = 1 mm)
    forward = Vector((0, 1, 0))  # from the camera into the gate

    camera = bpy.data.objects.new("RenderCam", bpy.data.cameras.new("RenderCam"))
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = ARTWORK / SCALE
    camera.data.clip_end = 40
    camera.location = CENTRE - forward * 15
    camera.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(camera)
    scene.camera = camera

    def light(name: str, offset: tuple, energy: float, size: float, colour: tuple) -> None:
        """`offset` in our gate scene's terms, metres from the gate's centre: right, up, toward the camera."""
        obj = bpy.data.objects.new(name, bpy.data.lights.new(name, "AREA"))
        obj.data.energy = energy * metres ** 2
        obj.data.size = size * metres
        obj.data.color = colour
        obj.location = CENTRE + Vector((offset[0], -offset[2], offset[1])) * metres
        obj.rotation_euler = (CENTRE - obj.location).to_track_quat("-Z", "Y").to_euler()
        scene.collection.objects.link(obj)

    light("TopLight", (0, 0, 1.6), 70, 2.2, (1.0, 0.98, 0.95))
    light("SideLight", (-0.75, 0.75, 1.1), 35, 1.2, (1.0, 0.96, 0.92))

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
    # The model's stone is far lighter than our cast metal: under our lights it washes out, and the lit lamps burn to
    # peach. Darker, the stone is the show's grey and the lamps read red (dark) and amber (lit).
    scene.view_settings.exposure = EXPOSURE
    scene.cycles.samples = 256
    scene.cycles.use_denoising = True
    scene.use_nodes = False  # the model's compositor glare would bloom the lit chevrons past their outlines
    scene.frame_set(0)


# MARK: - Measuring the gate for the app


def artwork(point: Vector) -> tuple:
    """A world point, seen from the front, in artwork coordinates (y down)."""
    offset = point - CENTRE
    return (ARTWORK / 2 + offset.x * SCALE, ARTWORK / 2 - offset.z * SCALE)


def world_points(obj) -> list:
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    points = [evaluated.matrix_world @ v.co for v in mesh.vertices]
    evaluated.to_mesh_clear()
    return points


def lamp_faces(obj) -> list:
    """The lamp's faces that face the camera, as lists of world points."""
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    matrix = evaluated.matrix_world
    normals = matrix.to_3x3().inverted().transposed()
    faces = [[matrix @ mesh.vertices[i].co for i in polygon.vertices] for polygon in mesh.polygons
             if (normals @ polygon.normal).normalized().y < -0.2]
    evaluated.to_mesh_clear()
    return faces


def clockwise(points: list) -> list:
    """The polygon wound one way, so a path of many such faces fills their union (non-zero rule)."""
    area = sum(x0 * y1 - x1 * y0 for (x0, y0), (x1, y1) in zip(points, points[1:] + points[:1]))
    return points if area > 0 else points[::-1]


def hull(points: list) -> list:
    """Convex hull (monotone chain) of 2D points."""
    points = sorted(set((round(x, 3), round(y, 3)) for x, y in points))

    def half(sequence):
        out = []
        for p in sequence:
            while len(out) >= 2 and ((out[-1][0] - out[-2][0]) * (p[1] - out[-2][1])
                                     - (out[-1][1] - out[-2][1]) * (p[0] - out[-2][0])) <= 0:
                out.pop()
            out.append(p)
        return out[:-1]

    return half(points) + half(reversed(points))


def angle_of(point: Vector) -> float:
    """Degrees clockwise from the top, seen from the front."""
    offset = point - CENTRE
    return math.degrees(math.atan2(offset.x, offset.z)) % 360


def radial_gap(objects: list, angles: list, start: float, end: float) -> tuple:
    """Ray-casts the objects from the front along `angles`; returns the widest radius range (m) none of them covers."""
    from mathutils.bvhtree import BVHTree

    depsgraph = bpy.context.evaluated_depsgraph_get()
    trees = [BVHTree.FromObject(obj, depsgraph) for obj in objects]
    step = 0.001
    covered = []
    for i in range(int((end - start) / step)):
        r = start + i * step
        hit = False
        for angle in angles:
            a = math.radians(angle)
            origin = CENTRE + Vector((r * math.sin(a), -20, r * math.cos(a)))
            for obj, tree in zip(objects, trees):
                local = obj.matrix_world.inverted()
                if tree.ray_cast(local @ origin, (local.to_3x3() @ Vector((0, 1, 0))).normalized())[0] is not None:
                    hit = True
                    break
            if hit:
                break
        covered.append((r, hit))
    best, run = (0, 0), None
    for r, hit in covered:
        if not hit:
            run = (run[0], r) if run else (r, r)
            if run[1] - run[0] > best[1] - best[0]:
                best = run
        else:
            run = None
    return best


def measure() -> dict:
    lights = {int(o.name.split("-")[1]): o for o in bpy.data.collections["Chevrons"].objects
              if o.name.endswith("-light")}
    housing_points = world_points(bpy.data.objects[HOUSINGS])
    chevrons = []
    for number, obj in sorted(lights.items()):
        angle = ANGLES[number]

        def near(point: Vector) -> bool:  # Light1 also has a couple of stray faces far from its chevron
            return abs((angle_of(point) - angle + 180) % 360 - 180) < 15

        faces = [f for f in lamp_faces(obj) if all(near(p) for p in f)]
        points = [p for f in faces for p in f]
        chevrons.append({
            "number": number,
            "angle": angle,
            "outline": [hull([artwork(p) for p in points + [p for p in housing_points if near(p)]])],
            "light": [clockwise([artwork(p) for p in f]) for f in faces],
        })

    # The lip: where the body starts, seen from the front.
    body = [bpy.data.objects[name] for name in OUTER] + [bpy.data.objects[HOUSINGS]] + list(lights.values())
    lip_gap = radial_gap(body, [20, 60, 100, 140, 180], 0.0, 2.75)
    # The glyph band: what the body leaves uncovered all the way round, between chevrons.
    between = [a + 20 for a in range(0, 360, 40)]
    band = radial_gap(body, between, 2.65, 3.2)
    return {
        "inner": lip_gap[1] * SCALE,
        "band": (band[0] * SCALE, band[1] * SCALE),
        "chevrons": chevrons,
    }


def fmt(value: float) -> str:
    return f"{value:.3f}".rstrip("0").rstrip(".")


def path(polygons: list, places: int = 3) -> str:
    def number(value: float) -> str:
        return f"{value:.{places}f}".rstrip("0").rstrip(".")

    def one(points: list) -> str:
        head, *rest = points
        return (f"M {number(head[0])} {number(head[1])} "
                + " ".join(f"L {number(x)} {number(y)}" for x, y in rest) + " Z")

    return " ".join(one(points) for points in polygons)


def swift(geometry: dict) -> str:
    cells = "\n".join(f'        "{slug}",' for slug in CELL_ORDER)
    chevrons = "\n".join(
        f'        GateChevronData(number: {c["number"]}, angle: {c["angle"]}, d: "{path(c["outline"])}",\n'
        f'                        light: "{path(c["light"], places=1)}"),'
        for c in geometry["chevrons"])
    return f"""// Generated by scripts/blender/build_community_gate_scene.py from erickjohnp's gate model: never edit by hand.
// Gate geometry in the 900×900 artwork space of the rendered gate layers.

import CoreGraphics

extension GateArtwork {{
    static let cellCount = {CELLS}
    /// Radius of the inner lip: the event horizon and the iris fill this circle.
    static let innerRadius: CGFloat = {fmt(geometry["inner"])}
    /// The glyph ring shows through the gate between these radii, except under the chevrons.
    static let glyphRingInnerRadius: CGFloat = {fmt(geometry["band"][0])}
    static let glyphRingOuterRadius: CGFloat = {fmt(geometry["band"][1])}

    /// Glyph slugs in their cells, clockwise from the top. The last cell holds a glyph that isn't on the DHD.
    static let cellOrder: [String] = [
{cells}
    ]

    /// Each chevron's outline (housing and light), for clipping the lit layer, and its light alone (the lamp's faces).
    static let chevronData: [GateChevronData] = [
{chevrons}
    ]
}}
"""


def main() -> None:
    args = parse_args()
    if args.out.exists() and not args.force:
        sys.exit(f"{args.out} exists; it may hold hand edits. Pass --force to rebuild it.")
    if not args.source.exists():
        sys.exit(f"{args.source} is missing; download the model from https://erickjohnp.gumroad.com/l/lsrWym")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_model(args.source)
    split_lights(light_materials())
    build_stage()

    geometry = measure()
    args.swift.write_text(swift(geometry))
    print("MEASURED", {k: v for k, v in geometry.items() if k != "chevrons"},
          [(c["number"], c["angle"]) for c in geometry["chevrons"]])

    args.out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.out.resolve()), compress=True)
    print("SAVED", args.out)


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
