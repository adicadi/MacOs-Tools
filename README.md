# MacOs Tools

Small native apps for my Mac, all in one repo. Each one fixes a single thing macOS doesn't do, or doesn't do well. They are written in Swift and have no third-party Mac dependencies.

| Tool | What it does | Where it lives | Needs |
|---|---|---|---|
| [Monitor Volume](MonitorVolume) | Gives a monitor's speakers a working volume control, including the keyboard volume keys | Menu bar | macOS 26, Apple silicon |
| [X500 Control](X500Control) | Controls a soundcore Motion X500 speaker: equalizer, light, sound mode, battery | Menu bar | macOS 26, Apple silicon |
| [SmartTV](SmartTV) | Turns the Mac and an HDMI display into a smart TV, with an Android phone as the remote | Full screen on the TV | macOS 13, plus Android 8 for the remote |

## Monitor Volume

**The problem:** macOS has no volume control for sound sent over HDMI or DisplayPort, so the slider is greyed out and the volume keys do nothing.

**What you get:** a slider, mute and output switching in the menu bar, and volume keys that work. Control-Option-Up, Control-Option-Down and Control-Option-M work too.

**How it works:** the app captures the sound other apps send to the monitor, mutes the original, and plays it back on the same monitor at the level you chose. While it controls the monitor, macOS turns the volume keys into F18, F19 and F20, which the app listens for. That way it doesn't need the Accessibility permission. Outputs that already have a volume control are never captured.

**Permission:** System Audio Recording. Nothing is recorded or saved.

    cd MonitorVolume && ./build.sh && open "build/Monitor Volume.app"

[More about Monitor Volume](MonitorVolume/README.md)

## X500 Control

**The problem:** soundcore has no Mac app for the Motion X500.

**What you get:** battery, charging and firmware at a glance, sound modes, light color, and an equalizer with saved presets. Each preset keeps its own light color.

**How it works:** the app talks to the speaker over Bluetooth, using a protocol worked out from the speaker's own replies and a phone log. Volume and output switching go through macOS. It leaves firmware updates out on purpose.

**Permission:** Bluetooth.

    cd X500Control && ./build.sh && open "build/X500 Control.app"

[More about X500 Control, with the protocol notes](X500Control/README.md)

## SmartTV

**The problem:** a Mac connected to a TV still needs a keyboard and mouse.

**What you get:** a grid of streaming services that fills the TV when HDMI is plugged in and gives the desktop back when it is unplugged. The Android app works as a remote, with a d-pad, volume, trackpad, keyboard and voice search.

**How it works:** each service runs in its own web view, so logins are kept. The phone finds the Mac on the local network, pairs once with a PIN shown on the TV, then sends commands over a WebSocket. Nothing goes through a cloud server.

**Permission:** Accessibility, only for the remote's trackpad, its keyboard, and voice input outside YouTube.

Building the Mac app needs Xcode 16 or later; the remote needs the Android SDK.

    open SmartTV/MacApp/SmartTV.xcodeproj                  # then press Command-R
    cd SmartTV/AndroidRemote && ./gradlew assembleDebug    # the phone remote

[More about SmartTV](SmartTV/README.md) · [Architecture](SmartTV/docs/architecture.md) · [Remote protocol](SmartTV/docs/protocol.md)

## Building

Monitor Volume and X500 Control need only the Xcode Command Line Tools (`xcode-select --install`). Their `build.sh` runs the tests first, then puts the app in that tool's `build` folder.

The apps are signed without a certificate. After a rebuild, macOS can ask for a permission again. If a permission looks on but doesn't work, remove the app from that list in System Settings and add it again.

## Adding a tool

Every new Mac tool goes in this repo, in its own folder, with a row in the table above and a section like the ones here. [AGENTS.md](AGENTS.md) has the full conventions, written for AI coding tools and useful for people too.

## Before making this repo public

`X500Control/Resources/speaker.png` is cut out from Anker's product photo and is also in the git history. Replace it and remove it from the history first.
