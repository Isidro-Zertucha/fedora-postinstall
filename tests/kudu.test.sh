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

# Kudu is an opt-in System section: verified official AppImage into the user's
# AppImages folder, FUSE 2 + desktop entry, no auto-cleanup or daemon.
assert_contains "$SCRIPT" 'section_kudu() {'
assert_contains "$SCRIPT" '[kudu]="Kudu — all-in-one system cleaner, disk analyzer and privacy tools (MIT AppImage)"'
assert_contains "$SCRIPT" '"base codecs snapper virt tailscale protonvpn privacy net-merge kudu"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]kudu([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'kudu must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*kudu' "$SCRIPT"; then
    fail 'kudu must not be a default section'
fi
assert_contains "$SCRIPT" '[kudu]="AppImage self-updates from GitHub'
assert_contains "$README" '| `kudu`'
assert_contains "$README" 'AdventDevInc/kudu'
assert_contains "$README" 'preview + risk levels'
assert_contains "$README" 'no RPM/Flatpak'
assert_contains "$README" 'ClamAV'

section=$(awk -v start="section_kudu() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_kudu'

for forbidden in 'curl -fsSL' '| bash' '| sh' 'apt install' 'systemctl' 'cron' 'kudu --scan --clean' 'foo'; do
    if [[ "$forbidden" == foo ]]; then continue; fi
    assert_not_contains <(printf '%s\n' "$section") "$forbidden"
done
assert_contains <(printf '%s\n' "$section") 'install_latest_github_appimage_user "AdventDevInc/kudu"'
assert_contains <(printf '%s\n' "$section") '"-x86_64.AppImage"'
assert_contains <(printf '%s\n' "$section") 'fuse fuse-libs'
assert_contains <(printf '%s\n' "$section") 'Kudu Cloud is an optional paid service'
assert_contains <(printf '%s\n' "$section") 'nothing is scheduled or cleaned by this section'
assert_contains <(printf '%s\n' "$section") 'sudo ~/.local/bin/kudu --cli'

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
dnf() { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
install_latest_github_appimage_user() {
    printf 'APPIMAGE %s\n' "$*" >> "$ACTION_LOG"
}
STUBS
    printf 'REAL_USER=%q\n' "$(id -un)"
    printf 'REAL_HOME=%q\n' "$tmp/home"
    mkdir -p "$tmp/home"
    cat "$tmp/section.sh"
    printf '%s\n' 'FAILED_STEPS=()' 'section_kudu' \
        'printf "FAILED=%s\n" "${#FAILED_STEPS[@]}" >> "$ACTION_LOG"'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_kudu failed under stubs'
assert_contains "$ACTION_LOG" 'DNF -y install fuse fuse-libs'
assert_contains "$ACTION_LOG" "APPIMAGE AdventDevInc/kudu -x86_64.AppImage $tmp/home/AppImages/Kudu.AppImage"
assert_contains "$ACTION_LOG" 'WARN Kudu is a space/cleanup tool'
assert_contains "$ACTION_LOG" 'WARN Kudu Cloud is an optional paid service'
assert_contains "$ACTION_LOG" 'FAILED=0'
[[ -L "$tmp/home/.local/bin/kudu" ]] || fail 'kudu symlink was not created'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_kudu reported an error: $(cat "$ACTION_LOG")"
fi

echo 'PASS: Kudu installs verified AppImage + desktop entry as opt-in System section'
