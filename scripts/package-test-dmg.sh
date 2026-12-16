#!/bin/bash
# Package an already built and signed local test app. No install or network calls.
set -euo pipefail

usage() {
  printf 'Usage: %s /path/to/Notch-Pilot.app /path/to/Notch-Pilot-test.dmg\n' "${0##*/}" >&2
  exit 64
}
[[ $# -eq 2 ]] || usage
[[ "$2" == *.dmg ]] || usage

if [[ "$(uname -s)" != Darwin ]]; then
  printf 'A macOS runner is required to create and verify a DMG.\n' >&2
  exit 69
fi

app_name="Notch-Pilot.app"
bundle_id="com.michkffm.notchpilot"
root="$(cd -- "$(dirname -- "$0")/.." && pwd -P)"
notice="ZIPFoundation-LICENSE.txt"
[[ "${1%/}" == */"$app_name" || "${1%/}" == "$app_name" ]] || usage
app="$(cd -- "${1%/}" && pwd -P)"
output_directory="$(cd -- "$(dirname -- "$2")" && pwd -P)"
# Staging inside the signed app would change its contents and recursively
# copy the staging directory into itself. Compare filesystem identity so
# symlink aliases and case-insensitive path spelling are also covered.
ancestor="$output_directory"
while :; do
  if [[ "$ancestor" -ef "$app" ]]; then
    printf 'Choose a DMG output directory outside the app bundle.\n' >&2
    exit 73
  fi
  [[ "$ancestor" != / ]] || break
  ancestor="${ancestor%/*}"
  ancestor="${ancestor:-/}"
done
output="$output_directory/${2##*/}"
if [[ -e "$output" || -L "$output" ]]; then
  printf 'Refusing to overwrite %s\n' "$output" >&2
  exit 73
fi

verify_app() {
  local target="$1"
  local plist="$target/Contents/Info.plist"
  [[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$plist")" == "$bundle_id" ]]
  [[ -x "$target/Contents/MacOS/Notch-Pilot" ]]
  [[ -d "$target/Contents/Resources/Metadata.appintents" ]]
  if ! cmp -s "$root/Sources/NotchPilot/Resources/$notice" "$target/Contents/Resources/$notice"; then
    printf 'Missing or mismatched third-party notice: %s\n' "$notice" >&2
    return 1
  fi
  /usr/bin/codesign --verify --strict --deep "$target"
}
verify_app "$app"

scratch="$(mktemp -d "$output_directory/.notch-pilot-dmg.XXXXXXXX")"
stage="$scratch/stage"
mount="$scratch/mounted"
image="$scratch/package.dmg"
mount_attempted=false
cleanup() {
  local status=$? image_device mount_device
  trap - EXIT
  if "$mount_attempted"; then
    # A signal or failed attach can arrive after the volume is mounted.
    # The fresh mount directory is on the same device as scratch until then.
    if ! image_device="$(/usr/bin/stat -f '%d' "$scratch")" ||
       ! mount_device="$(/usr/bin/stat -f '%d' "$mount")"; then
      printf 'Unable to confirm test image was detached safely: %s\n' "$mount" >&2
      exit 74
    fi
    if [[ "$image_device" != "$mount_device" ]] && ! /usr/bin/hdiutil detach "$mount"; then
      printf 'Unable to detach test image safely: %s\n' "$mount" >&2
      exit 74
    fi
  fi
  rm -rf -- "$scratch"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

mkdir -- "$stage" "$mount"
/usr/bin/ditto "$app" "$stage/$app_name"
ln -s /Applications "$stage/Applications"
# diskutil image was introduced in macOS 26. On older supported systems
# hdiutil provides the equivalent creation path. Do not silently retry a
# failed creation with a different tool on the same system.
version="$(/usr/bin/sw_vers -productVersion)"
major="${version%%.*}"
if [[ ! "$major" =~ ^[0-9]+$ ]]; then
  printf 'Cannot identify macOS version: %s\n' "$version" >&2
  exit 69
fi
if (( major >= 26 )); then
  /usr/sbin/diskutil image create from --format UDZO --volumeName 'Notch-Pilot Test' "$stage" "$image"
else
  /usr/bin/hdiutil create -srcfolder "$stage" -volname 'Notch-Pilot Test' -format UDZO "$image"
fi
/usr/bin/hdiutil verify "$image"
mount_attempted=true
/usr/bin/hdiutil attach -readonly -nobrowse -mountpoint "$mount" "$image"
verify_app "$mount/$app_name"
[[ "$(readlink "$mount/Applications")" == /Applications ]]
cmp "$app/Contents/MacOS/Notch-Pilot" "$mount/$app_name/Contents/MacOS/Notch-Pilot"
/usr/bin/hdiutil detach "$mount"
mount_attempted=false

# Same filesystem; publish to this exact name without overwriting. The
# ln utility may instead create a link inside a concurrently created directory.
# link(2) treats the final path as a name, not a destination directory.
[[ ! -e "$output" && ! -L "$output" ]] || exit 73
if ! /usr/bin/perl -e 'link($ARGV[0], $ARGV[1]) or die "$!\n"' -- "$image" "$output"; then
  printf 'Unable to publish test image at %s\n' "$output" >&2
  exit 73
fi
[[ "$output" -ef "$image" ]] || { printf 'Unexpected output location: %s\n' "$output" >&2; exit 73; }
printf 'Verified local test image (not a notarized release): %s\n' "$output"
