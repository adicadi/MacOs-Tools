# Monitor Volume

A menu bar app that gives a monitor's speakers a working volume control on the Mac. macOS has none for HDMI and DisplayPort sound, so the volume keys do nothing there.

## Build and run

    ./build.sh
    open "build/Monitor Volume.app"

Needs macOS 26 or later and the Xcode Command Line Tools. The app asks for one permission, **System Audio Recording**, to pass the sound through itself. Nothing is recorded or saved.

The keyboard's volume keys work, including Fn combinations that send the same signals. Control-Option-Up, Control-Option-Down and Control-Option-M do the same, and Command works in place of Option for keyboards with the two swapped.

None of this needs a permission. Catching volume keys directly needs Accessibility, which on macOS 27 gives an app access to all data on the Mac. Instead, while the app controls the volume, it has macOS turn the volume keys into F18, F19 and F20 (`UserKeyMapping`) and registers those as shortcuts. For other outputs, and after quitting, the keys are normal again. After a crash they stay remapped until the app is opened again or the Mac restarts.

The app is signed without a certificate, so macOS asks again after every rebuild. If the permission looks on but doesn't work, remove the app from that list in System Settings and add it again.

## How it works

A Core Audio process tap captures what other apps send to the monitor and mutes the original. A private aggregate device plays it back on the same monitor at the chosen level. Outputs with their own volume control are never tapped; the slider changes their normal volume.

- Audio runs only while another app plays, plus 8 seconds, because running audio stops the Mac from sleeping.
- When the app quits or crashes, sound returns to the monitor's full level.
- Without permission macOS delivers silence, so nothing is muted until permission is confirmed. That check uses a private system call (`TCCAccessPreflight`).
- Two copies would capture each other, so a second one exits.

## Checks

`build.sh` runs the tests. To measure the delay, quit the app, play something, then run:

    open -n "build/Monitor Volume.app" --args --check /tmp/report.txt

On 2026-12-31 a Philips BDM4350 over HDMI measured 28 ms, with no missed buffers in 8 seconds. `--snapshot <folder>` draws the panel to PNG files.
