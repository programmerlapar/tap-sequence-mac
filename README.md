# Tap Sequence for Mac

A native macOS controller for sending configured tap and swipe actions into a manually aligned area of the visible iPhone Mirroring screen.

## Build and run

```sh
swift test
./scripts/build-app.sh
```

The app bundle is signed with a stable Apple Development or Developer ID Application identity so macOS Accessibility permission remains associated with the app across rebuilds. Set `TAP_SEQUENCE_SIGNING_IDENTITY` to select a specific installed signing identity when multiple are available. When upgrading from the earlier ad-hoc-signed build, remove its stale Accessibility entry and enable this signed app once.

The app requires macOS 15+, an Apple-silicon or T2 Mac, and an iPhone connected through Apple's iPhone Mirroring app. Keep the iPhone Mirroring window visible while the controller runs.

Playback delivery defaults to **Foreground**, which activates iPhone Mirroring and moves the visible cursor. **Background · Experimental** routes events to Mirroring's process without activating it; Mirroring may ignore background events, and cursor behavior must be verified on-device. Switch back to Foreground if the test tap does not arrive.

To send mouse events, choose **Allow Access** and enable Tap Sequence under **System Settings → Privacy & Security → Accessibility**. You can align the screen and arrange actions before granting this permission; testing and playback require it. The app does not request Screen & System Audio Recording and cannot detect Mirroring's window bounds. Align the calibration frame carefully over the mirrored phone; keep other Mac windows clear of action points and recalibrate if Mirroring moves or resizes.

Align the calibration outline with the mirrored iPhone display, then choose **Use Frame**. Existing actions start in **Group 1** with one pass. Add tap or swipe actions. Drag each numbered start marker over the phone screen; swipe actions also show a draggable B destination and a line from A to B. Each action’s **More options** menu can move it up or down within its group and nudge its start point—and swipe destination—by 1% of the frame in each direction. These native menu controls are keyboard-accessible; dragging remains available. Use **Select** to choose multiple actions; timing edits apply to the selected actions, while **New Group** moves them together into the next group. Selection controls stay pinned to the bottom of the main window and also appear in the floating dock, so you can manage selections without scrolling to the list header or opening the controller. Each group can be enabled or disabled and has its own repeat count; playback completes that many passes before advancing to the next enabled group. The full grouped sequence continues looping until stopped. Edit the delay directly in each action-list row; swipe rows also have an editable 50–5,000 ms duration. Tap marker size (32–96 pt) remains adjustable in the dock. Press **Play** to run the sequence. Play requests click permission if needed and shows recovery instructions in the dock; action positions and timing stay saved. The setup status confirms only that iPhone Mirroring is open and the frame is saved; it cannot verify that an iPhone is connected. Confirm the phone is connected in Mirroring before testing or playback. **Phone** makes the marker overlay click-through so you can use iPhone Mirroring directly; **Edit** restores marker dragging. Move the dock if it covers a phone area you need to reach. **Stop** cancels playback immediately and releases an in-progress swipe. **Exit** hides the overlay and stops playback without deleting actions. Action positions and timing are saved locally on the Mac. Keep Mirroring stationary during a run; foreground delivery also requires it to remain in front.

An earlier Expo / React Native practice prototype is maintained separately; it is not part of or a dependency of this native macOS app. Native iOS apps cannot display a controller over other apps or inject cross-app taps; on iOS, Apple's AssistiveTouch can replay a user-recorded gesture manually, but this Mac app does not automate or configure AssistiveTouch.
