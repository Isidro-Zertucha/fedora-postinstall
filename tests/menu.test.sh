#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# The picker must walk named categories instead of one flat list.
assert_contains "$SCRIPT" 'MENU_CATEGORY_NAMES=('
assert_contains "$SCRIPT" 'MENU_CATEGORY_MEMBERS=('
assert_contains "$SCRIPT" '"System"'
assert_contains "$SCRIPT" '"Hardware"'
assert_contains "$SCRIPT" '"Desktop & info"'
assert_contains "$SCRIPT" '"Development"'
assert_contains "$SCRIPT" '"Gaming"'
assert_contains "$SCRIPT" '"Media & creativity"'
assert_contains "$SCRIPT" '"Productivity"'

# The README's optional-section table must be grouped the same way, so the
# documentation and the picker cannot drift apart.
for heading in "System" "Hardware" "Desktop & info" "Development" "Gaming" \
               "Media & creativity" "Productivity"; do
    assert_contains "$README" "#### $heading"
done

# Category navigation and the final review are part of the promised flow.
assert_contains "$SCRIPT" '←/→ categories'
assert_contains "$SCRIPT" 'Review selection'
assert_contains "$SCRIPT" 'ENTER install · b back'
assert_contains "$SCRIPT" 'Menu categories cover'

# The viewport follows the cursor; indicators plus rows must fit the terminal.
assert_contains "$SCRIPT" '(( top + vis > ${#members[@]} )) && top=$(( ${#members[@]} - vis ))'
assert_contains "$SCRIPT" 'vis=$(( vis - 8 ))'

# Every catalog section must have a picker step, including the new apps.
assert_contains "$SCRIPT" '"flatpak qol appearance mycomputer mousam gsconnect"'
assert_contains "$SCRIPT" '"privacy base codecs snapper virt tailscale protonvpn"'
assert_contains "$SCRIPT" '"nvidia automount battery legion asus peripherals openmouse printing"'
assert_contains "$SCRIPT" '"gaming faugus gametweaks wine lutris heroic aurora heronite fastclient fullsteam nexus anvildroid"'
assert_contains "$SCRIPT" '"media streaming creative photos upscayl limusic ytdlgui"'
assert_contains "$SCRIPT" '"discord telegram whatsapp slack reading browser filesharing onlyoffice morrow quoth"'

# The remote curl command stays the only command a user needs; no new flag.
assert_contains "$SCRIPT" '[[ "$MENU_MODE" == "yes" ]] || [[ ${#ORIGINAL_ARGS[@]} -eq 0 ]]'
assert_contains "$SCRIPT" 'if open_menu_input; then'
assert_contains "$README" 'curl -fsSL https://raw.githubusercontent.com/Isidro-Zertucha/fedora-postinstall/main/fedora-postinstall.sh | sudo bash'
if grep -Eq '^[[:space:]]*--category\)' "$SCRIPT"; then
    fail 'the category picker must not require a new CLI flag'
fi

# Quick start stays approachable: one command, no flags near the top.
ADVANCED="$ROOT/ADVANCED.md"
quick_start=$(sed -n '/^## Quick start/,/^## What it installs/p' "$README")
if printf '%s\n' "$quick_start" | grep -Eq -- '--(with|only|skip|menu|nvidia|dns|parallel|scx|battery|list)'; then
    fail 'README quick start must not show flags'
fi
if grep -Fq -- 'only with `--with`' "$README"; then
    fail 'optional sections must be presented as picker choices, not flag-only'
fi
assert_contains "$ADVANCED" '--with  a,b,c'
assert_contains "$ADVANCED" '--dns PROVIDER'

echo 'PASS: interactive category stepper is wired into the installer'
