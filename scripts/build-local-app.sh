#!/bin/bash
# Build an Apple Silicon test app from this checkout. Does not install or open it.
set -euo pipefail

usage() {
  printf 'Usage: bash scripts/build-local-app.sh [--dmg] EXISTING_OUTPUT_DIRECTORY\n' >&2
  exit 64
}
make_dmg=false
if [[ ${1:-} == --dmg ]]; then
  make_dmg=true
  shift
fi
[[ $# -eq 1 && -n "$1" && "$1" != --* ]] || usage
if [[ "$(uname -s)" != Darwin || "$(uname -m)" != arm64 ]]; then
  printf 'A Mac with Apple Silicon is required for this build.\n' >&2
  exit 69
fi
root="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"
parent="$(cd -- "$1" && pwd -P)"
if ! xcodebuild -version >/dev/null; then
  printf 'Full Xcode is required (set DEVELOPER_DIR for this command if needed).\n' >&2
  exit 69
fi

scratch="$(mktemp -d "${TMPDIR:-/tmp}/notch-pilot-local.XXXXXXXX")"
output=""
cleanup() {
  rm -rf -- "$scratch"
  if [[ -n "$output" ]]; then
    local pending
    for pending in "$output"/.notch-pilot-dmg.*; do
      if [[ -e "$pending" || -L "$pending" ]]; then
        # The packaging helper deliberately kept a possibly attached image.
        printf 'Leaving test output for safe image cleanup: %s\n' "$output" >&2
        return
      fi
    done
    rm -rf -- "$output"
  fi
}
trap cleanup EXIT

# Keep the package resolver's clone, package cache and manifest modules
# beside DerivedData so this disposable test can clean up all four together.
mkdir -p "$scratch/SourcePackages" "$scratch/PackageCache" "$scratch/ManifestModuleCache"
if SWIFTPM_MODULECACHE_OVERRIDE="$scratch/ManifestModuleCache" \
  xcodebuild -project "$root/NotchPilot.xcodeproj" -scheme Notch-Pilot \
    -configuration Release -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$scratch/DerivedData" -resultBundlePath "$scratch/Build.xcresult" \
    -clonedSourcePackagesDirPath "$scratch/SourcePackages" \
    -packageCachePath "$scratch/PackageCache" CODE_SIGNING_ALLOWED=NO build; then
  :
else
  build_status=$?
  printf 'Xcode did not finish the local test build. No test app was prepared.\n' >&2
  exit "$build_status"
fi

app="$scratch/DerivedData/Build/Products/Release/Notch-Pilot.app"
test -x "$app/Contents/MacOS/Notch-Pilot"
test -d "$app/Contents/Resources/Metadata.appintents"
# Seal only the app we just built. "-" is a local ad hoc identity, not a Developer ID.
/usr/bin/codesign --force --sign - --options runtime \
  --entitlements "$root/Sources/NotchPilot/NotchPilot.entitlements" "$app"
/usr/bin/codesign --verify --strict --deep "$app"
test "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" = com.michkffm.notchpilot
output="$(mktemp -d "$parent/Notch-Pilot-local.XXXXXXXX")"
ditto "$app" "$output/Notch-Pilot.app"
test -x "$output/Notch-Pilot.app/Contents/MacOS/Notch-Pilot"
/usr/bin/codesign --verify --strict --deep "$output/Notch-Pilot.app"
if "$make_dmg"; then
  bash "$root/scripts/package-test-dmg.sh" "$output/Notch-Pilot.app" "$output/Notch-Pilot-test.dmg"
  (cd -- "$output" &&
    /usr/bin/shasum -a 256 Notch-Pilot-test.dmg > SHA256SUMS.txt &&
    /usr/bin/shasum -a 256 -c SHA256SUMS.txt)
fi
printf 'Local test build (no Developer ID or notarization): %s\n' "$output/Notch-Pilot.app"
output=""
