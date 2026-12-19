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
    if grep -Fq -- "$2" "$1"; then fail "unexpected '$2' in $1"; fi
}

# Printing is a whole missing category on a fresh Fedora: opt-in, not implicit.
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]printing([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'printing must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*\bprinting\b' "$SCRIPT"; then
    fail 'printing must not run by default'
fi
assert_contains "$SCRIPT" 'section_printing() {'
assert_contains "$SCRIPT" '[printing]="CUPS printers + AirScan scanners (IPP/eSCL), with a GUI for each"'
# The picker must place it with the other hardware sections.
assert_contains "$SCRIPT" '"nvidia automount battery legion asus solaar piper openrgb input-remapper openmouse printing"'

# Driverless only: no PPD, no vendor driver, nothing to rebuild on a CUPS bump.
assert_contains "$SCRIPT" 'dnf -y install cups cups-filters ipp-usb'
assert_contains "$SCRIPT" 'dnf -y install sane-backends sane-airscan'
assert_contains "$SCRIPT" 'plasma-print-manager skanlite'
assert_contains "$SCRIPT" 'system-config-printer simple-scan'
# Both sockets are how discovery and on-demand start actually work.
assert_contains "$SCRIPT" 'systemctl enable --now cups.socket'
assert_contains "$SCRIPT" 'systemctl enable --now avahi-daemon.socket'
# mDNS discovery is useless if the firewall drops it (Fedora blocks mdns by default).
assert_contains "$SCRIPT" 'firewall-cmd --permanent --add-service=mdns'
assert_contains "$SCRIPT" 'firewall-cmd --reload'
# A vendor PPD stack would defeat the point of the section.
assert_not_contains "$SCRIPT" 'sane-backends-drivers-scanners'
assert_not_contains "$SCRIPT" 'gutenprint'

assert_contains "$README" '| `printing`'
assert_contains "$README" 'no vendor drivers'

# Behaviour: extract the section and run it against stubs, once per desktop
# branch, so the KDE/GNOME split and the exact dnf arguments stay verified.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"

awk '/^section_printing\(\) \{/ { p=1 } /^section_gametweaks\(\) \{/ { p=0 } p' \
    "$SCRIPT" > "$tmp/section.sh"
grep -Fq 'section_printing() {' "$tmp/section.sh" ||
    fail 'could not extract section_printing'

run_section() {
    local kde=$1
    : > "$ACTION_LOG"
    {
        printf '%s\n' '#!/usr/bin/env bash' 'set -u'
        printf 'ACTION_LOG=%q\n' "$ACTION_LOG"
        printf 'has_kde() { return %d; }\n' "$(( kde == 1 ? 0 : 1 ))"
        cat <<'STUBS'
header() { :; }
log()    { :; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
dnf()    { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
systemctl() { printf 'SYSTEMCTL %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc=$1; shift
    printf 'STEP %s :: %s\n' "$desc" "$*" >> "$ACTION_LOG"
    if ! "$@" >> "$ACTION_LOG" 2>&1; then
        printf 'ERR step %s\n' "$desc" >> "$ACTION_LOG"
    fi
}
STUBS
        cat "$tmp/section.sh"
        printf '%s\n' 'section_printing'
    } > "$tmp/harness.sh"

    bash "$tmp/harness.sh" >/dev/null 2>&1 || fail "section_printing failed (kde=$kde)"
    if grep -Fq 'ERR ' "$ACTION_LOG"; then
        fail "printing step failed (kde=$kde): $(cat "$ACTION_LOG")"
    fi
}

run_section 1
assert_contains "$ACTION_LOG" 'DNF -y install cups cups-filters ipp-usb'
assert_contains "$ACTION_LOG" 'DNF -y install sane-backends sane-airscan'
assert_contains "$ACTION_LOG" 'DNF -y install plasma-print-manager skanlite'
assert_not_contains "$ACTION_LOG" 'system-config-printer'
assert_contains "$ACTION_LOG" 'SYSTEMCTL enable --now cups.socket'
assert_contains "$ACTION_LOG" 'SYSTEMCTL enable --now avahi-daemon.socket'

run_section 0
assert_contains "$ACTION_LOG" 'DNF -y install system-config-printer simple-scan'
assert_not_contains "$ACTION_LOG" 'plasma-print-manager'
assert_not_contains "$ACTION_LOG" 'skanlite'

echo 'PASS: printing installs driverless CUPS/SANE with a desktop-matched GUI'
