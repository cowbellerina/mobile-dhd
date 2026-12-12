# App Store listing

The texts for the App Store product page, kept here so they're reviewed and versioned with the app. Paste them into
App Store Connect when preparing a release (see [deployment.md](deployment.md)). Limits are App Store Connect's.

Support URL: https://github.com/cowbellerina/mobile-dhd/issues

## Promotional text

Up to 170 characters. Can be changed at any time, without a new version.

> A speed-dialer inspired by the sci-fi series we all know and love. Map glyph sequences to your contacts and open the
> wormhole to make calls.

## Description

Up to 4,000 characters.

```text
Greetings, Tau'ri! This app simulates the Stargate and its Dial Home Device (DHD). Instead of establishing wormholes to distant planets, the DHD connects you to your contacts via the primitive Tau'ri communication network, also known as "phone calls". Turn a second iPhone or iPad into the Stargate, and you can open real wormholes too.

HOW IT WORKS

Dial a 7-glyph address on the DHD. Each glyph you tap locks a chevron, with sound effects and haptic feedback. Once all seven chevrons are locked, press the central activation dome to engage.

If the address matches a saved contact, the call connects. If the address is unknown, you can save it to a contact from your address book for future dialing.

STARGATE MODE

Turn a second iPhone or iPad into a Stargate. Dial its address from the DHD to open a wormhole, then talk through it like a walkie-talkie. The devices find each other over Bluetooth or Wi-Fi; nothing goes through the internet.

Want some peace and quiet? Close the iris and the gate turns dials away.

FEATURES

- Dial Home Device with concentric glyph rings and a central activation dome
- 7-chevron locking sequence with sound effects and haptic feedback
- Cartouche address book: manage your glyph-to-contact mappings
- Swipe to re-dial saved addresses with automated glyph entry, or to delete them
- Stargate mode: an animated gate with an event horizon, kawoosh and iris
- Voice through the wormhole between nearby devices, no internet needed
- Name your gate, and save the gates you've dialed
- Works on iPhone and iPad

Whether you're a fan of the Stargate franchise or just want a unique way to call your friends, the Dial Home Device brings a bit of sci-fi fun to your day.

Stargate and all related marks, logos, and concepts are trademarks of Amazon MGM Studios. This application is not affiliated with, endorsed by, or sponsored by Amazon MGM Studios.
```

## Keywords

Up to 100 characters, comma-separated. Words in the app name don't need repeating.

```text
stargate,dhd,dial home device,glyph,chevron,wormhole,speed dial,walkie talkie,intercom,sci-fi
```

## What's New

### 2.1.0

```text
Stargate mode: turn a second iPhone or iPad into a Stargate and dial it from the DHD. Establish a wormhole between the devices to talk to each other, without the internet. Close the iris to keep visitors out.
```

### 2.0.0

```text
Rebuilt from the ground up with improved graphics.
```

## Screenshots

Kept outside git, in `build/app-store-screenshots/`; see [deployment.md](deployment.md) for sizes and how they're
taken. The 2.1.0 iPhone set, in order: the two marketing images (`marketing/iphone-6.3/`), then `iphone-6.3-v2/`. The
iPad set: `marketing/ipad-13/`, then `ipad-13/`.

## App Review notes

For *App Review Information → Notes*. Calling between devices is the part a reviewer can't find alone. Attach
the screen recording of the same steps under *Attachment*: [videos/stargate-mode.mp4](videos/stargate-mode.mp4). The
full-quality cut, the raw recordings and `compose.py`, which cuts them together, are kept outside git in
`build/app-store-screenshots/review-video/`.

```text
Stargate mode needs two devices (any mix of iPhone and iPad) with the app installed. They connect directly over Bluetooth or peer-to-peer Wi-Fi: no internet, account or shared network is needed. Keep them within a few metres of each other with Bluetooth and Wi-Fi on.

1. Device B (the gate): open the app and tap the round arrows button at the top left to switch to Stargate mode. Allow Local Network access if asked.
2. Device B, set the gate's address: tap the pencil button at the top right. A DHD opens with the banner "Setting gate address". Tap any 7 glyphs, then tap the red dome in the centre to save. The 7 glyphs now shown at the top of the gate screen are its address. (The gate starts with a random address, which also works; picking your own just makes it easy to remember.) Keep the gate screen open in the foreground.
3. Device A (the DHD): open the app (it starts in DHD mode) and allow Local Network access if asked. Tap the same 7 glyphs on the DHD, in the same order, left to right. Then tap the red dome in the centre.
4. The DHD shows "Dialing..." while the gate's chevrons lock, then the wormhole opens on both devices. Allow the microphone on both when asked, and talk: it works like an intercom, both ways at once. Either side can mute.
5. End the call on Device A: tap the red hang-up button in the bar at the top, or tap the dome again.
6. Optional: on Device B, tap "Close Iris" under the gate and dial again from Device A. The DHD shows "Iris Closed" and no wormhole opens.

If the DHD shows "Unknown Address", the address didn't match a gate in range: check the glyphs on Device B, make sure its gate screen is open, and dial again.

Without a second device: dial any 7 glyphs and tap the dome. The DHD shows "Unknown Address"; choose "Save to Contact..." and pick a contact. Dialing that address again calls the contact through the Phone app (needs an iPhone that can make calls).
```
