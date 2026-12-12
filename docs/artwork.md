# Artwork

## Geometry

The DHD and chevron glyphs are SVG path data, originally taken from the Expo app (tag `v1.1.0`). The same shapes
live in two places, edited by hand:

- `DHD/Artwork/DHDArtwork+Paths.swift` and `DHD/Artwork/ChevronArtwork+Paths.swift`: what the app uses.
- `art/dhd/dhd-layout.svg` and `art/chevrons/chevron-layout.svg`: the input for the Blender scenes.

Changing only the look (materials, lights, textures) needs neither. When you move or reshape a key or the dome, update
both, then rebuild the scene and re-render (below).

The paths, in the artwork's 900×900 coordinate space, are the DHD's touch surface: taps are hit-tested against the key
and dome paths (`DHDArtwork.target(at:)`), and VoiceOver elements use their bounds. The chevron paths are the source
of the rendered chevron tiles (below).

## Rendered DHD

The DHD itself is drawn from three pre-rendered, pixel-aligned images in the asset catalog: `DHDBase` (unlit),
`DHDKeysLit` (every key lit and pressed) and `DHDDomeLit`. `DialHomeDeviceView` shows the base, then the lit keys
clipped to each dialed key's path, then the lit dome clipped to the dome path.

The images are rendered with [Blender](https://www.blender.org) 5.2+ (`brew install --cask blender`):

| Step | File |
|---|---|
| Layout SVG | `art/dhd/dhd-layout.svg` |
| CC0 textures and HDRI from [Poly Haven](https://polyhaven.com), pinned by checksum, git-ignored | `art/dhd/assets/` (`scripts/blender/fetch_assets.py`) |
| 3D scene: cast-metal keys with embossed glyphs, textured materials, lights, orthographic top-down camera | `art/dhd/dhd.blend` (`scripts/blender/build_dhd_scene.py`) |
| Renders into `DHD/Resources/Assets.xcassets` | `scripts/blender/render_dhd_layers.py` |

`art/dhd/dhd.blend` is the hand-editable source of the look: open it in Blender, tweak materials, lights or modelling,
save, then re-render. The cast metal comes from a photo texture (`rust_coarse_01`, graded almost to grey) plus edge
wear and cavity grime driven by the shape; the pedestal uses `concrete_floor_damaged_01`. Glyphs are embossed: each
`key-<slug>-symbol` object rises ~1.8 mm above its key's panel with bevelled edges. A dialed key lights its
rim (the plate, `KeyMetal` → `KeyMetalLit`) and glyph only; the raised panel (`KeyPanel`) is never swapped. The dome is
red glass over a red volume (`DomeCrystal`) on a polished floor; lit, the volume glows.
Keep the `RenderCam` camera and the object and material names (`KeyMetal`/`KeyMetalLit`,
`GlyphInlay`/`GlyphInlayLit`, `DomeCrystal`/`DomeCrystalLit`), which the render script swaps between states.

```bash
scripts/render_dhd.sh                                # 2048 px, 256 samples, ~11 min on an M1 Pro GPU
scripts/render_dhd.sh --resolution 1024 --samples 64 # quick draft
```

`render_dhd.sh` builds the scene only if `art/dhd/dhd.blend` is missing. After changing the layout SVG, rebuild the
scene so renders and touch surface match again. To rebuild it from the script (this discards hand edits):

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P scripts/blender/build_dhd_scene.py -- \
    --svg art/dhd/dhd-layout.svg --out art/dhd/dhd.blend --force
```

`DHDRenderAlignmentTests` checks that the lit layers only change pixels inside the key and dome paths, and that every
key visibly lights up. Run it after every re-render; if it fails, the renders have drifted from the touch surface
(usually a camera or modelling change).

## App icon

`DHD/Resources/AppIcon.icon` is an Icon Composer document: the keystone frame and the point-of-origin glyph as two
white SVG layers (`Assets/frame.svg`, `Assets/glyph.svg`) over black, so iOS 26 renders them as Liquid Glass and
derives the dark, clear and tinted variants. Xcode also generates flat fallback icons for older iOS from it. Open it in
Icon Composer (in Xcode's Developer Tools) to tweak the glass, or preview a variant from the command line:

```bash
"/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool" \
    DHD/Resources/AppIcon.icon --export-image --output-file icon.png --platform iOS --rendition ClearDark \
    --width 1024 --height 1024 --scale 1
```

## Colours

Colours live in `DHD/Resources/Assets.xcassets` as named colours, used through Xcode's generated symbols
(`Color(.stageLight)`, `UIColor(resource: .barBackground)`). `AccentColor` is the amber of a lit chevron and the app's
global accent; `Stage*` are the stops of the `StageBackground` gradient; `Bar*` style
the tab bar.

## Rendered chevrons

The chevron display draws each slot from one of two atlases, also rendered in Blender: `ChevronAtlasBase` (unlit
tiles; its placeholder fills empty slots) and `ChevronAtlasLit` (rim and glyph glowing white, a locked chevron).
Each tile is a 72 mm cast-metal plate in the DHD's materials: a dark well, a raised square rim and the glyph embossed
in the well. `art/chevrons/chevron-layout.svg` lays every tile out in a grid, in the order of
`ChevronArtwork.atlasOrder`, which `ChevronArtwork.atlasTile(for:)` uses to cut a tile from an atlas. Keep the two in
sync. The layout's path data uses absolute commands with spaced numbers, because Blender's SVG importer misreads
minified path data.

`scripts/blender/render_chevrons.py` builds the tile scene in memory (no `.blend`) and renders both atlases;
`render_dhd.sh` runs it after the DHD layers. To render only the chevrons:

```bash
/Applications/Blender.app/Contents/MacOS/Blender -b --python-exit-code 1 -P scripts/blender/render_chevrons.py -- \
    --svg art/chevrons/chevron-layout.svg --assets DHD/Resources/Assets.xcassets   # ~1 min
```

## Rendered gate

The Stargate in Stargate mode is the "Stargate" model by erickjohnp (https://erickjohnp.gumroad.com/l/lsrWym), a Blender 2.93 file
(`Stargate24FinalGumroad.blend`), rendered in our own scene. Like the iris model by the same author, its licence allows
using it in apps, games and other projects but not sharing the file, so neither the model nor the scene built from it
is in git (`.gitignore`). To re-render, put the model and its `Mask/`
folder in `art/gate/source/`. Only the renders are in the app; the MIT licence of this repository doesn't cover them.

| Step | File |
|---|---|
| Model (not in git) | `art/gate/source/Stargate24FinalGumroad.blend` |
| Scene: the model as authored, our lights and camera (not in git) | `art/gate/community.blend` (`scripts/blender/build_community_gate_scene.py`) |
| Chevron outlines, ring radii and glyph cell order for the app (written by the same script, measured from the model) | `DHD/Artwork/GateArtwork+Paths.swift` |
| Renders into `DHD/Resources/Assets.xcassets` | `scripts/blender/render_gate_layers.py` |

The model keeps its own units and materials; the scene puts the gate's centre at the artwork's centre (its outer edge
445 units out), with the camera and lights of our earlier gate scene scaled to match, and an exposure of -1.6 stops so
its light stone reads as the show's grey on our dim stage. Each chevron's lamp is split off into its own
`chevron-<n>-light` object wearing `ChevronMetal` (the model's lamp material, dark red) or, lit, `ChevronLit` (the same
with its glow on). The model numbers its lamps from the top; the script maps them to ours.

The glyph ring holds the show's 39 glyphs in the show's order. 38 are our DHD's, matched to the model's by shape; one
isn't on the DHD. The ring is turned so that glyph is in the last cell (GateArtwork's blank), and `CELL_ORDER` in the
build script lists our slugs clockwise from the top.

Three pixel-aligned layers, 2048 px:

- `GateBase`: the gate and its chevrons, unlit; transparent inside the lip and over the glyph band.
- `GateGlyphRing`: the glyph ring alone. `GateView` rotates it about the centre (behind `GateBase`), so its lighting
  is soft and even.
- `GateChevronsLit`: `GateBase` with every lamp glowing amber. `GateView` clips it to the locked chevrons' outlines.
  Lamps cast no bounce light in any layer, so lighting one changes nothing around it.

To change the look, edit `community.blend` (keep the `Outer`, `Chevrons` and `GlyphRing` collections and the
`ChevronMetal` / `ChevronLit` materials, which the render script relies on) and re-render:

```bash
rm art/gate/community.blend                       # rebuild the scene from the model (discards hand edits)
scripts/render_gate.sh                            # 2048 px, 256 samples
scripts/render_gate.sh --resolution 1024 --samples 32   # quick draft
```

`GateRenderAlignmentTests` checks that the lit layer only changes pixels inside the chevron outlines, that every
chevron lights, that the glyph ring is centred (so it doesn't wobble when it turns) and that the base is transparent
where the event horizon and the glyph ring show through.

Our earlier gate, rebuilt from a line drawing, is still in the repository: `scripts/gate/build_gate_svg.py`
(`art/gate/gate-layout.svg`, which also wrote `GateArtwork+Paths.swift`) and `art/gate/gate.blend`
(`scripts/blender/build_gate_scene.py`, whose lights the iris scene still borrows).

During an incoming dial, `GateViewModel` turns the ring to each glyph of the gate's address (alternating direction,
`WormholeConfig.chevronSpin`), engages the top chevron, then lights the next one: 1–3 down the right, 4–6 up the
left, 7 on top. The bottom two stay dark. With Reduce Motion the ring jumps instead of turning.

## Effects

Around the renders, `DialHomeDeviceView` adds what a photo can't: a contact shadow, a bloom over lit keys and the
dome, keys that sink while pressed and a dome that breathes while it waits. `DHDScreen` puts it all on a dim stage lit
from the upper left; on a device, the light and shadow drift a few points with the tilt (`DeviceTilt`). Reduce Motion
turns off the tilt, the breathing and the lock-in spring.

### The wormhole

The open wormhole plays on the gate, not the DHD, and so does the iris (see [The iris render](#the-iris-render)).

- The kawoosh (`KawooshView`): the unstable vortex, rendered in Blender and played as a video with alpha over the gate
  (`Kawoosh.mov`). A plume of water seen head-on bursts out toward the viewer into a churning, swirling column,
  overshoots and is drawn back in, shrinking to the centre (`Kawoosh.duration`, 1.7 s). A blue-white flash and a ring
  of light (`WormholeEffect`) bloom over the gate as it starts. See [The kawoosh render](#the-kawoosh-render).

The rest is drawn by Metal shaders in `DHD/Effects/Wormhole.metal`, used as SwiftUI colour effects:

- `eventHorizon` (`EventHorizonView`): the standing pool, as in the show: steel-blue light, brightest at the centre,
  its surface a choppy sea seen from above (two layers of warped noise drifting different ways) glinting where the
  crests catch the light. The glints are dense and bright at the centre, and fewer, dimmer and stretched along the
  rim toward the edge, as if the pool bulged slightly toward the viewer. No rings: it moves like open water. The
  water is whipped up as the pool forms (`Kawoosh.surge`).
- `gateLight` (`GateLightView`): the pool's light on the gate, a blue glow and soft reflections on the stone around the
  lip, masked to the gate's layers. It brightens while the pool surges. Behind the gate, a soft blue glow lights the
  room.

### The iris render

The iris is the "Stargate Iris Model" by erickjohnp (https://erickjohnp.gumroad.com/l/NunMw), a Blender 2.93 file,
rendered in our gate scene. Its licence allows using it in apps and games but not sharing the file, so neither the
model nor the scene built from it is in git (`.gitignore`): to re-render, buy or download it from that page and put
`SG_Iris_Finishn.blend` in `art/iris/source/`. Only the renders, made under that licence, are in the app; the MIT
licence of this repository doesn't cover them.

The model is a working mechanism: twenty blades, each hinged on a ring and swung by one control (`Iris_Control`),
from open (its limit, -1.05 rad) to sealed (0). Open, the blades clear exactly the ring; sealed, they cover all of it.
`build_iris_scene.py` copies the rig in as authored, turned to face the camera and scaled so the ring is the gate's
lip (`GateArtwork.innerRadius`), so the mechanism past it hides behind the gate as in the show. The blades get the
gate's cast steel in place of the model's own mirror-polished metal (which turns white under the gate's lights),
evened out to one light tone (`EVEN`, `STEEL`) and mapped in the scene's coordinates rather than the model's.
`render_iris.py` swings the control for each frame of one close, eased in and out; the close video is those frames
evenly sampled, the open video the same frames backwards.

| What | Where |
|---|---|
| Model (not in git) | `art/iris/source/SG_Iris_Finishn.blend` |
| Scene: the rig, steel, the gate's lights, camera framing the lip (not in git) | `art/iris/iris.blend` (`scripts/blender/build_iris_scene.py`) |
| Videos: HEVC with alpha, 1024 px, 60 fps | `DHD/Resources/IrisClose.mov` (3.38 s), `IrisOpen.mov` (3.57 s) |
| Sealed still (also for Reduce Motion) | `IrisClosed` in the asset catalog |
| Playback inside the lip | `IrisView` |

The first time in a launch that a video with alpha plays, iOS sets up its decoder and the video drops frames; the
pool's shaders stall the kawoosh the first time they're compiled. Later plays are smooth. So when the gate screen first
appears, `GateWarmUp` plays the iris videos once, muted, and draws both shaders, out of sight. The kawoosh's player lives
as long as the gate, loaded and paused on its first frame (`KawooshView`): one made for each kawoosh took a few hundred
milliseconds to start, so the plume came in after its sound.

All three come from `scripts/render_iris.sh` (about 30 min). It closes over 3.38 s and opens in 3.57 s, as long as
the iris sounds play (`Iris.closeDuration`, `Iris.openDuration`); `IrisTests` checks the videos are in the app with
their alpha and that the videos and sounds last that long. At rest `IrisView` shows a plain image (or nothing); the
video player is only on screen while the blades move.

### The kawoosh render

The plume is a dense disc mesh shaped as a dome; keyframed scale stretches it out toward the camera into a column that
overshoots and is drawn back in, shrinking to the centre, while a Displace modifier churns its surface with moving
noise and a twist swirls it. Its material is emissive water: streaks of light and deep blue, white where it's nearest
the camera, glossy highlights, fading where it meets the gate's plane and as it's drawn back. The camera frames a
square `Kawoosh.reach` lip radii from the centre, which the app sizes the video to, over 1.7 s at 60 fps.

| What | Where |
|---|---|
| Scene: plume, material, light, camera | `art/kawoosh/kawoosh.blend` (`scripts/blender/build_kawoosh_scene.py`) |
| Video: HEVC with alpha, 1024 px | `DHD/Resources/Kawoosh.mov` (`scripts/render_kawoosh.sh`, about 2 min) |

To change the look, edit `kawoosh.blend` and re-run `scripts/render_kawoosh.sh`; to rebuild the scene from the script,
delete the `.blend` first. `KawooshVideoTests` checks the video is in the app with its alpha and lasts
`Kawoosh.duration`.

When the wormhole shuts down, the pool collapses into its centre under a flash. With the iris closed there's no light
from the pool. Reduce Motion drops the kawoosh and holds the pool and its light still; the flash
stays, short and still, and the closed iris fades in and out instead of spiralling.

Don't scale a shader-drawn view (`scaleEffect`, a `.scale` transition): SwiftUI shades it in the wrong coordinates
while it animates, so the pool turns into a flat disc. The collapse is a shrinking mask for that reason.
`KawooshTests` checks the timing and that both shaders are in the app's Metal library (SwiftUI draws nothing for a
missing one).
