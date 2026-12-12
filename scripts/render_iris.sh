#!/bin/sh
# Renders the Blender iris into DHD/Resources: IrisClose.mov (open → sealed, 3.38 s) and IrisOpen.mov (sealed → open,
# 3.57 s), HEVC with alpha at 60 fps, and IrisClosed.png, the sealed iris shown between them. See IrisView.
# The lengths are the iris sounds' (Iris.closeDuration, Iris.openDuration); change them together.
#   scripts/render_iris.sh [--samples N] [--resolution PX]
# Builds art/iris/iris.blend only when it's missing; an existing .blend (possibly hand-edited) is rendered as is. Building
# it needs the bought iris model at art/iris/source/SG_Iris_Finishn.blend (https://erickjohnp.gumroad.com/l/NunMw), which
# isn't in git; see scripts/blender/build_iris_scene.py.
# Needs ffmpeg with VideoToolbox (brew install ffmpeg).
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

scripts/blender/fetch_assets.py  # CC0 textures/HDRI the .blend references; skips files already present

if [ ! -f art/iris/iris.blend ]; then
    # Neutral HOME: Blender saves its file-browser default (the home directory) into the .blend.
    HOME=/var/empty "$BLENDER" -b --python-exit-code 1 -P scripts/blender/build_iris_scene.py -- \
        --source art/iris/source/SG_Iris_Finishn.blend --out art/iris/iris.blend
fi

CLOSE=203  # Iris.closeDuration at 60 fps
OPEN=214   # Iris.openDuration at 60 fps
RUN=$((CLOSE > OPEN ? CLOSE : OPEN))  # one eased close, rendered once; both videos are cut from it

FRAMES=$(mktemp -d)
trap 'rm -rf "$FRAMES"' EXIT
"$BLENDER" -b --python-exit-code 1 -P scripts/blender/render_iris.py -- --blend art/iris/iris.blend \
    --out "$FRAMES/run" --frames "$RUN" --samples "$SAMPLES" --resolution "$RESOLUTION"

# pick <dir> <frames of the run>: copies those frames of the run into <dir>, numbered from 1.
pick() {
    mkdir "$FRAMES/$1"
    i=1
    for frame in $2; do
        cp "$FRAMES/run/frame_$(printf %04d "$frame").png" "$FRAMES/$1/frame_$(printf %04d "$i").png"
        i=$((i + 1))
    done
}

encode() {  # encode <input pattern> <output>
    ffmpeg -v error -y -framerate 60 -start_number 1 -i "$1" \
        -c:v hevc_videotoolbox -alpha_quality 0.85 -q:v 65 -tag:v hvc1 -pix_fmt bgra "$2"
}
# Closing is the run, evenly sampled down to $CLOSE frames; opening is the run backwards, sampled to $OPEN.
pick close "$(python3 -c "print(' '.join(str(1 + round(k * ($RUN - 1) / ($CLOSE - 1))) for k in range($CLOSE)))")"
pick open "$(python3 -c "print(' '.join(str($RUN - round(k * ($RUN - 1) / ($OPEN - 1))) for k in range($OPEN)))")"
encode "$FRAMES/close/frame_%04d.png" DHD/Resources/IrisClose.mov
encode "$FRAMES/open/frame_%04d.png" DHD/Resources/IrisOpen.mov

mkdir -p DHD/Resources/Assets.xcassets/IrisClosed.imageset
cp "$FRAMES/run/frame_$(printf %04d "$RUN").png" DHD/Resources/Assets.xcassets/IrisClosed.imageset/IrisClosed.png
cat > DHD/Resources/Assets.xcassets/IrisClosed.imageset/Contents.json <<'JSON'
{
  "images": [
    {
      "filename": "IrisClosed.png",
      "idiom": "universal"
    }
  ],
  "info": {
    "author": "xcode",
    "version": 1
  }
}
JSON
echo "Wrote DHD/Resources/IrisClose.mov, IrisOpen.mov and IrisClosed.png"
