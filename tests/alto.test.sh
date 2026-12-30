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

# Alto is an opt-in Productivity app, installed from the latest official RPM
# with the release-API SHA-256 digest verified before dnf sees it.
assert_contains "$SCRIPT" 'section_alto() {'
assert_contains "$SCRIPT" '[alto]="Alto — two-way cloud folder sync for Google Drive, OneDrive, Dropbox & more (latest RPM)"'
assert_contains "$SCRIPT" '"discord telegram whatsapp slack quoth foliate pdfcraft newsflash browser localsend freefilesync syncthing alto onlyoffice morrow"'
if grep -Eq '^DEFAULT_SECTIONS=.*alto' "$SCRIPT"; then
    fail 'alto must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]alto([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'alto must be an optional section'
fi
assert_contains "$SCRIPT" 'install_latest_github_rpm "hwittenborn/alto" ".x86_64.rpm" "alto.rpm"'
assert_contains "$README" '| `alto`'
assert_contains "$README" 'two-way folder sync'
assert_contains "$README" 'Google Drive, Dropbox, OneDrive'
assert_contains "$README" 'sudo snap remove alto'

# The section body must not auto-remove an older Snap install: it only warns
# with the exact manual command, following the post-install safety rule.
section=$(awk '/^section_alto\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_alto'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"
assert_contains "$tmp/section.sh" 'sudo snap remove alto'
if grep -Eq '^[[:space:]]*(sudo[[:space:]]+)?snap[[:space:]]+remove' "$tmp/section.sh"; then
    fail 'section_alto must not remove an existing Snap automatically'
fi

# Behaviour: run the real section body against stubs. `snap` is a shell
# function so command -v sees it, and only `snap list alto` is queried.
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"

make_harness() {
    local out=$1
    {
        printf '%s\n' '#!/usr/bin/env bash' 'set -u'
        cat <<STUBS
REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { :; }
log()    { :; }
err()    { printf 'ERR %s\n' "\$*" >> "\$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "\$*" >> "\$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "\$*" >> "\$ACTION_LOG"; }
step() {
    local desc="\$1"; shift
    printf 'STEP %s\n' "\$desc" >> "\$ACTION_LOG"
    "\$@" >> "\$ACTION_LOG" 2>&1
}
install_latest_github_rpm() {
    printf 'RPM %s\n' "\$*" >> "\$ACTION_LOG"
}
snap() {
    printf 'SNAP %s\n' "\$*" >> "\$ACTION_LOG"
    if [[ "\$1" == list && "\$2" == alto ]]; then
        [[ "\${SNAP_HAS_ALTO:-0}" == 1 ]] && return 0
    fi
    return 1
}
STUBS
        cat "$tmp/section.sh"
        printf '%s\n' 'section_alto'
    } > "$out"
}
make_harness "$tmp/harness.sh"

# Fresh machine: installs the verified RPM and does not mention Snap removal.
: > "$ACTION_LOG"
SNAP_HAS_ALTO=0 bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_alto failed without snap'
assert_contains "$ACTION_LOG" 'RPM hwittenborn/alto .x86_64.rpm alto.rpm'
assert_contains "$ACTION_LOG" 'SNAP list alto'
assert_contains "$ACTION_LOG" 'OK update-all does not refresh this app'
assert_not_contains "$ACTION_LOG" 'WARN '
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_alto reported an error: $(cat "$ACTION_LOG")"
fi

# Existing Snap install: warns with the exact manual removal command, still
# installs the RPM, and never calls snap remove itself.
: > "$ACTION_LOG"
SNAP_HAS_ALTO=1 bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_alto failed with snap present'
assert_contains "$ACTION_LOG" 'WARN Alto is also installed as a Snap.'
assert_contains "$ACTION_LOG" 'sudo snap remove alto'
assert_contains "$ACTION_LOG" 'RPM hwittenborn/alto .x86_64.rpm alto.rpm'
if grep -Eq '^SNAP .*remove' "$ACTION_LOG"; then
    fail 'section_alto must not call snap remove automatically'
fi

echo 'PASS: Alto installs the verified latest RPM and only warns about an old Snap'
