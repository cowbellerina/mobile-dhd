"""Builds art/kawoosh/kawoosh.blend: the kawoosh (the unstable vortex) as an animated plume of water, seen head-on.

Run inside Blender (or use scripts/render_kawoosh.sh):
    $BLENDER -b -P scripts/blender/build_kawoosh_scene.py -- --out art/kawoosh/kawoosh.blend [--force]

The .blend is the hand-editable source of the look; this script refuses to overwrite it unless --force is given.

Coordinates: 1 unit = the gate's lip radius. The gate's plane is z = 0 and the camera looks down -z from +z, so the
plume bursts out toward the camera. The camera frames a square `REACH` lip radii from the centre at z = 0, the same
square the app draws the kawoosh in (`Kawoosh.reach`), and the animation lasts `Kawoosh.duration`.

The plume is a disc mesh shaped as a dome. Keyframed scale stretches it into a column that bursts out, overshoots and
is drawn back in; a Displace modifier churns its surface with moving noise and a twist swirls it. Its material is
emissive water: white-blue where it faces the camera, deep blue where it turns away, with glossy highlights, fading
to nothing where it meets the gate and as it's drawn back.
"""

import argparse
import math
import sys
from pathlib import Path

import bpy

FPS = 60
DURATION = 1.7  # Kawoosh.duration
FRAMES = round(FPS * DURATION)
REACH = 1.45  # Kawoosh.reach
PLUME_RADIUS = 1.15  # the plume's base, in lip radii: a little past the lip
CAMERA_DISTANCE = 14.0  # far enough that perspective doesn't blow the plume's tip up past the gate


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--force", action="store_true")
    return parser.parse_args(argv)


def frame(seconds: float) -> int:
    return 1 + round(seconds * FPS)


def build_mesh():
    """A disc of concentric rings shaped as a dome of height 1, its rim on the gate's plane."""
    rings, segments = 110, 220
    verts = [(0.0, 0.0, 1.0)]
    for ring in range(1, rings + 1):
        rho = PLUME_RADIUS * ring / rings
        z = (1 - (rho / PLUME_RADIUS) ** 2) ** 0.5
        for segment in range(segments):
            angle = 2 * math.pi * segment / segments
            verts.append((rho * math.cos(angle), rho * math.sin(angle), z))
    faces = []
    for segment in range(segments):
        faces.append((0, 1 + segment, 1 + (segment + 1) % segments))
    for ring in range(rings - 1):
        inner, outer = 1 + ring * segments, 1 + (ring + 1) * segments
        for segment in range(segments):
            following = (segment + 1) % segments
            faces.append((inner + segment, outer + segment, outer + following, inner + following))
    mesh = bpy.data.meshes.new("Plume")
    mesh.from_pydata(verts, [], faces)
    mesh.shade_smooth()
    return mesh


def keyframe(target, path: str, keys) -> None:
    for seconds, value in keys:
        setattr(target, path, value)
        target.keyframe_insert(path, frame=frame(seconds))


def build_plume(material):
    plume = bpy.data.objects.new("Plume", build_mesh())
    bpy.context.scene.collection.objects.link(plume)
    plume.data.materials.append(material)

    # Out fast, a moment at full stretch with a little overshoot, then drawn back in more slowly, shrinking to the
    # centre as it goes.
    keyframe(plume, "scale", [
        (0.0, (0.25, 0.25, 0.0)),
        (0.2, (0.92, 0.92, 2.4)),
        (0.33, (0.97, 0.97, 2.75)),
        (0.5, (0.92, 0.92, 2.45)),
        (1.0, (0.7, 0.7, 1.3)),
        (1.55, (0.15, 0.15, 0.1)),
        (DURATION, (0.0, 0.0, 0.0)),
    ])

    # Churning: noise that moves through the water, strongest while the plume is out.
    churn = bpy.data.objects.new("Churn", None)
    bpy.context.scene.collection.objects.link(churn)
    keyframe(churn, "location", [(0.0, (0.0, 0.0, 0.0)), (DURATION, (0.4, -0.3, -3.0))])
    keyframe(churn, "rotation_euler", [(0.0, (0.0, 0.0, 0.0)), (DURATION, (0.0, 0.0, math.radians(140)))])
    texture = bpy.data.textures.new("Churn", "CLOUDS")
    texture.noise_scale = 0.45
    texture.noise_depth = 2
    displace = plume.modifiers.new("Churn", "DISPLACE")
    displace.texture = texture
    displace.texture_coords = "OBJECT"
    displace.texture_coords_object = churn
    displace.direction = "NORMAL"
    displace.mid_level = 0.5
    keyframe(displace, "strength", [(0.0, 0.05), (0.25, 0.32), (0.6, 0.22), (DURATION, 0.05)])

    # The swirl.
    twist = plume.modifiers.new("Swirl", "SIMPLE_DEFORM")
    twist.deform_method = "TWIST"
    twist.deform_axis = "Z"
    keyframe(twist, "angle", [(0.0, 0.0), (DURATION, math.radians(220))])
    return plume


def build_material():
    material = bpy.data.materials.new("Water")
    material.use_nodes = True
    material.surface_render_method = "BLENDED"
    nodes, links = material.node_tree.nodes, material.node_tree.links
    nodes.clear()

    output = nodes.new("ShaderNodeOutputMaterial")
    facing = nodes.new("ShaderNodeLayerWeight")
    facing.inputs["Blend"].default_value = 0.45
    coords = nodes.new("ShaderNodeTexCoord")

    # Streaks of lighter and deeper blue swirling through the water, white only where it's nearest.
    streaks = nodes.new("ShaderNodeTexNoise")
    streaks.inputs["Scale"].default_value = 2.2
    streaks.inputs["Detail"].default_value = 4
    streaks.inputs["Distortion"].default_value = 1.2
    links.new(coords.outputs["Object"], streaks.inputs["Vector"])
    water_tint = nodes.new("ShaderNodeValToRGB")
    water_tint.color_ramp.elements[0].position = 0.35
    water_tint.color_ramp.elements[0].color = (0.02, 0.16, 0.75, 1)  # deep blue
    water_tint.color_ramp.elements[1].position = 0.7
    water_tint.color_ramp.elements[1].color = (0.35, 0.65, 1.0, 1)   # light blue
    links.new(streaks.outputs["Fac"], water_tint.inputs["Fac"])
    near = nodes.new("ShaderNodeMapRange")  # facing 0 (toward the camera) → 1
    near.inputs["From Min"].default_value = 0.25
    near.inputs["From Max"].default_value = 0.0
    links.new(facing.outputs["Facing"], near.inputs["Value"])
    tint = nodes.new("ShaderNodeMix")
    tint.data_type = "RGBA"
    tint.inputs["B"].default_value = (0.85, 0.94, 1.0, 1)
    links.new(near.outputs["Result"], tint.inputs["Factor"])
    links.new(water_tint.outputs["Color"], tint.inputs["A"])

    emission = nodes.new("ShaderNodeEmission")
    emission.inputs["Strength"].default_value = 1.1
    links.new(tint.outputs["Result"], emission.inputs["Color"])

    gloss = nodes.new("ShaderNodeBsdfPrincipled")
    gloss.inputs["Base Color"].default_value = (0.02, 0.08, 0.3, 1)
    gloss.inputs["Roughness"].default_value = 0.12
    gloss.inputs["Coat Weight"].default_value = 0.6
    water = nodes.new("ShaderNodeAddShader")
    links.new(emission.outputs["Emission"], water.inputs[0])
    links.new(gloss.outputs["BSDF"], water.inputs[1])

    # Opacity: none where the plume meets the gate's plane, less where it turns away, and the whole plume fading in
    # as it bursts and out as it's drawn back.
    split = nodes.new("ShaderNodeSeparateXYZ")
    links.new(coords.outputs["Object"], split.inputs["Vector"])
    base = nodes.new("ShaderNodeMapRange")
    base.inputs["From Min"].default_value = 0.0
    base.inputs["From Max"].default_value = 0.12
    links.new(split.outputs["Z"], base.inputs["Value"])
    edge = nodes.new("ShaderNodeMapRange")
    edge.inputs["To Min"].default_value = 0.55
    links.new(facing.outputs["Facing"], edge.inputs["Value"])
    edge.inputs["From Min"].default_value = 1.0  # facing 0 (toward the camera) → opaque
    edge.inputs["From Max"].default_value = 0.0
    fade = nodes.new("ShaderNodeValue")
    fade.name = "Fade"
    keyframe(fade.outputs[0], "default_value", [(0.0, 0.0), (0.05, 1.0), (0.95, 0.9), (1.45, 0.0)])
    opacity = nodes.new("ShaderNodeMath")
    opacity.operation = "MULTIPLY"
    links.new(base.outputs["Result"], opacity.inputs[0])
    links.new(edge.outputs["Result"], opacity.inputs[1])
    total = nodes.new("ShaderNodeMath")
    total.operation = "MULTIPLY"
    links.new(opacity.outputs["Value"], total.inputs[0])
    links.new(fade.outputs["Value"], total.inputs[1])

    transparent = nodes.new("ShaderNodeBsdfTransparent")
    mix = nodes.new("ShaderNodeMixShader")
    links.new(total.outputs["Value"], mix.inputs["Fac"])
    links.new(transparent.outputs["BSDF"], mix.inputs[1])
    links.new(water.outputs["Shader"], mix.inputs[2])
    links.new(mix.outputs["Shader"], output.inputs["Surface"])
    return material


def build_stage() -> None:
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.frame_start = 1
    scene.frame_end = FRAMES

    camera = bpy.data.objects.new("RenderCam", bpy.data.cameras.new("RenderCam"))
    camera.data.sensor_fit = "HORIZONTAL"
    camera.data.angle = 2 * math.atan(REACH / CAMERA_DISTANCE)
    camera.data.clip_end = 50
    camera.location = (0, 0, CAMERA_DISTANCE)
    scene.collection.objects.link(camera)
    scene.camera = camera

    # Highlights from the upper left, as on the gate (y is up in the scene).
    light = bpy.data.objects.new("KeyLight", bpy.data.lights.new("KeyLight", "AREA"))
    light.data.energy = 900
    light.data.size = 3
    light.location = (-4, 4, 6)
    light.rotation_euler = (math.radians(-35), math.radians(-35), 0)
    scene.collection.objects.link(light)

    world = bpy.data.worlds.new("World")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0
    scene.world = world

    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = scene.render.resolution_y = 1024
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.eevee.taa_render_samples = 64


def main() -> None:
    args = parse_args()
    if args.out.exists() and not args.force:
        sys.exit(f"{args.out} exists; it may hold hand edits. Pass --force to rebuild it.")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_plume(build_material())
    build_stage()
    args.out.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(args.out.resolve()), compress=True)
    print("SAVED", args.out, FRAMES, "frames")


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
