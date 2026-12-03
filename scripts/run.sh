#!/usr/bin/env bash
# Build the app and run it: on Chromium (default), on the stub engine (--stub), or launch bare Chromium (--chromium).
#
# Environment:
#   ODY_DATA_DIRECTORY  Run against a separate data directory; Chromium's profile goes in its Chromium/ folder.
#   ODY_ASSEMBLE_ONLY=1 Assemble the bundle without launching it.
set -euo pipefail
# shellcheck source=lib/chromium.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib/chromium.sh"

mode=live
case "${1:-}" in
  -h|--help)
    cat <<'HELP'
Usage: scripts/run.sh [--stub|--chromium] [Chromium arguments]

Default: build the Swift app, assemble .build/native/Ody.app around the Chromium build and open it.
--stub      Build and open the app on the stub engine; needs no Chromium build.
--chromium  Open the bare Chromium build, for comparison.
HELP
    exit 0
    ;;
  --stub) mode=stub; shift ;;
  --chromium) mode=chromium; shift ;;
esac

[[ "$(uname -s)" == Darwin && "$(uname -m)" == arm64 ]] || die "this setup currently supports Apple silicon Macs"
chromium_app="$chromium_src/$chromium_out/Chromium.app"

if [[ "$mode" == chromium ]]; then
  [[ -x "$chromium_app/Contents/MacOS/Chromium" ]] || die "Chromium has not been built here. Run scripts/build.sh first"
  exec open -n "$chromium_app" --args --user-data-dir="$chromium_root/user-data" --use-mock-keychain "$@"
fi

output="$repo_root/.build/native"
bundle="$output/Ody.app"
# Rebuilding replaces the bundle under the running app, and open would only bring that app forward.
if pgrep -f "^$bundle/Contents/MacOS/Ody" >/dev/null; then
  die "Ody is already running from $bundle; quit it first"
fi
log "building the app"
# Without an explicit Darwin sysroot the linker records the deployment target as the SDK, selecting legacy AppKit controls.
sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
swift build --package-path "$repo_root/ui" --scratch-path "$repo_root/.build/swift" \
  -Xswiftc -Xclang-linker -Xswiftc "-isysroot$sdk_path"
executable="$repo_root/.build/swift/debug/Ody"
[[ -x "$executable" ]] || executable="$(find "$repo_root/.build/swift" -type f -perm -u+x -name Ody -path '*Debug*' | head -1)"
[[ -x "$executable" ]] || die "swift build produced no Ody executable"

rm -rf "$bundle"
if [[ "$mode" == live ]]; then
  [[ -d "$chromium_app" ]] || die "no $chromium_app; run scripts/build.sh"
  framework="$chromium_app/Contents/Frameworks/Chromium Framework.framework/Chromium Framework"
  nm -gU "$framework" | grep -q " _ODYCoreMain$" || die "the Chromium framework has no ODYCoreMain; run scripts/build.sh"
  log "assembling $bundle around $chromium_app"
  ditto "$chromium_app" "$bundle"
  rm -f "$bundle/Contents/MacOS/Chromium"
  cp "$executable" "$bundle/Contents/MacOS/Ody"
  plist="$bundle/Contents/Info.plist"
  plutil -replace CFBundleExecutable -string Ody "$plist"
  plutil -replace CFBundleIdentifier -string org.odybrowser.Ody "$plist"
  plutil -replace CFBundleName -string Ody "$plist"
  plutil -replace CFBundleDisplayName -string Ody "$plist"
  for key in NSLocationUsageDescription NSLocationWhenInUseUsageDescription NSLocationAlwaysUsageDescription \
    NSLocationAlwaysAndWhenInUseUsageDescription; do
    plutil -replace "$key" -string "Websites may use your location for features on their site." "$plist"
  done
  plutil -replace NSCameraUsageDescription -string "Websites may use your camera for features on their site." "$plist"
  plutil -replace NSMicrophoneUsageDescription -string "Websites may use your microphone for features on their site." \
    "$plist"
else
  log "assembling $bundle on the stub engine"
  mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
  cp "$executable" "$bundle/Contents/MacOS/Ody"
  cat > "$bundle/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>org.odybrowser.Ody.stub</string>
  <key>CFBundleName</key><string>Ody</string>
  <key>CFBundleDisplayName</key><string>Ody</string>
  <key>CFBundleExecutable</key><string>Ody</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleURLTypes</key><array><dict>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>CFBundleURLSchemes</key><array><string>http</string><string>https</string></array>
  </dict></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
fi
plutil -replace OdyOutlookClientID -string "${ODY_OUTLOOK_CLIENT_ID-${OA_OUTLOOK_CLIENT_ID-c5787d3e-5f9c-49af-aace-4f653aed9a5b}}" "$bundle/Contents/Info.plist"
ditto "$(dirname "$executable")/Ody_Ody.bundle" "$bundle/Contents/Resources/Ody_Ody.bundle"
codesign --force --sign - "$bundle"

[[ "${ODY_ASSEMBLE_ONLY-${OA_ASSEMBLE_ONLY:-0}}" == "1" ]] && exit 0
data_directory="${ODY_DATA_DIRECTORY-${OA_DATA_DIRECTORY:-}}"
engine="${ODY_ENGINE-${OA_ENGINE:-}}"
launch=(open)
[[ -z "$engine" ]] || launch+=(--env "ODY_ENGINE=$engine")
if [[ -n "$data_directory" ]]; then
  "${launch[@]}" -n --env "ODY_DATA_DIRECTORY=$data_directory" "$bundle" --args -ApplePersistenceIgnoreState YES "$@"
else
  "${launch[@]}" "$bundle" --args "$@"
fi
