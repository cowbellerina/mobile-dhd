#!/bin/sh
# Renders the gate layers (GateBase, GateGlyphRing, GateChevronsLit) into DHD/Resources/Assets.xcassets.
#   scripts/render_gate.sh [--samples N] [--resolution PX]
# The gate is erickjohnp's Stargate model (https://erickjohnp.gumroad.com/l/lsrWym), which isn't in git: put it in art/gate/source/. Builds
# art/gate/community.blend from it only when that's missing, writing the app's gate geometry
# (DHD/Artwork/GateArtwork+Paths.swift) at the same time; an existing .blend (possibly hand-edited) is rendered as is.
# GateRenderAlignmentTests catches drift between the renders and the geometry.
set -eu
cd "$(dirname "$0")/.."
BLENDER=${BLENDER:-/Applications/Blender.app/Contents/MacOS/Blender}

scripts/blender/fetch_assets.py  # CC0 HDRI the .blend references; skips files already present

if [ ! -f art/gate/community.blend ]; then
    # Neutral HOME: Blender saves its file-browser default (the home directory) into the .blend.
    HOME=/var/empty "$BLENDER" -b --python-exit-code 1 -P scripts/blender/build_community_gate_scene.py -- \
        --source art/gate/source/Stargate24FinalGumroad.blend --out art/gate/community.blend \
        --swift DHD/Artwork/GateArtwork+Paths.swift
fi
"$BLENDER" -b --python-exit-code 1 -P scripts/blender/render_gate_layers.py -- \
    --blend art/gate/community.blend --assets DHD/Resources/Assets.xcassets "$@"
