# Deployment

Unlike the Expo app there are **no over-the-air updates**: every change, including UI-only fixes, goes through a
build, upload and App Store review.

---

## One-time setup

### Done

These are already set up in `project.yml` (September 2026):

- **Toolchain:** Xcode 27 on macOS 27. The Xcode 15 project-format workaround is removed. When Apple raises the
  minimum SDK (see [Upcoming requirements](https://developer.apple.com/news/upcoming-requirements/)), update Xcode
  and re-run the tests.
- **Signing:** automatic signing via `Config/Signing.xcconfig`. The Team ID is not committed: set `DEVELOPMENT_TEAM`
  in the gitignored `Config/Signing.local.xcconfig` (copy the `.example` next to it). Xcode creates the distribution certificate and
  App Store profile the first time you archive; sign in to your Apple ID in Xcode → *Settings* → *Accounts* first.
- **Distribution certificate:** use a local *Apple Distribution* certificate (Xcode → *Settings* → *Accounts* →
  *Manage Certificates…* → *+*), not the cloud-managed one Xcode creates by default. With the cloud-managed
  certificate, Xcode's export encodes the "å" in the certificate name differently from the certificate itself, and
  App Store Connect rejects the upload as *Invalid Signature* (ITMS-90035). `ExportOptions.plist` below selects the
  local certificate.
- **Build number:** bumped by hand in `project.yml` (see *Release* below). The Expo app's builds went up to 5;
  2.0.0, the first native release, was build 6, and 2.1.0 (Stargate mode) is build 7.

### Privacy

The app picks contacts with the system contact picker, which runs outside the app, so it doesn't ask for Contacts
permission. Stargate mode (2.1.0) asks for two permissions: **Local Network**, to find nearby phones, and the
**Microphone**, for talking through a wormhole. Voice goes straight to the other phone and nowhere else; no data
reaches you or any server.

Whenever [`PRIVACY.md`](../PRIVACY.md) changes:

1. Set its *Last updated* date. The policy is served from `main` (App Store Connect → *App Information* → *Privacy
   Policy URL*: `https://github.com/cowbellerina/mobile-dhd/blob/main/PRIVACY.md`), so merge it to `main` before
   submitting a build for review, external TestFlight included.
2. In App Store Connect → *App Privacy*, confirm the answers still hold. Data that only travels between users' own
   devices isn't collected, so *Data Not Collected* remains correct.

---

## Verify before every release

### Automated tests

```bash
scripts/test.sh
```

All unit and UI tests must pass. Contact UI tests are skipped if the simulator's sample contacts are missing.

### Upgrade from the Expo app

Done for 2.0.0, the first native release: existing users' Cartouche carried over from the Expo app. The migration
still runs for anyone updating straight from 1.x, so keep `AsyncStorageMigrationTests` passing; there's no need to
repeat the TestFlight upgrade test unless the migration changes. (The steps are in this file's history, at `v2.0.0`.)

### Manual checks on a device

The simulator can't cover these:

- [ ] Glyph, kawoosh and abort sounds play, and are muted by the silent switch
- [ ] Haptics on glyph taps, successful dial, redial and delete
- [ ] Dialing a saved address opens the call prompt with the right number
- [ ] Saving an address with the contact picker, including a contact with several numbers
- [ ] VoiceOver: glyph keys, dome, chevrons and Cartouche rows are announced and usable
- [ ] iPad: layout in portrait

Stargate mode needs two devices, one in Stargate mode and one dialing its address from the DHD:

- [ ] First use asks for Local Network (both) and the Microphone (when the first wormhole opens)
- [ ] The gate's chevrons lock with their sounds, the kawoosh plays on both, then both talk over the loudspeaker
- [ ] Mute stops only your own microphone; *End* or the dome on the DHD shuts the wormhole down on both
- [ ] Closing the iris during a call pauses sound both ways; dialing a closed iris locks the chevrons, then the DHD
      shows *Iris Closed*
- [ ] A third device dialing a gate in a call gets *Gate Busy*
- [ ] With the microphone denied, the wormhole still opens and you can listen
- [ ] After a wormhole to a new gate closes, the DHD offers to save it to the *Gates* list

---

## Release

### 1. Bump the version

In `project.yml`:

- `MARKETING_VERSION`: the user-facing version (e.g. `2.0.0` → `2.1.0`). The first native release is `2.0.0`, a
  major bump from the Expo app's `1.1.0` for the rewrite.
- `CURRENT_PROJECT_VERSION`: the build number, which must increase with **every** upload (including re-uploads of
  the same version).

Then regenerate the project:

```bash
xcodegen generate
```

### 2. Archive and upload

**In Xcode:** select the *Any iOS Device (arm64)* destination → *Product* → *Archive*. When the Organizer opens,
select the archive → *Distribute App* → *App Store Connect* → *Distribute*. If the upload fails with *Invalid
Signature*, use the command line below, which picks the local distribution certificate.

**Or from the command line:**

```bash
xcodebuild archive -project DHD.xcodeproj -scheme DHD -configuration Release -destination 'generic/platform=iOS' -archivePath build/DHD.xcarchive -allowProvisioningUpdates
```

```bash
xcodebuild -exportArchive -archivePath build/DHD.xcarchive -exportOptionsPlist ExportOptions.plist -exportPath build/export -allowProvisioningUpdates
```

`ExportOptions.plist` (not committed; create it once in the repo root):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>destination</key>
    <string>upload</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>signingCertificate</key>
    <string>Apple Distribution</string>
</dict>
</plist>
```

Uploading from the command line uses the Apple ID signed in to Xcode (*Settings* → *Accounts*).

### 3. TestFlight

Wait for App Store Connect to finish processing the build (you'll get an email), then install it from TestFlight and
run the manual checks above.

### 4. App Store Connect

1. Go to [appstoreconnect.apple.com](https://appstoreconnect.apple.com) and open *DHD*.
2. Create a new version matching `MARKETING_VERSION`.
3. Replace the screenshots if the app's look changed. App Store Connect needs one iPhone set and, because the app
   also runs on iPad, one iPad set (13", *iPad Pro 13-inch*: 2064 × 2752); it scales those down for smaller devices.
   Each slot takes only its own sizes: 1320 × 2868 for 6.9" (*iPhone 18 Pro Max*), 1206 × 2622 for 6.3" (*iPhone 18
   Pro*). Use PNGs without transparency. Take them in the simulator with sample data
   (copy `cartouche.json`, `local-cartouche.json` and `gate.json` into the app's *Library/Application Support*, from
   `xcrun simctl get_app_container booted com.cowbellerina.mobile-dhd data`). The iPhone set walks through saving
   an address to a contact (dial a new address, *Save to Contact…*, the "added to Cartouche" banner, the Cartouche),
   then a wormhole from the DHD and from the gate. Add contacts to pick with `xcrun simctl addmedia booted
   contacts.vcf`. Two simulators on one Mac can open a wormhole to each other: put one in Stargate mode and dial its
   address from the other. Set a clean status bar first:
   `xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100`, then save each
   screen with `xcrun simctl io booted screenshot <file>.png`. The 2.1.0 set is kept outside git, in
   `build/app-store-screenshots/` (`iphone-6.3-v2/` and `ipad-13/` hold the upload-ready copies).
4. Fill in **What's New**, and update the promotional text, description and keywords if the features changed. All
   of them are in [app-store.md](app-store.md).
5. Under *App Review Information*, paste the step-by-step notes from
   [app-store.md](app-store.md#app-review-notes): the reviewer needs them to set up a call between two devices. Attach
   the screen recording named there too.
6. Attach the build.
7. Optionally choose **Phased Release** under *Version Release*: the update then reaches users over 7 days, and you
   can pause it if problems are reported.
8. Click **Submit for Review**.

---

## After the first native release

- The Expo app's EAS project is no longer used for iOS builds. Don't publish `eas update` to the production branch:
  users still on the Expo version would get it, which may be confusing but is harmless.
- The Expo source stays in this repository's history, tagged `v1.1.0`.
