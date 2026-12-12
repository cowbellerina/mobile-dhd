"""Builds art/iris/iris.blend: the gate's iris, from the "Stargate Iris Model" by erickjohnp
(https://erickjohnp.gumroad.com/l/NunMw), lit and framed like the rendered gate.

Run inside Blender (or use scripts/render_iris.sh):
    $BLENDER -b -P scripts/blender/build_iris_scene.py -- \
        --source art/iris/source/SG_Iris_Finishn.blend --out art/iris/iris.blend [--force]

The model is bought, not ours to publish: its licence allows using it in apps and games, but not sharing the file. So
neither the source nor the .blend built from it is in git (see .gitignore); download the source from the link above.
The renders made from it (DHD/Resources/IrisClose.mov, IrisOpen.mov, IrisClosed.png) are in the app as the licence
allows. The .blend is the hand-editable source of the look; this script refuses to overwrite it unless --force is given.

The source is only read, never saved. Its rig is copied in as authored: twenty blades (Iris_Mesh), each skinned to a bone
hinged on a ring of radius 2.62 model units; every bone copies the Y rotation of one control (Iris_Control), which swings
them from open (-1.0507, its Limit Rotation minimum) to sealed (0). Open, the blades clear exactly that ring; sealed,
they cover all of it. So the ring is the gate's lip: the model is scaled so it matches `GateArtwork.innerRadius`, and
whatever lies past it is hidden behind the gate in the app, as the iris's mechanism is in the show.

Coordinates match the gate scene (1 artwork unit = 1 mm, the gate's centre at (0.45, 0.45)), so the gate's lights from
build_gate_scene.py light the iris the same way. The camera frames the lip's circle, which is where the app draws the
iris.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_dhd_scene as dhd  # noqa: E402
import build_gate_scene as gate  # noqa: E402

MM = dhd.MM
CENTRE = dhd.ARTWORK_SIZE / 2
LIP = 328 * MM          # GateArtwork.innerRadius
MODEL_LIP = 2.62        # the blades' hinge ring, in model units
OPEN = -1.0507          # Iris_Control's Y rotation when open; 0 is sealed
OBJECTS = ("Iris_Bone.000", "Iris_Control", "Iris_Mesh")

# The steel: our gate's cast metal (build_dhd_scene.textured), cooler, and evened out so the blades read as one light
# steel rather than mottled with dark patches. EVEN is how much of the texture's colour gives way to STEEL.
EVEN = 0.8
STEEL = (0.065, 0.065, 0.065, 1)


def set_closure(closure: float) -> None:
    """Swings the blades to `closure` (0 open … 1 sealed)."""
    bpy.data.objects["Iris_Control"].rotation_euler[1] = OPEN * (1 - closure)


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--force", action="store_true")
    return parser.parse_args(argv)


def import_rig(source: Path) -> None:
    with bpy.data.libraries.load(str(source.resolve()), link=False) as (data_from, data_to):
        data_to.objects = [name for name in data_from.objects if name in OBJECTS]
    missing = set(OBJECTS) - {obj.name for obj in data_to.objects if obj}
    if missing:
        sys.exit(f"{source} has no {', '.join(sorted(missing))}; is it the iris model?")
    collection = bpy.data.collections.new("Iris")
    bpy.context.scene.collection.children.link(collection)
    for obj in data_to.objects:
        collection.objects.link(obj)
    rig = bpy.data.objects["Iris_Bone.000"]
    # The model faces +X with its hinge ring around the origin; the gate scene faces +Z (the camera looks down) with the
    # lip around CENTRE.
    rig.rotation_mode = "XYZ"  # the model's armature turns by quaternion, which would ignore rotation_euler
    rig.rotation_euler = (0, -math.pi / 2, 0)
    rig.scale = (LIP / MODEL_LIP,) * 3
    rig.location = (CENTRE, CENTRE, 0)


def build_material():
    """Our steel in place of the model's own, a mirror-polished metal that turns white under the gate's lights."""
    material = dhd.textured("IrisSteel", asset="rust_coarse_01", tile=0.6, tint=(0.66, 0.7, 0.76), saturation=0.03,
                            value=0.3, metallic=0.75, roughness=(0.45, 0.7), normal_strength=0.3, edge_wear=0.6,
                            grime=0.6)
    nodes, links = material.node_tree.nodes, material.node_tree.links
    # textured() maps by object coordinates, which in this rig are the model's (sideways and 8× too big); read the
    # scene's instead, through an empty at the origin. Its box projection also picks faces by the model's axes, so the
    # blades, which lie flat facing the camera, get a flat projection instead.
    origin = bpy.data.objects.new("TextureSpace", None)
    bpy.context.scene.collection.objects.link(origin)
    for node in nodes:
        if node.type == "TEX_COORD":
            node.object = origin
        elif node.type == "TEX_IMAGE":
            node.projection = "FLAT"
    # Even out the colour: mix the graded texture toward STEEL.
    graded = next(node for node in nodes if node.type == "HUE_SAT")
    even = nodes.new("ShaderNodeMix")
    even.data_type = "RGBA"
    even.inputs["Factor"].default_value = EVEN
    even.inputs["B"].default_value = STEEL
    for link in list(graded.outputs["Color"].links):
        links.new(even.outputs["Result"], link.to_socket)
    links.new(graded.outputs["Color"], even.inputs["A"])
    return material


def build_stage() -> None:
    gate.build_stage()  # the gate's lights, world and Cycles settings
    scene = bpy.context.scene
    camera = scene.camera
    camera.data.ortho_scale = 2 * LIP
    camera.location = (CENTRE, CENTRE, 2)
    scene.render.resolution_x = scene.render.resolution_y = 1024
    scene.cycles.samples = 64


def main() -> None:
    args = parse_args()
    if args.out.exists() and not args.force:
        sys.exit(f"{args.out} exists; it may hold hand edits. Pass --force to rebuild it.")
    if not args.source.exists():
        sys.exit(f"{args.source} is missing; download the model from https://erickjohnp.gumroad.com/l/NunMw")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    import_rig(args.source)
    blades = bpy.data.objects["Iris_Mesh"]
    blades.data.materials.clear()
    blades.data.materials.append(build_material())
    build_stage()
    set_closure(1.0)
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
