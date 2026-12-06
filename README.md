# Manker

A native macOS library for Windows games running through CrossOver. Manker brings your installed games, graphics profiles, Steam session controls and downloaded ZIPs into one place.

## Download

[Download Manker for Apple Silicon Macs](https://github.com/ltomo2/Manker---AnkerGames-for-Mac/releases/latest). Choose the **Manker-…-macOS-Apple-Silicon.zip** release asset, extract it, and move **Manker.app** to Applications. You do not need Xcode or to build the source.

The downloadable app is locally ad-hoc signed and **not Apple-notarised**. macOS may block its first launch. Only if you trust the release, use the normal **System Settings → Privacy & Security → Open Anyway** flow. [Apple’s guidance](https://support.apple.com/en-gb/102445). A SHA-256 checksum accompanies each download.

## First launch

Manker checks for regular CrossOver or CrossOver Preview in system and user Applications folders. You can also locate an installation elsewhere.

If CrossOver is missing, **Get CrossOver** opens CodeWeavers’ official download page. CrossOver is a separate paid product with a trial; its installation, licence/trial activation and any agreements are completed with CodeWeavers.

Once CrossOver is installed, click **Check again**. Select an existing 64-bit bottle or create a new **Manker** bottle. Existing bottles and games are not overwritten. The default new bottle is 64-bit Windows 10 and is registered using CrossOver’s own bottle tool.

**Install Steam** downloads Valve’s official Windows installer and opens it in the selected bottle. Complete its prompts and sign in yourself, then click **Check again**. You can continue without Steam for games that do not require it. Connection choices are saved for future launches; **Connection setup** in the sidebar lets you change them later. Close running games before switching bottles.

First-run setup also offers optional microphone permission. **Manker → Settings** (⌘,) always shows its current status, with an Enable button or a link to macOS Microphone settings. Microphone access is controlled by macOS and can be declined. Manker does not record or upload audio.

Use **Show Steam** to bring the existing client window forward if Steam is running quietly. A running Steam process alone does not confirm sign-in or online readiness.

![Manker splash screen](docs/screenshots/splash.png)
![First-time setup with no CrossOver installed](docs/screenshots/setup.png)
![Optional microphone setup](docs/screenshots/microphone.png)

## Features

- A navy and mint library with search, favorites, recent games and automatic Steam artwork.
- Per-game graphics backends, display modes, resolution, quality presets and engine-specific controls.
- Checks for Steam in the shared bottle and reuses its existing session. Optional silent startup and background keep-alive.
- An optional downloads folder: scan completed ZIPs every 12 hours while Manker is running, or scan immediately from the home screen.
- Extracts downloaded ZIPs, detects games and imports them without overwriting existing installations. Original archives stay in place.
- Groups duplicate launchers and installations, and blocks duplicate game sessions.
- Normal quit and confirmed force-quit controls in the app, Dock menu and menu bar.

## Requirements

- Apple Silicon Mac with macOS 14 or later.
- CrossOver or CrossOver Preview, found or selected during setup.
- Steam in the selected bottle for games that require it.
- Xcode Command Line Tools only if building from source.

CrossOver, Steam, Windows runtimes and games are separate products and are not included. Existing `AnkerGames` bottles remain supported for compatibility; new installations can use a `Manker` bottle.

## Build

```sh
./build.sh
```

The default output is `../Manker.app`. To choose another output path:

```sh
./build.sh "$HOME/Desktop/Manker.app"
```

The build is locally ad-hoc signed. No Python packages or other runtime dependencies are needed by the app. To build a distributable ZIP and checksum, run `./package-release.sh`.

## Download imports

Open **Downloads & automation**, choose a folder and enable automatic imports. The first selection scans immediately. Subsequent automatic scans run every 12 hours while Manker is running, including after its library window is closed. Quitting Manker stops scans. The schedule survives restarts.

**Scan downloads** on the home screen runs a manual scan, including while automatic scans are paused. ZIPs directly inside the selected folder are eligible once unchanged for at least a minute. Split, encrypted, nested archives and installer-only downloads need manual handling. Imports do not launch games automatically.

## Artwork and settings

Artwork is fetched from official Steam metadata only for clear, unique title matches, then cached for offline use. Ambiguous or unmatched titles keep a placeholder. Game artwork is owned by its respective creators; the repository contains no bundled third-party game images.

Auto quality is a conservative chip/memory heuristic, not a performance benchmark. Engine capabilities differ: presets request supported settings rather than guaranteeing identical controls across games. Compatibility profiles and all advanced choices remain editable. Sustained gameplay and online services require individual testing.

Settings, launch logs and cached artwork are stored under `~/Library/Application Support/Manker`. Existing data from the former Anker Game Helper is copied automatically on first launch after the rename. The legacy bundle identifier is retained to preserve app identity and preferences.

## Checks

```sh
./test.sh
```

Tests use temporary fixtures and do not install games into your real bottle. They cover scanning, duplicate handling, launch arguments, Steam reuse, presets, settings migration, ZIP extraction, artwork matching, manual scans and persisted scan scheduling. Optional live artwork checks are separate from the default test run.

## Technical references

- [CrossOver graphics settings](https://support.codeweavers.com/en_US/advanced-settings-in-crossover-mac)
- [Unity standalone player arguments](https://docs.unity3d.com/2022.3/Documentation/Manual/PlayerCommandLineArguments.html)
- [Godot command-line options](https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html)
- [Unreal scalability reference](https://dev.epicgames.com/documentation/unreal-engine/scalability-reference-for-unreal-engine)

Manker is an independent helper and is not affiliated with CodeWeavers, Valve or game publishers. It does not include games, account credentials, DLL replacements or online-service bypasses.
