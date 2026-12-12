# Dial Home Device (iOS)

Dial a 7-glyph Stargate address to call the contact saved for it; unknown addresses can be saved to a contact in the
Cartouche. Or turn a second iPhone into a Stargate and dial it directly: the two phones open a wormhole and talk to each
other, walkie-talkie style, without the internet.

| DHD | Stargate | Cartouche |
|:---:|:---:|:---:|
| <a href="./docs/screenshots/dhd.png"><img src="./docs/screenshots/dhd.png" width="200" alt="The DHD with Abydos dialed and a wormhole open to it: lit keys, the glowing dome and the call bar"></a> | <a href="./docs/screenshots/stargate.png"><img src="./docs/screenshots/stargate.png" width="200" alt="A second phone as the Stargate, its chevrons locked and the event horizon open"></a> | <a href="./docs/screenshots/cartouche.png"><img src="./docs/screenshots/cartouche.png" width="200" alt="The Cartouche: saved addresses with their glyphs"></a> |

## Usage

- **Dial:** tap glyphs on the DHD. Each one lights up and appears in the chevron row at the top. ✕ clears the
  sequence.
- **Engage:** after seven glyphs, tap the red dome. If the address is saved, the phone app is opened to call that
  contact (iOS asks for confirmation) and the DHD resets.
- **Save:** for an unknown address, a sheet shows the address; choose *Save to Contact…* and pick a contact. If the
  contact has several numbers, pick one. A banner confirms the save. *Discard* clears the address; swiping the sheet
  away keeps it, and tapping the dome again brings the sheet back. Contacts are picked with the system picker, so the
  app needs no Contacts permission.
- **Cartouche:** the DHD's second tab lists saved addresses (*Contacts*; saved gates are under *Gates*), searchable by
  name, phone number or glyph name. Swipe right and tap *Dial* (or long-press and choose *Dial*) to re-dial one: the app
  switches to the DHD and dials its glyphs one per second; then tap the dome. ✕ stops a re-dial. Swipe left and tap
  *Delete*, or long-press and choose *Delete*, to remove an address.
- **Stargate:** the round button in the top-left corner of the DHD switches the phone to Stargate mode: the gate
  screen on its own, without tabs. The same button switches back, and the app reopens in the last mode used. From top
  to bottom, the gate screen shows:
  - the gate's 7-glyph address (random at first), where the DHD shows its chevrons. The pencil after it opens a DHD to
    dial a new address; press the dome to save it, or *Cancel* to keep the old one.
  - the gate. While it waits, its name and status sit inside the ring: tap the name to name or rename the gate (DHDs
    that dial it see the name); ⓘ explains how dialing works. Once a dial arrives they give way to the gate.
  - *Close Iris*, under the gate.

  The gate can be dialed while this screen is showing and the app is in the foreground. The microphone is asked for
  when the first wormhole opens.
- **Wormholes:** on another iPhone nearby, dial the gate's address and tap the dome. If a gate with that address is in
  range (roughly a house or a backyard), the DHD shows *Dialing…* while the gate's chevrons lock, then the wormhole
  opens and both phones talk over the loudspeaker, both ways at once. Either side can mute itself. Only the DHD shuts
  the wormhole down: tap *End* in the wormhole bar, or the dome again. Leaving the screen or the app (switching modes
  asks first), or moving out of range, also collapses it. If no gate answers, the DHD falls back to the phone Cartouche
  as usual. Phones find each other over Bluetooth or peer-to-peer Wi-Fi; nothing goes through the internet, and nearby
  phones never see the gate's address.
- **Iris and busy gates:** *Close Iris* is the gate's "do not disturb": it turns dials away (the DHD sees
  *Iris Closed*), and in an open wormhole it pauses sound both ways without ending it. Mute, by contrast, only stops
  your own microphone. The iris stays closed across launches until it's opened. A gate with a wormhole open is busy to
  other DHDs.
- **Local Cartouche:** when a wormhole to a new gate closes, the DHD offers to save its address with a name. The
  Cartouche tab's *Gates* list holds saved gates, with the same dial and delete actions as the *Contacts* list.
- **VoiceOver:** each glyph key and the dome are separate buttons; chevrons read out the dialed glyph names.

## Trying Stargate mode

[![A call from an iPhone (DHD) to an iPad (Stargate), step by step: switching to Stargate mode, setting the gate's address, dialing it, the wormhole, hanging up and the iris](./docs/videos/stargate-mode.png)](./docs/videos/stargate-mode.mp4)

The video walks through a call between two devices: put one in Stargate mode and set its address, then dial that
address on the other. The written steps are in the [App Review notes](docs/app-store.md#app-review-notes). Two
simulators on one Mac can open a wormhole to each other too, as in the video, but voice only carries between real
devices.

## Getting started

Requirements:

- Xcode 27+ (App Store uploads require a recent Xcode), with its Metal Toolchain for the wormhole shaders:
  `xcodebuild -downloadComponent MetalToolchain`
- iOS 17.0+ deployment target
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

The `.xcodeproj` is generated from `project.yml` and not committed. The signing team is read from the gitignored
`Config/Signing.local.xcconfig`; the simulator builds and tests without it.

```bash
git clone https://github.com/cowbellerina/mobile-dhd.git
cd mobile-dhd
cp Config/Signing.local.xcconfig.example Config/Signing.local.xcconfig   # then set your DEVELOPMENT_TEAM
xcodegen generate
open DHD.xcodeproj
```

Re-run `xcodegen generate` after adding, removing or moving files.

Select the `DHD` scheme and a simulator, then press ⌘R to run or ⌘U to test. From the command line:

```bash
scripts/test.sh                          # an iPhone on the newest iOS runtime
SIMULATOR="iPhone 17" scripts/test.sh    # or a simulator by name or UDID
```

## Documentation

- [Development](docs/development.md): tests, logging, project layout, sounds and haptics, data storage and the
  migration from the Expo app
- [Artwork](docs/artwork.md): DHD, chevron and gate geometry, Blender renders, app icon, colours and effects
- [Deployment](docs/deployment.md): signing, build numbers, privacy and release steps

## History

This is a native SwiftUI rewrite of the original Expo app, whose last version is tagged
[`v1.1.0`](https://github.com/cowbellerina/mobile-dhd/tree/v1.1.0).

## Privacy policy

See [PRIVACY.md](PRIVACY.md).

## License

MIT, except:

- the iris renders (`DHD/Resources/IrisClose.mov`, `IrisOpen.mov` and the `IrisClosed` image), made from the
  "Stargate Iris Model" by erickjohnp (https://erickjohnp.gumroad.com/l/NunMw) under its own licence; see
  [docs/artwork.md](docs/artwork.md#the-iris-render);
- the gate renders (the `GateBase`, `GateGlyphRing` and `GateChevronsLit` images), made from the "Stargate" model by
  erickjohnp (https://erickjohnp.gumroad.com/l/lsrWym) under its own licence; see
  [docs/artwork.md](docs/artwork.md#rendered-gate);
- the sound effects (`DHD/Resources/Sounds`), recordings from the series by way of the
  [Stargate Carter Addon Pack](https://github.com/RafaelDeJongh/cap_resources); see
  [docs/development.md](docs/development.md#sounds-and-haptics).

Stargate and all related marks, logos, and concepts are trademarks of **Amazon MGM Studios**. This application is not
affiliated with, endorsed by, or sponsored by Amazon MGM Studios.
