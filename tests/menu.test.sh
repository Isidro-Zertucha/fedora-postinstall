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
categories=(
    "System" "Hardware" "Desktop" "Utilities" "Dev tools" "Languages"
    "Editors & AI" "Gaming" "Media" "Creativity"
    "Communication" "Productivity"
)
for heading in "${categories[@]}"; do
    assert_contains "$SCRIPT" "\"$heading\""
    # The README's optional-section tables must be grouped the same way, so the
    # documentation and the picker cannot drift apart.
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

# Every catalog section must have a picker step, one checkbox per app/tool.
assert_contains "$SCRIPT" '"base codecs snapper virt tailscale protonvpn privacy"'
assert_contains "$SCRIPT" '"nvidia automount battery legion asus solaar piper openrgb input-remapper openmouse printing"'
assert_contains "$SCRIPT" '"flatpak flatseal warehouse gearlever extension-manager appearance mycomputer mousam gsconnect aura disk-usage gnome-tweaks"'
assert_contains "$SCRIPT" '"archives fonts msttcorefonts htop btop fastfetch tldr wl-clipboard mission-center"'
assert_contains "$SCRIPT" '"cli-tools podman distrobox"'
assert_contains "$SCRIPT" 'section_cli-tools() {'
assert_contains "$SCRIPT" 'section_podman() {'
if grep -Fq 'section_podman-desktop() {' "$SCRIPT"; then
    fail 'Podman Desktop must be merged into the podman section'
fi
cli_body=$(awk -v start="section_cli-tools() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
for pkg in git gh make gcc gcc-c++ zsh tmux jq ripgrep fd-find fzf util-linux-script; do
    grep -Fq -- "$pkg" <<<"$cli_body" ||
        fail "cli-tools section is missing $pkg"
done
podman_body=$(awk -v start="section_podman() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'io.podman_desktop.PodmanDesktop' <<<"$podman_body" ||
    fail 'podman section must include Podman Desktop' 
assert_contains "$SCRIPT" '"nvm uv go rust fvm javm"'
assert_contains "$SCRIPT" '"vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram"'
assert_contains "$SCRIPT" '"steam gametweaks faugus lutris heroic aurora heronite fastclient fullsteam nexus anvildroid"'
assert_contains "$SCRIPT" '"steam gametweaks faugus lutris heroic aurora heronite fastclient fullsteam nexus anvildroid"'
assert_contains "$SCRIPT" '"mpv easyeffects aptx streaming ytdlgui limusic"'
assert_contains "$SCRIPT" '"gimp inkscape krita kdenlive drift audacity blender drawio upscayl photos"'
assert_contains "$SCRIPT" '"discord telegram whatsapp slack quoth"'
assert_contains "$SCRIPT" '"foliate newsflash browser localsend freefilesync syncthing onlyoffice morrow"'

# The old mega-bundles must be gone so users mark one app/tool at a time.
optional_line=$(sed -n 's/^OPTIONAL_SECTIONS=(\(.*\))$/\1/p' "$SCRIPT")
for old in media qol dev creative gaming peripherals reading filesharing gamescope mangohud goverlay vkbasalt gamemode protontricks protonplus podman-desktop; do
    if [[ " $optional_line " == *" $old "* ]]; then
        fail "old bundled section '$old' must not remain in OPTIONAL_SECTIONS"
    fi
    if grep -Fq "section_${old}() {" "$SCRIPT"; then
        fail "old bundled section 'section_$old' must be split"
    fi
done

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
