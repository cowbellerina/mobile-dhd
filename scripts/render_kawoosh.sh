#!/bin/sh
# Renders the Blender kawoosh into DHD/Resources/Kawoosh.mov: HEVC with alpha, 60 fps, 1.7 s, played over the gate
# as a wormhole forms (KawooshView).
#   scripts/render_kawoosh.sh [--samples N] [--resolution PX]
# Builds art/kawoosh/kawoosh.blend only when it's missing; an existing .blend (possibly hand-edited) is rendered as
# is. Needs ffmpeg with VideoToolbox (brew install ffmpeg).
set -eu
cd "$(dirname "$0")/.."
BLENDER=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}
SAMPLES=64
RESOLUTION=1024
while [ $# -gt 0 ]; do
    case "$1" in
        --samples) SAMPLES=$2; shift 2 ;;
        --resolution) RESOLUTION=$2; shift 2 ;;
        *) echo "unknown option $1" >&2; exit 2 ;;
    esac
done

if [ ! -f art/kawoosh/kawoosh.blend ]; then
    # Neutral HOME: Blender saves its file-browser default (the home directory) into the .blend.
    HOME=/var/empty "$BLENDER" -b --python-exit-code 1 -P scripts/blender/build_kawoosh_scene.py -- \
        --out art/kawoosh/kawoosh.blend
fi

FRAMES=$(mktemp -d)
trap 'rm -rf "$FRAMES"' EXIT
"$BLENDER" -b art/kawoosh/kawoosh.blend --python-exit-code 1 --python-expr "
import bpy
scene = bpy.context.scene
scene.render.resolution_x = scene.render.resolution_y = $RESOLUTION
scene.eevee.taa_render_samples = $SAMPLES
" -o "$FRAMES/frame_####" -a

ffmpeg -v error -y -framerate 60 -start_number 1 -i "$FRAMES/frame_%04d.png" \
    -c:v hevc_videotoolbox -alpha_quality 0.85 -q:v 65 -tag:v hvc1 -pix_fmt bgra \
    DHD/Resources/Kawoosh.mov
echo "Wrote DHD/Resources/Kawoosh.mov"
