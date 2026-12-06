#!/bin/zsh
set -euo pipefail
source_root="$(cd -- "$(dirname -- "$0")" && pwd)"
check_root="$(mktemp -d "${TMPDIR:-/tmp}/manker-checks.XXXXXX")"
trap 'rm -rf "$check_root"' EXIT
common=("$source_root/LibraryCore.swift" "$source_root/QualityPresets.swift" "$source_root/EnvironmentSetup.swift" "$source_root/MicrophoneAccess.swift")
xcrun swiftc -parse-as-library "${common[@]}" "$source_root/CoreTests.swift" -o "$check_root/core" -framework AVFoundation -framework AppKit
"$check_root/core"
xcrun swiftc -parse-as-library "${common[@]}" "$source_root/SteamArtwork.swift" "$source_root/GameImports.swift" "$source_root/ImportArtworkTests.swift" -o "$check_root/imports" -framework AVFoundation -framework AppKit
"$check_root/imports"
xcrun swiftc -parse-as-library "${common[@]}" "$source_root/GameImports.swift" "$source_root/LibraryStore.swift" "$source_root/SetupStore.swift" "$source_root/WatchFolderTests.swift" -o "$check_root/watch" -framework AVFoundation -framework AppKit -framework SwiftUI -framework UniformTypeIdentifiers
"$check_root/watch"

xcrun swiftc -parse-as-library "${common[@]}" "$source_root/SetupTests.swift" -o "$check_root/setup" -framework AVFoundation -framework AppKit
"$check_root/setup"
