# Changes

## 2.3 — Ready to download and set up

- Downloadable Apple Silicon app and checksum, with a repeatable packaging script.
- Splash screen and first-run connection setup.
- Microphone permission controls in app Settings and optional first-run voice setup.
- Fixed a crash when closing the library window and reopening it from the Dock.
- Show Steam explicitly requests the existing Steam window; process status is labelled separately from readiness.
- Detects regular CrossOver and Preview in system or user Applications folders, with a manual app picker.
- Selects existing 64-bit bottles or creates a fresh Manker bottle using CrossOver’s own tools.
- Downloads and opens Valve’s Steam installer in the selected bottle; the user handles installer prompts and sign-in.
- Saves runtime choices and preserves existing AnkerGames installations.
- Environment setup tests plus splash/setup screenshots.

## 2.2 — Manker

- Renamed the app, native menus, library branding and generated launch script to Manker.
- Migrates saved settings, watched-folder history, logs and cached artwork into the Manker support directory.
- Preserves existing CrossOver bottles and downloaded folders for compatibility.

## 2.1

- Automatic artwork lookup and offline caching for newly added games.
- Optional watched downloads folder with ZIP extraction, game detection and duplicate protection.
- Automatic scans every 12 hours and manual scanning from the home screen.

## 2.0

- Redesigned native game library, per-game profiles and quality presets.
- Steam process reuse, silent startup and optional background keep-alive.
- Duplicate grouping and per-game session controls.
