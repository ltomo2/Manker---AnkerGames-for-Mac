#!/bin/zsh
set -euo pipefail
source_root="$(cd -- "$(dirname -- "$0")" && pwd)"
release_root="${1:-$source_root/../releases}"
mkdir -p "$release_root"
release_root="$(cd -- "$release_root" && pwd)"
stage_root="$(mktemp -d "${TMPDIR:-/tmp}/manker-release.XXXXXX")"
trap 'rm -rf "$stage_root"' EXIT
"$source_root/build.sh" "$stage_root/Manker.app"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$stage_root/Manker.app/Contents/Info.plist")"
archive_name="Manker-$version-macOS-Apple-Silicon.zip"
/usr/bin/ditto -c -k --keepParent "$stage_root/Manker.app" "$release_root/$archive_name"
(cd "$release_root" && /usr/bin/shasum -a 256 "$archive_name" > "$archive_name.sha256")
/usr/bin/codesign --verify --deep --strict "$stage_root/Manker.app"
echo "$release_root/$archive_name"
