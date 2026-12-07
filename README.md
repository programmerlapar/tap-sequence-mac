# Tap Sequence

[![macOS CI](https://github.com/programmerlapar/tap-sequence-mac/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/programmerlapar/tap-sequence-mac/actions/workflows/ci.yml)

**Build and run timed tap and swipe sequences on an iPhone from a floating Mac controller.**

Tap Sequence is a Mac autoclicker for Apple's iPhone Mirroring. Create timed tap and swipe sequences for mirrored games and apps, then control playback from a floating Mac dock.

*Screenshots use sample actions. They do not verify an iPhone connection or calibration alignment.*

<p align="center">
  <img src="docs/screenshots/main-window.png" alt="Tap Sequence main window with a sample sequence of tap and swipe actions" width="800">
</p>

<p align="center">
  <img src="docs/screenshots/floating-controller.png" alt="Floating controller with Phone, Play, Exit, target delay, and marker controls" width="320">
</p>

## Highlights

- Arrange draggable tap targets and swipe start/end points over a manually aligned iPhone display.
- Set per-action delays, swipe duration, action order, groups, and repeat counts.
- Edit targets in the main window or floating controller; stop playback immediately without losing the saved sequence.
- Keep target positions and timing locally on the Mac. Tap Sequence does not capture or upload mirrored-screen content and does not request Screen Recording permission.

## Requirements

- macOS 15 or later on an Apple-silicon or T2 Mac.
- An iPhone supported by Apple's iPhone Mirroring, connected and visible in the Mirroring app. Apple's feature has additional device, account, network, and regional requirements.
- Xcode / Swift 6 to build from source.
- An installed **Apple Development** or **Developer ID Application** signing identity to build and launch the app with the provided script.

## Build and run

There is not a prebuilt app download yet. Build the app locally with Xcode and a stable Apple Development or Developer ID Application signing identity. A stable signature lets macOS keep the app's Accessibility permission associated across rebuilds.

```sh
swift test
./scripts/build-app.sh
```

The script builds, signs, and opens `build/Tap Sequence.app`. It automatically uses the first installed Apple Development or Developer ID Application identity. To choose one explicitly:

```sh
TAP_SEQUENCE_SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" ./scripts/build-app.sh
```

If you do not have a suitable signing identity, `swift test` and `swift build` still work, but the app-bundle script exits with a message explaining the missing identity.

To create an Apple Development identity in Xcode, open **Xcode → Settings → Accounts**, sign in with your Apple Account, select your team, choose **Manage Certificates**, then add an **Apple Development** certificate. Confirm that macOS can find it with:

```sh
security find-identity -v -p codesigning
```

Local Apple Development signing is for building and testing on your Mac. A downloadable app release needs Developer ID signing and notarization; this repository does not currently publish one.

## First run

1. Open **iPhone Mirroring** and connect your iPhone.
2. Launch Tap Sequence and align its calibration frame over the visible iPhone display, then confirm the frame. Re-align if the Mirroring window moves or resizes.
3. Add tap or swipe actions and drag their markers onto the intended phone locations. A swipe has a start point **A** and destination **B**.
4. Choose **Play**. On first playback, macOS asks you to allow Tap Sequence under **System Settings → Privacy & Security → Accessibility**. Grant permission to send clicks; target editing does not need it.
5. Keep iPhone Mirroring visible and use **Stop** whenever you want to halt playback.

## How playback works

Tap Sequence posts mouse events into the user-aligned area of the iPhone Mirroring window. **Foreground** delivery is the reliable mode: Mirroring must remain frontmost, and the Mac cursor moves as actions run. **Background · Experimental** targets Mirroring's process without activating it; Mirroring may ignore those events, so test it with a safe action and switch back to Foreground if it does not work.

The calibration frame is positioned by the user. Tap Sequence does not inspect screen pixels or detect the phone display's bounds. Keep other Mac windows clear of action points and verify alignment before playback. The app can detect that Mirroring is open and a frame is saved, but cannot confirm that an iPhone is connected; check the connection in Mirroring yourself. Foreground delivery has been tested on the maintainer's Mac/iPhone gaming setup; behavior may vary by device, region, and mirrored app, so test a harmless action before relying on a sequence.

## More details

- Native sequence logic and tests: [`Sources/TapSequenceCore`](Sources/TapSequenceCore) and [`Tests`](Tests)
- App signing and bundle setup: [`scripts/build-app.sh`](scripts/build-app.sh)

This project controls iPhone Mirroring from macOS. A regular iOS app cannot draw controls over other apps or inject system-wide taps; iOS AssistiveTouch can replay a gesture recorded manually, but Tap Sequence does not configure or trigger it.

## Contributing

Bug reports and focused pull requests are welcome. Before opening a pull request, run:

```sh
swift test
swift build -c release
```

Please describe the macOS and iPhone Mirroring setup used to reproduce an issue, and avoid attaching private mirrored-screen content.

## License

Tap Sequence is licensed under the [MIT License](LICENSE). You may use, modify, and redistribute the project, including commercially, provided you retain the copyright and license notice. The license provides the software as-is, without warranty.
