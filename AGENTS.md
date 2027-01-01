# Instructions for AI coding tools

This repo holds all of the owner's small Mac tools. Read this before changing or adding anything, then read the README of the tool you are working on.

## The main rule

Every new Mac tool goes in this repo, in its own top-level folder. Don't create a separate repo or a folder elsewhere for it. Projects that aren't for the Mac don't belong here. A companion app, such as SmartTV's Android remote, stays inside its tool's folder.

## What is here

| Folder | App | Bundle ID | Build |
|---|---|---|---|
| `MonitorVolume` | Monitor Volume, menu bar | `local.monitorvolume` | `./build.sh` |
| `X500Control` | X500 Control, menu bar | `local.x500control` | `./build.sh` |
| `SmartTV` | SmartTV, full screen, plus an Android remote | `com.smarttv.app` | Xcode project and Gradle |

Tools are independent. None may import or build from another tool's folder.

## Adding a tool

1. Create `ToolName/` in PascalCase. Copy the layout of `MonitorVolume`, the simplest example:

       ToolName/
         README.md
         build.sh               runs the tests, then builds build/Tool Name.app
         Resources/Info.plist   bundle ID local.toolname, LSUIElement for a menu bar app
         Sources/Core/          logic with no UI or hardware access, so tests can cover it
         Sources/App/           SwiftUI, system APIs, Main.swift
         Tests/main.swift       plain checks that exit with an error on failure

2. Write its README: what it does, how to build it, how it works, which permissions it needs and why, and anything still unconfirmed.
3. In the root `README.md`, add a table row and a section with the same parts as the others: problem, what you get, how it works, permission, build command.
4. Add a row to the table in this file.
5. Run `build.sh` and open the app before calling it done.

## Conventions

- Swift and SwiftUI with Apple's frameworks only. Ask before adding a dependency.
- New tools build with `swiftc` from a `build.sh`, because the owner's Mac has only the Command Line Tools, not Xcode. Target `arm64-apple-macosx26.0`.
- Use native Liquid Glass for the interface. The guide is [Claude-Liquid-Glass-Skill](https://github.com/zakisheriff/Claude-Liquid-Glass-Skill); the owner's Mac has a copy in `X500Control/.claude/skills`, which git ignores. It is written for iOS, so adapt it. Check the result with Reduce Transparency both on and off, and respect Reduce Motion.
- `LiquidPicker.swift` and `Haptics.swift` are identical copies in `MonitorVolume` and `X500Control`. Reuse them by copying. If you fix a bug in one copy, fix the other.
- `Main.swift` handles command line flags before starting the app. `--icon <file>` draws the app icon and `build.sh` depends on it. `--check` tests against real hardware, and its arguments differ between tools.
- Keep comments short, and use them for reasons the code can't show.

## Things that are easy to break

- **Permissions reset on rebuild.** Apps are signed ad hoc, so a rebuild can silently invalidate a permission. Batch changes and tell the owner before rebuilding an app they are using. To test a build, clone the repo to a temporary folder and build there.
- **Don't use Accessibility in new tools.** On macOS 27 it gives an app access to all data on the Mac. Look for another way, as Monitor Volume does for the volume keys. SmartTV is the one existing exception.
- **Monitor Volume:** quit it with a normal quit or `kill`, never `kill -9`, or the volume keys stay remapped. Only one copy may run.
- **X500 Control:** never add firmware updating. Test a new write command by sending back the current values first, then restore the owner's settings. Always send a full, valid equalizer set.
- **SmartTV:** the Mac app and the Android remote share `SmartTV/docs/protocol.md`. Change both apps and that file together.

## Git

- Work on `main`. Keep each commit to one tool where you can, with a short message that says what changed for the user.
- Don't add AI co-author or "generated with" lines to commits or pull requests.
- Never commit signing keys, passwords, `local.properties` or build output. SmartTV's `release.jks` and `keystore.properties` exist only on the owner's Mac. Losing the key means the Android remote can't be updated in place.
- The repo is public. Never commit images, code or text from others unless their license allows it. `X500Control/Resources/speaker.png` is Anker's photo and the Liquid Glass skill has no license, so git ignores both. Don't force-add them.
- Tag releases as `toolname-v1.2.3`, for example `smarttv-v1.0.0`.
- `git log -- ToolName/` shows a tool's full history, including from before it moved here.
