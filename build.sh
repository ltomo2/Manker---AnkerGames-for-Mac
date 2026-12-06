#!/bin/zsh
set -euo pipefail
source_root="$(cd -- "$(dirname -- "$0")" && pwd)"
product_path="${1:-$source_root/../Manker.app}"
mkdir -p "$product_path/Contents/MacOS" "$product_path/Contents/Resources"
xcrun swiftc -parse-as-library -target arm64-apple-macos14.0 "$source_root/LibraryCore.swift" "$source_root/QualityPresets.swift" "$source_root/EnvironmentSetup.swift" "$source_root/MicrophoneAccess.swift" "$source_root/SteamArtwork.swift" "$source_root/GameImports.swift" "$source_root/LibraryStore.swift" "$source_root/SetupStore.swift" "$source_root/SetupUI.swift" "$source_root/LibraryUI.swift" "$source_root/LibraryApp.swift" -o "$product_path/Contents/MacOS/Manker" -framework AVFoundation -framework AppKit -framework SwiftUI -framework UniformTypeIdentifiers
cp "$source_root/Info.plist" "$product_path/Contents/Info.plist"
cp "$source_root/Manker.icns" "$product_path/Contents/Resources/Manker.icns"
cp "$source_root/Mark.png" "$product_path/Contents/Resources/Mark.png"
codesign --force --sign - "$product_path"
codesign --verify --deep --strict "$product_path"
