#!/bin/bash
# Export one reviewed source revision. Do not fetch, build or launch anything.
set -euo pipefail

fail() { printf '%s\n' "$*" >&2; exit 1; }
[[ $# -eq 2 ]] || fail 'Usage: bash scripts/stage-acceptance-source.sh FULL_COMMIT_SHA EXISTING_OUTPUT_DIRECTORY'
revision="$1"
[[ $revision =~ ^[0-9a-f]{40}$ ]] || fail 'Use the full, lowercase commit SHA of the reviewed build.'

root="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
parent="$(CDPATH= cd -- "$2" && pwd -P)" || fail 'Use an existing output directory.'
case "$parent/" in
  "$root/"*) fail 'Choose an output directory outside this checkout.' ;;
esac
export GIT_NO_REPLACE_OBJECTS=1
prefix="$(git -C "$root" rev-parse --show-prefix 2>/dev/null)" ||
  fail 'Run the helper from a Notch-Pilot Git checkout.'
[[ -z "$prefix" ]] || fail 'The helper must be in the root Notch-Pilot checkout.'
[[ "$(git -C "$root" cat-file -t "$revision" 2>/dev/null)" == commit ]] ||
  fail 'The reviewed commit is not available in this checkout.'

umask 077
stage="$(mktemp -d "$parent/Notch-Pilot-source.${revision:0:12}.XXXXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
git -C "$root" archive --format=tar "$revision" | tar -xf - -C "$stage"
for path in NotchPilot.xcodeproj/project.pbxproj scripts/build-local-app.sh; do
  [[ -f "$stage/$path" && ! -L "$stage/$path" ]] || fail 'The selected commit does not contain the Notch-Pilot build files.'
done

# A local archive attribute can change or omit tracked files. Check the
# exported Git tree in the new staging directory, using no user Git config.
isolated_git() {
  env -i PATH="$PATH" HOME="$HOME" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null git "$@"
}
expected="$(git -C "$root" rev-parse --verify "${revision}^{tree}")"
isolated_git -C "$stage" init --quiet --template=
isolated_git -C "$stage" -c core.autocrlf=false -c core.filemode=true add --force --all
actual="$(isolated_git -C "$stage" write-tree)"
[[ "$actual" == "$expected" ]] || fail 'The exported source does not match the reviewed Git tree.'
rm -rf -- "$stage/.git"

printf '%s\n' "$stage"
trap - EXIT
