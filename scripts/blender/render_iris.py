"""Renders the iris closing, frame by frame, from art/iris/iris.blend. Never saves the .blend.

Run inside Blender (or use scripts/render_iris.sh):
    $BLENDER -b --python-exit-code 1 -P scripts/blender/render_iris.py -- \
        --blend art/iris/iris.blend --out DIR [--frames 214] [--samples 64] [--resolution 1024]

Writes DIR/frame_0001.png … one per frame of the close (open → sealed, eased in and out like the app's animation),
each swinging the blades with build_iris_scene.set_closure.
"""

import argparse
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_iris_scene as iris  # noqa: E402
from render_dhd_layers import use_metal  # noqa: E402


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--blend", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--frames", type=int, default=214)  # the longer of Iris.closeDuration and openDuration at 60 fps
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--resolution", type=int, default=1024)
    parser.add_argument("--only", type=int, nargs="*", help="render just these frames (for previews)")
    return parser.parse_args(argv)


def ease(t: float) -> float:
    """SwiftUI's .easeInOut, near enough: slow away from open, slow into sealed."""
    return t * t * (3 - 2 * t)


def main() -> None:
    args = parse_args()
    bpy.ops.wm.open_mainfile(filepath=str(args.blend.resolve()))
    scene = bpy.context.scene
    scene.cycles.samples = args.samples
    scene.render.resolution_x = scene.render.resolution_y = args.resolution
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    use_metal(scene)
    args.out.mkdir(parents=True, exist_ok=True)
    for frame in args.only or range(1, args.frames + 1):
        closure = ease((frame - 1) / (args.frames - 1))
        iris.set_closure(closure)
        scene.render.filepath = str((args.out / f"frame_{frame:04d}.png").resolve())
        bpy.ops.render.render(write_still=True)
        print(f"RENDERED frame {frame} closure {closure:.3f}")


main()
