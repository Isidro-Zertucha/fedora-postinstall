#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# The picker must walk named categories instead of one flat list.
assert_contains "$SCRIPT" 'MENU_CATEGORY_NAMES=('
assert_contains "$SCRIPT" 'MENU_CATEGORY_MEMBERS=('
assert_contains "$SCRIPT" '"System & hardware"'
assert_contains "$SCRIPT" '"Desktop & info"'
assert_contains "$SCRIPT" '"Development"'
assert_contains "$SCRIPT" '"Gaming"'
assert_contains "$SCRIPT" '"Media & creativity"'
assert_contains "$SCRIPT" '"Productivity"'

# Category navigation and the final review are part of the promised flow.
assert_contains "$SCRIPT" '←/→ categories'
assert_contains "$SCRIPT" 'Review selection'
assert_contains "$SCRIPT" 'ENTER install · b back'
assert_contains "$SCRIPT" 'Menu categories cover'

# The remote curl command stays the only command a user needs; no new flag.
if grep -Eq '^[[:space:]]*--category\)' "$SCRIPT"; then
    fail 'the category picker must not require a new CLI flag'
fi

echo 'PASS: interactive category stepper is wired into the installer'
