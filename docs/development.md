# Development

How the app is put together: tests, logging, source layout, sounds and haptics, and data storage.
For setup, see the [README](../README.md); for artwork, [Artwork](artwork.md); for releases, [Deployment](deployment.md).

## Testing

In Xcode press ⌘U, or from the command line:

```bash
scripts/test.sh
```

`scripts/test.sh` regenerates the project and runs `xcodebuild test` on a simulator picked by UDID: an iPhone on the
newest iOS runtime, or the one named in `SIMULATOR` (name or UDID). Extra arguments go to `xcodebuild`.

- `DHDTests`: unit tests (logic, storage, migration, artwork, `DHDViewModel` with fakes).
- `DHDUITests`: end-to-end UI tests (dialing, save sheet and banner, contact picker, Cartouche lists, re-dial, delete,
  the Stargate, the mode switch). Each launch uses fresh scratch files via environment variables: `DHD_CARTOUCHE_FILE`
  (which also skips the AsyncStorage migration), `DHD_LOCAL_CARTOUCHE_FILE` and `DHD_GATE_FILE`. Tests can seed them
  before launch (`DHDUITestCase.launch(cartouche:localCartouche:gate:mode:)`). `DHD_MODE` (`dhd` or `stargate`) sets the
  mode the app starts in; tests start in DHD mode unless they pass `mode: nil` to keep the last one.
  `DHD_DISABLE_NEARBY=1` turns off MultipeerConnectivity and voice and makes the microphone count as denied without a
  prompt, so UI tests never advertise, browse or show permission alerts. `DHD_MUTE_SOUNDS=1` mutes the app's sound
  effects, so a test run plays nothing through the Mac's speakers. Only the UI tests set it; the app itself never does.
- Wormholes between two phones can't run in UI tests. Check them by hand on two simulators (iOS 27;
  MultipeerConnectivity works between simulators on one Mac, voice doesn't carry real audio) or, for voice, on two
  iPhones: switch one to Stargate mode, dial its address on the other (the address is in the gate's `gate.json`, or on
  screen). Contact tests use the simulator's built-in sample contacts (Anna Haro, Kate Bell) and are skipped if they're
  missing.

Run only one suite with `scripts/test.sh -only-testing:DHDTests` or `-only-testing:DHDUITests`.

## Logs

Logging uses `os.Logger` with subsystem `com.cowbellerina.mobile-dhd`. Run from Xcode to see logs in the debug
console. Otherwise use Console.app (filter by subsystem), or for the booted simulator:

```bash
xcrun simctl spawn booted log stream --info --predicate 'subsystem == "com.cowbellerina.mobile-dhd"'
```

## Project layout

| Path | Contents |
|---|---|
| `DHD/App` | App entry point, DHD / Stargate mode (`AppMode`) and the root layout |
| `DHD/Screens` | DHD screen |
| `DHD/Cartouche` | Cartouche tab: phone and local saved address lists and their view models |
| `DHD/Views` | Reusable views (`DialHomeDeviceView`, `ChevronDisplayView`, `StageBackground`, dial prompts) |
| `DHD/Effects` | Wormhole shaders (event horizon, gate light) and flash, device tilt |
| `DHD/Artwork` | SVG path parser, DHD, chevron and gate artwork and their path data |
| `art/dhd`, `art/gate`, `art/kawoosh`, `art/iris` | Blender sources of the rendered DHD, gate, kawoosh and iris (layout SVG, `.blend`; the iris model isn't in git) |
| `scripts` | Blender scene and render scripts; `scripts/gate` generates the gate's layout and geometry |
| `DHD/Models` | `Glyph`, `CartoucheEntry` |
| `DHD/Dialing` | Sequence validation, dialing session, dialing service, `DHDViewModel`, sounds and haptics |
| `DHD/Storage` | Cartouche and Local Cartouche JSON storage, migration from the Expo app's AsyncStorage |
| `DHD/Contacts` | System contact picker, contact name / phone helpers |
| `DHD/Gate` | Stargate mode: gate view model, settings, rendered gate with its spinning glyph ring, event horizon, iris, DHD address picker |
| `DHD/Wormhole` | Device-to-device wormholes: fingerprints, wire format, `WormholeSession` and its seams (`WormholeLink`, `VoiceChannel`, `GateHost`, `GateDialer`) |
| `DHD/Wormhole/Multipeer` | MultipeerConnectivity link, gate host and dialer |
| `DHD/Wormhole/Voice` | Live voice: AAC-ELD codec, jitter buffer, `AVAudioEngine` capture and playback |
| `DHD/Support` | Logging |
| `DHD/Resources` | Asset catalog, sounds |
| `DHD/Theme` | Spacing and timings (colours are named colours in the asset catalog) |
| `DHDTests` | XCTest unit tests |
| `DHDUITests` | XCUITest UI tests |

## Sounds and haptics

`DHD/Resources/Sounds` holds the sound effects, played with `AVAudioPlayer` in the `.ambient` audio session: they
mix with other audio and respect the silent switch. `DHDSound` lists them:

| File | Plays when | Source (`sound/stargate/…` in CAP) |
|---|---|---|
| `SG-1-Glyph-Hit-1.wav` | a DHD key is pressed | `dhd/sg1/press.mp3` |
| `Kawoosh-1.wav` | a wormhole forms | `sg1/open.mp3` |
| `SG-1-Dial-Abort.wav` | a dial fails, or the gate turns one away | `sg1/fail.mp3` |
| `Gate-Chevron-Lock.wav` | a chevron locks on the gate for an incoming dial | `sg1/chevron_incoming.mp3` |
| `Wormhole-Shutdown.wav` | a wormhole shuts down, on both phones | `gate_close.mp3` |
| `Iris-Close.wav` | the gate's iris closes | `iris/close.mp3` |
| `Iris-Open.wav` | the gate's iris opens | `iris/open.mp3` |

They come from the [Stargate Carter Addon Pack](https://github.com/RafaelDeJongh/cap_resources) (CAP) for Garry's
Mod, whose sounds were recorded from the series; Stargate and its sounds belong to MGM. The same files were already on
Garry's Mod servers in 2011. `scripts/import_sounds.sh` fetches them at a pinned commit, trims the silence off both ends
and converts them to 16-bit WAV; re-run it after changing a source. The iris renders last as long as the iris sounds
(see [Artwork](artwork.md)), so after changing those, update `Iris`'s durations and re-render the iris.

While a wormhole's voice is on, `LiveVoiceChannel` switches the session to `.playAndRecord` / `.voiceChat` (echo
cancellation, loudspeaker unless headphones are connected) and back to `.ambient` when it closes. The voice starts
once the kawoosh is over (`Kawoosh.effectDuration`), so only the iris sounds play during it. iOS keeps a separate
call volume for voice chat, so those follow the call volume rather than the media volume, like any voice app's
sounds; this is deliberate.

Haptics are `.sensoryFeedback` on `DHDScreen` and `GateScreen`, driven by view model state: a rigid tap per chevron, a
heavy one for the seventh, success when a wormhole forms, an error when the address is unknown or the gate refuses, and
a heavy impact when a wormhole shuts down.

## Wormholes

Phones find each other with MultipeerConnectivity (service type `dhd-gate`; Bluetooth or peer-to-peer Wi-Fi, encrypted
sessions, random peer names). A gate advertises a random nonce, a fingerprint (hash) of its address under that nonce,
and its status (available, busy, iris closed). A DHD hashes the dialed address the same way to find it, then proves it
knows the address with a second hash in its invitation. The address itself never goes over the air. Control messages
(hello, iris, shutdown) go reliably; voice goes as unreliable 32 ms AAC-ELD packets with sequence numbers, smoothed by a
jitter buffer. Only `MultipeerLink.sendAudio` decides how packets travel, so a reliable stream could replace it alone.

## Data storage and migration

Saved addresses live in `Library/Application Support/cartouche.json`, in the same JSON format the Expo app used. Saved
gates live in `local-cartouche.json` (id, name, address) and this phone's gate address and name in `gate.json`, in the
same folder.

On launch, if that file doesn't exist yet, `AsyncStorageMigration` imports the Expo app's data from
`Library/Application Support/com.cowbellerina.mobile-dhd/RCTAsyncLocalStorage_V1/` (key `@dhd_cartouche_v1`, either
inline in `manifest.json` or in a separate MD5-named file for values over 1024 characters). The legacy files are left
in place. The outcome is logged under the `storage` category.
