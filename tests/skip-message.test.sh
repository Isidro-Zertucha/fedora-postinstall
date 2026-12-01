#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# The run loop prints "Skipping section: <id>" for every opt-in that was not
# chosen. "gametweaks" sits immediately before the GAMING header, so the bare id
# read as if the Gaming section itself had been skipped. The notice must say
# what was skipped, using the same descriptions the picker shows.
skip_stmt=$(grep -F 'Skipping section: $s' "$SCRIPT" | head -n1)
[[ -n "$skip_stmt" ]] || fail 'could not find the skip notice in the run loop'

(
    s=gametweaks
    declare -A SECTION_DESC=([gametweaks]='scx_lavd game-mode toggle, split-lock off')
    log() { printf '%s\n' "$*"; }
    eval "$skip_stmt"
) > "$tmp/out"

assert_contains "$tmp/out" 'gametweaks'
assert_contains "$tmp/out" 'game-mode toggle'
if grep -Fq 'Steam, gamescope' "$tmp/out"; then
    fail 'the skip notice must describe the skipped section, not the Gaming section'
fi

# A section without a description must still print a readable notice.
grep -Fq 'SECTION_DESC[$s]:-' "$SCRIPT" ||
    fail 'skip notice must have a fallback when a description is missing'

echo 'PASS: skipped sections are labelled with their description'
