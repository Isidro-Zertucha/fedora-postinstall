#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# Static contract: opt-in, native tarball, no Chromium/WebHID dependency.
assert_contains "$SCRIPT" 'section_openmouse() {'
assert_contains "$SCRIPT" '[openmouse]="OpenMouse Desktop — native DPI/polling/buttons/LEDs for 100+ mice"'
assert_contains "$SCRIPT" 'install_latest_github_tarball_user "OpenMouse-Project/Desktop"'
assert_contains "$SCRIPT" '"openmouse-desktop-linux-x86_64.tar.gz"'
assert_contains "$SCRIPT" '"$REAL_HOME/.local/share/openmouse-desktop/openmouse-desktop"'
if grep -Eq '^DEFAULT_SECTIONS=.*openmouse' "$SCRIPT"; then
    fail 'openmouse must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*openmouse' "$SCRIPT"; then
    fail 'openmouse must be an optional section'
fi
assert_contains "$SCRIPT" '"privacy base codecs nvidia snapper virt automount battery legion asus peripherals openmouse gametweaks tailscale protonvpn"'
assert_contains "$README" '| `openmouse`'
assert_contains "$README" 'OpenMouse Desktop'
assert_contains "$README" 'no Chromium/WebHID'

# Behaviour: run the section against stubs and inspect what it would install.
# The body is delimited by the next section because the embedded udev helper
# has column-0 closing braces of its own.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"
export DUMP_DIR="$tmp/dump"
mkdir -p "$DUMP_DIR"
: > "$ACTION_LOG"

awk '/^section_openmouse\(\) \{/ { p=1 } /^section_wine\(\) \{/ { p=0 } p' \
    "$SCRIPT" > "$tmp/section.sh"
grep -Fq 'section_openmouse() {' "$tmp/section.sh" ||
    fail 'could not extract section_openmouse'

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'REAL_USER=%q\n' "$(id -un)"
    printf 'REAL_HOME=%q\n' "$tmp/home"
    printf 'ACTION_LOG=%q\n' "$ACTION_LOG"
    printf 'DUMP_DIR=%q\n' "$DUMP_DIR"
    cat <<'STUBS'
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { :; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
log()    { :; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
dnf()    { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
ln()     { printf 'LN %s\n' "$*" >> "$ACTION_LOG"; }
udevadm() { printf 'UDEVADM %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc=$1; shift
    printf 'STEP %s :: %s\n' "$desc" "$*" >> "$ACTION_LOG"
    if ! "$@" >> "$ACTION_LOG" 2>&1; then
        printf 'ERR step %s\n' "$desc" >> "$ACTION_LOG"
    fi
}
step_soft() {
    local desc=$1; shift
    printf 'SOFT %s :: %s\n' "$desc" "$*" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1 || true
}
install() {
    printf 'INSTALL %s\n' "$*" >> "$ACTION_LOG"
    local dst=${!#}
    local src
    for src in "$@"; do
        if [[ -f "$src" ]]; then
            cp "$src" "$DUMP_DIR/$(basename "$dst")"
            break
        fi
    done
}
install_latest_github_tarball_user() {
    printf 'TARBALL %s\n' "$*" >> "$ACTION_LOG"
    local target=${3:?}
    mkdir -p "$target"
    printf '#!/bin/sh\n' > "$target/openmouse-desktop"
    chmod +x "$target/openmouse-desktop"
    : > "$target/openmouse-app-icon.png"
}
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_openmouse'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_openmouse failed'

assert_contains "$ACTION_LOG" 'DNF -y install systemd-libs libxkbcommon libxkbcommon-x11 libxcb libwayland-client vulkan-loader polkit curl tar'
assert_contains "$ACTION_LOG" "TARBALL OpenMouse-Project/Desktop openmouse-desktop-linux-x86_64.tar.gz $tmp/home/.local/share/openmouse-desktop"
assert_contains "$ACTION_LOG" "LN -sfn $tmp/home/.local/share/openmouse-desktop/openmouse-desktop $tmp/home/.local/bin/openmouse-desktop"
assert_contains "$ACTION_LOG" 'UDEVADM control --reload-rules'
assert_contains "$ACTION_LOG" 'UDEVADM trigger --subsystem-match=hidraw --action=change'
assert_contains "$ACTION_LOG" 'UDEVADM settle --timeout=5'
assert_contains "$ACTION_LOG" 'Autostart is off by default'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "OpenMouse integration failed: $(cat "$ACTION_LOG")"
fi

[[ -f "$DUMP_DIR/openmouse-desktop-is-mouse" ]] || fail 'udev helper was not installed'
assert_contains "$DUMP_DIR/openmouse-desktop-is-mouse" '#!/bin/sh'
assert_contains "$DUMP_DIR/openmouse-desktop-is-mouse" 'is_mouse_descriptor'
assert_contains "$DUMP_DIR/openmouse-desktop-is-mouse" '65538'

[[ -f "$DUMP_DIR/69-openmouse-desktop.rules" ]] || fail 'udev rule was not installed'
assert_contains "$DUMP_DIR/69-openmouse-desktop.rules" 'TAG+="uaccess"'
assert_contains "$DUMP_DIR/69-openmouse-desktop.rules" 'PROGRAM="/bin/sh /etc/udev/openmouse-desktop-is-mouse %S%p"'

[[ -f "$DUMP_DIR/app.openmouse.desktop.desktop" ]] || fail 'desktop entry was not installed'
assert_contains "$DUMP_DIR/app.openmouse.desktop.desktop" "Exec=\"$tmp/home/.local/share/openmouse-desktop/openmouse-desktop\""
assert_contains "$DUMP_DIR/app.openmouse.desktop.desktop" "Icon=$tmp/home/.local/share/openmouse-desktop/openmouse-app-icon.png"
assert_contains "$DUMP_DIR/app.openmouse.desktop.desktop" 'Name=OpenMouse Desktop'
assert_contains "$DUMP_DIR/app.openmouse.desktop.desktop" 'Categories=Utility;Settings;HardwareSettings;'

echo 'PASS: OpenMouse Desktop tarball, command link, udev rule and menu entry'
