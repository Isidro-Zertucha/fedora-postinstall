#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}
assert_not_contains() {
    ! grep -Fq -- "$2" "$1" || fail "did not expect '$2' in $1"
}

# gametweaks installs ProtonPlus and then enables its boot-time updates.
assert_contains "$SCRIPT" 'protonplus_enable_boot_updates() {'
assert_contains "$SCRIPT" 'step_soft "ProtonPlus: update tools on boot" protonplus_enable_boot_updates'
assert_contains "$SCRIPT" 'flatpak run --command=gsettings com.vysp3r.ProtonPlus'
assert_contains "$SCRIPT" 'set com.vysp3r.ProtonPlus.State check-updates-on-boot true'
assert_contains "$SCRIPT" 'ExecStart=/usr/bin/flatpak run com.vysp3r.ProtonPlus update all'
assert_contains "$SCRIPT" 'OnBootSec=1min'
assert_contains "$SCRIPT" 'systemctl --user daemon-reload'
assert_contains "$SCRIPT" 'systemctl --user enable protonplus.timer'
assert_contains "$SCRIPT" 'systemctl --user restart protonplus.timer'
assert_contains "$README" 'ProtonPlus'

awk '/^section_gametweaks\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$TMP/gametweaks.sh"
install_line=$(grep -nF 'flatpak install -y --noninteractive flathub com.vysp3r.ProtonPlus' \
    "$TMP/gametweaks.sh" | cut -d: -f1)
enable_line=$(grep -nF 'protonplus_enable_boot_updates' "$TMP/gametweaks.sh" | cut -d: -f1)
[[ -n "$install_line" && -n "$enable_line" && "$enable_line" -gt "$install_line" ]] ||
    fail 'ProtonPlus boot updates must be configured after installing ProtonPlus'

# Run the extracted helper against stubs so the GSettings write, generated
# systemd units and fallback wants symlink are exercised without touching the
# real user session.
awk '/^protonplus_enable_boot_updates\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$TMP/helper.sh"
[[ -s "$TMP/helper.sh" ]] || fail 'could not extract protonplus_enable_boot_updates'

mkdir -p "$TMP/bin" "$TMP/home"
cat > "$TMP/bin/runuser" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == -u ]]; then shift 2; fi
if [[ "${1:-}" == -- ]]; then shift; fi
exec "$@"
STUB
cat > "$TMP/bin/id" <<'STUB'
#!/usr/bin/env bash
if [[ "${1:-}" == -u ]]; then printf '424242\n'; exit 0; fi
exec /usr/bin/id "$@"
STUB
cat > "$TMP/bin/flatpak" <<'STUB'
#!/usr/bin/env bash
printf 'flatpak %s\n' "$*" >> "$ACTION_LOG"
case "$*" in
    *"get com.vysp3r.ProtonPlus.State background-updates-frequency"*)
        printf '%s\n' "${BG_FREQ:-'1h'}" ;;
    *"get com.vysp3r.ProtonPlus.State background-updates"*)
        printf '%s\n' "${BG_UPDATES:-false}" ;;
esac
STUB
cat > "$TMP/bin/systemctl" <<'STUB'
#!/usr/bin/env bash
printf 'systemctl %s\n' "$*" >> "$ACTION_LOG"
STUB
chmod +x "$TMP/bin"/*

export PATH="$TMP/bin:$PATH"
export ACTION_LOG="$TMP/actions.log"
REAL_USER=testuser
REAL_HOME="$TMP/home"
mkdir -p "$REAL_HOME"
source "$TMP/helper.sh"

# Default: boot updates enabled, background updates left off.
: > "$ACTION_LOG"
export BG_UPDATES=false BG_FREQ="'1h'"
protonplus_enable_boot_updates ||
    fail 'helper failed with default background updates'
assert_contains "$ACTION_LOG" 'flatpak run --command=gsettings com.vysp3r.ProtonPlus set com.vysp3r.ProtonPlus.State check-updates-on-boot true'
service="$REAL_HOME/.config/systemd/user/protonplus.service"
timer="$REAL_HOME/.config/systemd/user/protonplus.timer"
wants="$REAL_HOME/.config/systemd/user/timers.target.wants/protonplus.timer"
[[ -f "$service" && -f "$timer" ]] || fail 'helper did not write ProtonPlus systemd units'
assert_contains "$service" 'Type=oneshot'
assert_contains "$service" 'ExecStart=/usr/bin/flatpak run com.vysp3r.ProtonPlus update all'
assert_contains "$timer" 'OnBootSec=1min'
assert_contains "$timer" 'Persistent=true'
assert_contains "$timer" 'WantedBy=timers.target'
assert_not_contains "$timer" 'OnUnitActiveSec'
[[ -L "$wants" && "$(readlink -f "$wants")" == "$(readlink -f "$timer")" ]] ||
    fail 'helper did not link the timer into timers.target.wants'

# Existing background-update preference must survive: the timer gets its
# matching interval rather than being clobbered with boot-only updates.
rm -rf "$REAL_HOME/.config"
: > "$ACTION_LOG"
export BG_UPDATES=true BG_FREQ="'6h'"
protonplus_enable_boot_updates ||
    fail 'helper failed with background updates enabled'
assert_contains "$timer" 'OnUnitActiveSec=6h'
protonplus_enable_boot_updates || fail 'helper must be safe to re-run'
assert_contains "$timer" 'OnUnitActiveSec=6h'

echo 'PASS: ProtonPlus installs with boot-time tool updates enabled'
