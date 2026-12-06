# Manker 2.3

Download **Manker-2.3-macOS-Apple-Silicon.zip**, extract it and move **Manker.app** to Applications. No build tools required. Requires an Apple Silicon Mac and macOS 14 or later.

## New in this release
- Microphone permission status and controls in Manker Settings and first-run setup.
- Fixed the library window close/reopen crash.
- Show Steam opens the existing client window instead of only checking its process.
- First-run setup detects CrossOver and existing game bottles.
- Create a new 64-bit Manker bottle or use an existing one.
- Download and open Steam’s official installer in the selected bottle.
- Regular CrossOver and CrossOver Preview supported.
- Splash screen, saved connection choices and setup screenshots in the README.

CrossOver is sold separately; the setup screen links to its official download and trial/licence activation. Steam installer prompts, agreements and sign-in are completed by the user. Existing games and bottles stay in place.

## Signing
This build is locally ad-hoc signed and is **not Apple-notarised**. macOS may block the first launch. If you trust this release, use macOS System Settings → Privacy & Security → Open Anyway. [Apple’s instructions](https://support.apple.com/en-gb/102445).

The accompanying `.sha256` file lets you verify the ZIP with `shasum -a 256 -c Manker-2.3-macOS-Apple-Silicon.zip.sha256`.

## Validation
78 offline regression checks passed. A disposable real CrossOver bottle was created, initialized, queried and removed successfully; Valve’s official installer download was verified without executing it. Actual splash and setup screens were inspected. Installer completion, Steam sign-in and every game’s compatibility remain dependent on the user’s Mac and software.
