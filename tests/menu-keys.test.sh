#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_eq() {
    [[ "$2" == "$3" ]] || fail "$1: expected '$3', got '$2'"
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^read_menu_key\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/key.sh"

# Feed real bytes through the menu input fd and print each KEY as hex, so
# control characters and an empty (discarded) sequence are both unambiguous.
run_keys() {
    local input="$1" calls="$2" out
    printf '%b' "$input" > "$tmp/in"
    bash -c '
        source "$1"
        emit_key() { printf "%s" "$KEY" | od -An -tx1 | tr -d " \n"; printf "|"; }
        eval "$2"
    ' _ "$tmp/key.sh" "$calls" < "$tmp/in" > "$tmp/out"
    out=$(tr -d '\n' < "$tmp/out")
    printf '%s' "${out%|}"
}

one='read_menu_key || true; emit_key;'
assert_eq "bare ESC stays ESC" "$(run_keys '\e' "$one")" "1b"
assert_eq "CSI up arrow" "$(run_keys '\e[A' "$one")" "1b5b41"
assert_eq "SS3 up arrow canonicalizes" "$(run_keys '\eOA' "$one")" "1b5b41"
assert_eq "CSI right arrow" "$(run_keys '\e[C' "$one")" "1b5b43"
assert_eq "SS3 down arrow canonicalizes" "$(run_keys '\eOB' "$one")" "1b5b42"

# Modified arrows and other CSI/SS3 sequences must be consumed whole, not
# reduced to their final letter (that letter used to toggle a whole category).
assert_eq "Ctrl+Up is discarded" "$(run_keys '\e[1;5A' "$one")" ""
assert_eq "Ctrl+Left is discarded" "$(run_keys '\e[1;5D' "$one")" ""
assert_eq "Ctrl+Down is discarded" "$(run_keys '\e[1;5B' "$one")" ""
assert_eq "CSI Z is discarded" "$(run_keys '\e[Z' "$one")" ""
assert_eq "CSI PgUp is discarded" "$(run_keys '\e[5~' "$one")" ""
assert_eq "ESC followed by plain letter is discarded" "$(run_keys '\eq' "$one")" ""

# A discarded sequence leaves no byte behind for the next prompt.
two='read_menu_key || true; emit_key; read_menu_key || true; emit_key;'
assert_eq "Ctrl+Up leaves no ghost A" "$(run_keys '\e[1;5Aq' "$two")" "|71"
assert_eq "SS3 arrow leaves no ghost byte" "$(run_keys '\eOAx' "$two")" "1b5b41|78"
assert_eq "plain key still reads normally" "$(run_keys 'a' "$one")" "61"

# An ignored sequence must be distinguishable from Enter (which also leaves
# KEY empty), or the picker silently advances a category.
status='read_menu_key; printf "%s|" "$?"; emit_key;'
assert_eq "discarded sequence reports status 2" "$(run_keys '\e[1;5A' "$status")" "2|"
assert_eq "plain key reports status 0" "$(run_keys 'a' "$status")" "0|61"

echo 'PASS: menu key reader consumes ESC sequences whole'
