# X500 Control

A native macOS menu bar app for the soundcore Motion X500 (model A3131). It is unofficial and is not affiliated with Anker.

## Build

Needs macOS 26 or later on Apple silicon, and the Xcode Command Line Tools.

    ./build.sh
    open "build/X500 Control.app"

`build.sh` runs the tests, then builds the app. On first launch, allow Bluetooth access.

## What works

| Feature | State |
|---|---|
| Battery, charging and firmware | Read from the speaker |
| Sound mode | Read and set on the speaker, and follows its spatial button |
| Light color | Read and set on the speaker |
| Equalizer and saved presets | Read and set on the speaker |
| Volume, playback state, output switching | Through macOS |
| Warning when the speaker drops to call-quality audio | Through macOS |

Each equalizer preset has its own light color. Applying a preset sets both, and picking a color while a preset is active saves it with that preset. Choosing a sound mode turns the equalizer off and folds its card; tapping a preset brings it back.

The interface uses native Liquid Glass, following [zakisheriff/Claude-Liquid-Glass-Skill](https://github.com/zakisheriff/Claude-Liquid-Glass-Skill). When Reduce Transparency is on in System Settings, custom glass becomes plain solid shapes. Controls also give trackpad haptics.

Firmware updates are deliberately left out.

The speaker photo is not included, so a fresh copy of the app shows a plain speaker symbol. To use your own photo, save a cutout with a transparent background as `Resources/speaker.png`, 620 by 680 pixels, and build again. If the light doesn't line up with the speaker, adjust `Photo.cover` in `SpeakerHero.swift`.

## Protocol notes

Confirmed on firmware 4.0.7, over the RFCOMM service `0cf12d31-fac3-4553-bd80-d6832e7b3131`.

- To the speaker: `08 ee 00 00 00`, command (2 bytes), total length (2 bytes, little-endian), body, then the sum of all previous bytes modulo 256.
- From the speaker: the same, starting `09 ff 00 00 01`. Changes are acknowledged with an empty body.
- Leave a gap between messages (the app uses 120 ms). The speaker ignores ones sent back to back.

| Command | Meaning |
|---|---|
| `01 01` | Read status: volume step at 0, battery (0-5) at 1, firmware at 7-11, serial at 12-27, spatial audio on at 28, preset at 33, equalizer bands at 34-60 |
| `01 03`, `01 04`, `01 09` | Battery, charging, volume |
| `02 8b` | Set preset: 1 and 2 are the spatial modes, 0 is without spatial audio |
| `02 8f` | Sent by the speaker when its spatial button changes the preset |
| `02 88` | Set equalizer: preset `fe` (custom), a 2-byte big-endian mask with one bit for each band, then 3 bytes for each band in the mask |
| `0e 0e`, `0e 0d` | Read and set the light color, as red, green, blue. A new color goes to whatever is on: the equalizer or the current sound mode, each of which has its own. Reading always returns the equalizer's color, so the app remembers the colors it set for the sound modes |

Each equalizer band is a gain followed by two filter bytes. A gain of 120 is 0 dB. The scale of 0.1 dB for each step matches other soundcore devices, but has not been measured here. The filter bytes are sent back unchanged. A wrong mask writes shifted values into the bands, so always send a full, valid set.

Not confirmed: which of presets 1 and 2 is Signature, the band frequencies in `Equalizer.swift` (they come from the Motion+ and are only labels), and the meaning of `0e 09` and the last 3 status bytes.

Packet framing was learned from [OpenSCQ30](https://github.com/Oppzippy/OpenSCQ30). No code from it or from the soundcore app is included.

## Diagnostics

    build/X500Control --check            # connect, print the speaker's status, exit
    build/X500Control --icon <file>      # draw the app icon to a PNG
