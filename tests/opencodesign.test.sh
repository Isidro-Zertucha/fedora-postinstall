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

# Open CoDesign is opt-in Media & creativity: latest GitHub x86_64 RPM with
# release-API SHA-256 verification, no vendor repo and no fake Flathub ID.
assert_contains "$SCRIPT" 'section_opencodesign() {'
assert_contains "$SCRIPT" 'install_latest_github_rpm "OpenCoworkAI/open-codesign" "-x64.rpm" "open-codesign.rpm"'
assert_contains "$SCRIPT" '[opencodesign]="Open CoDesign — local-first AI design workbench (latest RPM, SHA-256 verified)"'
assert_contains "$SCRIPT" '"vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft hyperframes drift audacity blender drawio upscayl photos opencodesign artcraft neutron"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]opencodesign([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'opencodesign must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*opencodesign' "$SCRIPT"; then
    fail 'opencodesign must not be a default section'
fi
assert_contains "$README" '| `opencodesign`'
assert_contains "$README" 'Open CoDesign'
assert_contains "$README" 'Flathub publication is deferred'
assert_contains "$README" 'unsigned'

section=$(awk -v start="section_opencodesign() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_opencodesign'
for forbidden in 'flatpak install' 'curl -fsSL' '| bash' 'rpm --import'; do
    assert_not_contains <(printf '%s\n' "$section") "$forbidden"
done
assert_contains <(printf '%s\n' "$section") 'ok "$UPDATE_NOTICE"'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<'STUBS'
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
install_latest_github_rpm() {
    printf 'RPM %s\n' "$*" >> "$ACTION_LOG"
}
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_opencodesign'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_opencodesign failed under stubs'
assert_contains "$ACTION_LOG" 'RPM OpenCoworkAI/open-codesign -x64.rpm open-codesign.rpm'
assert_contains "$ACTION_LOG" 'OK update-all does not refresh this app'
assert_contains "$ACTION_LOG" 'WARN Open CoDesign'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_opencodesign reported an error: $(cat "$ACTION_LOG")"
fi

echo 'PASS: Open CoDesign installs the verified latest RPM as an opt-in section'
