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

# Neutron is an opt-in Media & creativity section: install only Collider from
# its official GitHub release (SHA-256 verified) plus prerequisites. It never
# runs upstream's remote setup script and never bundles Adobe software.
assert_contains "$SCRIPT" 'section_neutron() {'
assert_contains "$SCRIPT" '[neutron]="Neutron/Collider — run your licensed Adobe CC apps on Linux (BETA; Wayland + GPU; own Adobe subscription)"'
assert_contains "$SCRIPT" '"vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft hyperframes drift audacity blender drawio upscayl photos opencodesign artcraft neutron"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]neutron([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'neutron must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*neutron' "$SCRIPT"; then
    fail 'neutron must not be a default section'
fi
assert_contains "$SCRIPT" '[neutron]="BETA Wine-based compatibility layer for Adobe CC'
assert_contains "$README" '| `neutron`'
assert_contains "$README" 'Adobe Creative Cloud'
assert_contains "$README" 'no Adobe software'
assert_contains "$README" 'Wayland'
assert_contains "$README" 'neutronproject.org'

section=$(awk -v start="section_neutron() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_neutron'

for forbidden in 'curl -fsSL' '| bash' '| sh' 'neutron setup' 'apt install' 'winehq'; do
    assert_not_contains <(printf '%s\n' "$section") "$forbidden"
done
assert_contains <(printf '%s\n' "$section") 'Nico-LaFoucate/Collider'
assert_contains <(printf '%s\n' "$section") '-x86_64.AppImage'
assert_contains <(printf '%s\n' "$section") 'install_latest_github_appimage_user'
assert_contains <(printf '%s\n' "$section") 'cabextract'
assert_contains <(printf '%s\n' "$section") 'glibc.i686'
assert_contains <(printf '%s\n' "$section") 'your own legally licensed Adobe CC subscription'
assert_contains <(printf '%s\n' "$section") 'fake copy on GitHub distributes malware'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'ACTION_LOG=%q\n' "$ACTION_LOG"
    cat <<'STUBS'
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
step_soft() {
    local desc="$1"; shift
    printf 'STEP_SOFT %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
dnf() { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
has_amd_gpu() { return 1; }
has_intel_gpu() { return 1; }
install_latest_github_appimage_user() {
    printf 'APPIMAGE %s\n' "$*" >> "$ACTION_LOG"
}
REAL_USER="$(id -un)"
STUBS
    printf 'REAL_HOME=%q\n' "$tmp/home"
    mkdir -p "$tmp/home/.local/bin"
    cat "$tmp/section.sh"
    printf '%s\n' 'FAILED_STEPS=()' 'section_neutron' \
        'printf "FAILED=%s\n" "${#FAILED_STEPS[@]}" >> "$ACTION_LOG"'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_neutron failed under stubs'
assert_contains "$ACTION_LOG" 'DNF -y install python3 cabextract fuse fuse-libs glibc.i686'
assert_contains "$ACTION_LOG" "APPIMAGE Nico-LaFoucate/Collider -x86_64.AppImage $tmp/home/AppImages/Collider.AppImage"
assert_contains "$ACTION_LOG" 'WARN Neutron is BETA'
assert_contains "$ACTION_LOG" 'FAILED=0'
[[ -L "$tmp/home/.local/bin/collider" ]] || fail 'collider link was not created'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_neutron reported an error: $(cat "$ACTION_LOG")"
fi

echo 'PASS: Neutron/Collider installs the verified AppImage with clear beta/Adobe requirements'
