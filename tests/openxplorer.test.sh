#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}
assert_not_contains() {
    ! grep -Fq -- "$2" "$1" || fail "did not expect '$2' in $1"
}

bash -n "$SCRIPT" || fail 'script has a bash syntax error'

# OpenXplorer is an opt-in Desktop & info app, never part of the defaults.
assert_contains "$SCRIPT" 'section_openxplorer() {'
assert_contains "$SCRIPT" '[openxplorer]="OpenXplorer — Windows 11-style GTK4 file manager (signed Flatpak, x86_64)"'
assert_contains "$SCRIPT" '"flatpak flatseal warehouse gearlever extension-manager appearance mycomputer mousam gsconnect aura disk-usage gnome-tweaks archives fonts fastfetch tldr wl-clipboard mission-center openxplorer"'
if grep -Eq '^DEFAULT_SECTIONS=.*openxplorer' "$SCRIPT"; then
    fail 'openxplorer must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]openxplorer([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'openxplorer must be an optional section'
fi
assert_contains "$README" '| `openxplorer`'
assert_contains "$README" 'Not on Flathub'
assert_contains "$README" 'never changes your default file manager'

# The section installs from the signed upstream Flatpak ref so flatpak
# update/update-all keep it current, and warns about the non-Flathub remote.
section=$(awk -v start="section_openxplorer() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_openxplorer'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"

assert_contains "$tmp/section.sh" 'ensure_flatpak'
assert_contains "$tmp/section.sh" 'https://openxplorer.app/openxplorer.flatpakref'
assert_contains "$tmp/section.sh" 'not Flathub'
assert_contains "$tmp/section.sh" 'default file manager and Open/Save dialogs stay unchanged'
assert_not_contains "$tmp/section.sh" 'UPDATE_NOTICE'

# It must not swap the desktop's defaults behind the user's back.
for forbidden in 'xdg-mime' 'gio mime' 'update-alternatives' 'nautilus -q' 'dconf write' 'gsettings set'; do
    assert_not_contains "$tmp/section.sh" "$forbidden"
done

# Behaviour: run the real section body with stubs and check the Flatpak calls.
: > "$tmp/actions.log"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u' "export ACTION_LOG=$tmp/actions.log"
    cat <<'STUBS'
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
log()    { printf 'LOG %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
ensure_flatpak() { printf 'ENSURE_FLATPAK\n' >> "$ACTION_LOG"; }
flatpak() { printf 'FLATPAK %s\n' "$*" >> "$ACTION_LOG"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_openxplorer'
} > "$tmp/harness.sh"
bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_openxplorer failed under stubs'

grep -Fq 'ENSURE_FLATPAK' "$tmp/actions.log" ||
    fail 'section_openxplorer must ensure Flatpak/Flathub'
grep -Fq 'FLATPAK install -y --noninteractive https://openxplorer.app/openxplorer.flatpakref' "$tmp/actions.log" ||
    fail 'section_openxplorer must install the signed flatpakref'
grep -Fq 'WARN ' "$tmp/actions.log" ||
    fail 'section_openxplorer must warn about its own Flatpak remote'
grep -Fq 'not Flathub' "$tmp/actions.log" ||
    fail 'warning must explain the remote is not Flathub'

echo 'PASS: openxplorer is an opt-in signed-Flatpak section that leaves defaults alone'
