#!/usr/bin/env bash
# Package the app on the Chromium build as a disk image for other Macs.
set -euo pipefail
# shellcheck source=lib/chromium.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/chromium.sh"
# shellcheck source=lib/bundle.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/bundle.sh"

case "${1:-}" in
  -h|--help|'')
    cat <<'HELP'
Usage: scripts/package.sh <version>

Build the Swift app for release, assemble Ody.app around the Chromium build and write
.build/dist/Ody-<version>.dmg. The version is Ody's own, such as 0.1.0; the build number is the commit count.
The image is ad-hoc signed, so another Mac opens it only after Open Anyway in Privacy & Security settings.
HELP
    exit 0
    ;;
esac
[[ $# -eq 1 ]] || die "too many arguments; use --help"
app_version="$1"
[[ "$app_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "the version must look like 0.1.0"
[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || die "this setup currently supports Apple silicon Macs"

output="$repo_root/.build/dist"
stage="$output/Ody"
bundle="$stage/Ody.app"
image="$output/Ody-$app_version.dmg"

log "building the app"
executable="$(build_app release)"
rm -rf "$stage" "$image" "$output/plain.dmg"
mkdir -p "$stage"
assemble_live_bundle "$executable" "$bundle"
finish_bundle "$executable" "$bundle"
plutil -replace CFBundleShortVersionString -string "$app_version" "$bundle/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$(git -C "$repo_root" rev-list --count HEAD)" "$bundle/Contents/Info.plist"

# Inside out, in the order of Chromium's sign_chrome.py: the build's linker signatures alone fail strict verification.
sign() { codesign --force --sign - "$@"; }
log "signing"
versioned="$bundle/Contents/Frameworks/Chromium Framework.framework/Versions/$version"
for code in "$versioned"/Libraries/*.dylib "$versioned"/Helpers/*; do
  sign "$code"
done
sign "$bundle/Contents/Frameworks/Chromium Framework.framework"
sign "$bundle"

# hdiutil create -srcfolder mounts its volume where Finder and Spotlight see it, and fails when the volume is still
# busy at unmount. hdiutil makehybrid needs no mount but adds Finder information that breaks the signature.
log "writing $image"
ln -s /Applications "$stage/Applications"
plain="$output/plain.dmg"
volume="$output/volume"
trap 'hdiutil detach -quiet -force "$volume" 2>/dev/null || true; rm -f "$plain"' EXIT
megabytes="$(du -sm "$stage" | cut -f1)"
hdiutil create -quiet -size "$((megabytes + 50))m" -fs HFS+ -volname Ody "$plain"
hdiutil attach -quiet -nobrowse -mountpoint "$volume" "$plain"
ditto "$stage" "$volume"
codesign --verify --deep --strict "$volume/Ody.app"
hdiutil detach -quiet "$volume"
hdiutil convert -quiet "$plain" -format ULMO -o "$image"
log "done: $image ($(du -h "$image" | cut -f1))"
