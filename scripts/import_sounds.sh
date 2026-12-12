#!/bin/sh
# Imports the app's sound effects from the Stargate Carter Addon Pack (CAP) resources into DHD/Resources/Sounds:
# fetches each source at a pinned commit, trims the silence off both ends (so a tap sounds at once), fades the ends
# and writes 44.1 kHz, 16-bit stereo WAV under the name DHDSound plays it by.
#   scripts/import_sounds.sh
# Needs ffmpeg (brew install ffmpeg). See "Sounds and haptics" in docs/development.md for where the sounds come from.
set -eu
cd "$(dirname "$0")/.."
CAP=https://raw.githubusercontent.com/RafaelDeJongh/cap_resources/0ee179ef831d4cfd4767d8bb29308b4ca23bf73e/sound/stargate
OUT=DHD/Resources/Sounds
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# import <CAP path> <output name> [extra ffmpeg filters, e.g. to cut it short]
import() {
    curl -sfL -o "$TMP/source" "$CAP/$1"
    trim="silenceremove=start_periods=1:start_threshold=-40dB:start_silence=0.005"
    tail="areverse,silenceremove=start_periods=1:start_threshold=-60dB:start_silence=0.02,areverse"
    ffmpeg -v error -y -i "$TMP/source" -af "$trim,$tail,afade=t=in:d=0.003${3:+,$3}" \
        -ar 44100 -ac 2 -c:a pcm_s16le -map_metadata -1 -fflags +bitexact -flags:a +bitexact "$OUT/$2.wav"
    echo "Wrote $OUT/$2.wav"
}

import dhd/sg1/press.mp3 SG-1-Glyph-Hit-1
import sg1/chevron_incoming.mp3 Gate-Chevron-Lock
import sg1/open.mp3 Kawoosh-1
import sg1/fail.mp3 SG-1-Dial-Abort
import gate_close.mp3 Wormhole-Shutdown
# The iris renders last as long as these (Iris.closeDuration, Iris.openDuration; IrisTests checks).
import iris/close.mp3 Iris-Close
import iris/open.mp3 Iris-Open
