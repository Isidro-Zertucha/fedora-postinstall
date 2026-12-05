#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

bash -n "$SCRIPT" || fail 'script has a bash syntax error'

# The hook is generic: it must be installed by the always-on base section, and
# again by the laptop sections so --only asus / --only legion still fixes the
# panel and keyboard light.
assert_contains "$SCRIPT" 'install_backlight_restore_hook() {'
assert_contains "$SCRIPT" '/usr/lib/systemd/system-sleep/50-backlight-restore'
assert_contains "$SCRIPT" 'BACKLIGHT_SYSFS_ROOT'
assert_contains "$SCRIPT" 'BACKLIGHT_STATE_DIR'
assert_contains "$SCRIPT" 'chmod 0755 "$hook"'

base_section=$(awk '/^section_base\(\) \{/{f=1} f{print} f&&/^}$/{exit}' "$SCRIPT")
grep -q 'install_backlight_restore_hook' <<<"$base_section" ||
    fail 'section_base must install the backlight restore hook'

asus_section=$(awk '/^section_asus\(\) \{/{f=1} f{print} f&&/^}$/{exit}' "$SCRIPT")
grep -q 'install_backlight_restore_hook' <<<"$asus_section" ||
    fail 'section_asus must install the backlight restore hook'

legion_section=$(awk '/^section_legion\(\) \{/{f=1} f{print} f&&/^}$/{exit}' "$SCRIPT")
grep -q 'install_backlight_restore_hook' <<<"$legion_section" ||
    fail 'section_legion must install the backlight restore hook'

# README must explain the behaviour, including the manual recovery path.
assert_contains "$README" 'backlight'
assert_contains "$README" 'suspend'
assert_contains "$README" '50-backlight-restore'
assert_contains "$README" 'Fast Startup'
assert_contains "$README" 'Armoury Crate'
assert_contains "$README" 'Dual-boot'

# ---- Behavioural check of the extracted sleep hook ------------------------
hook=$(mktemp)
tmp=$(mktemp -d)
trap 'rm -f "$hook"; rm -rf "$tmp"' EXIT
awk "/<<'BACKLIGHT'/{f=1;next} /^BACKLIGHT\$/{f=0} f" "$SCRIPT" >"$hook"
[[ -s "$hook" ]] || fail 'BACKLIGHT heredoc is empty'

mkdir -p "$tmp/sys/class/backlight/bl0" \
         "$tmp/sys/class/leds/asus::kbd_backlight" \
         "$tmp/sys/class/leds/input3::capslock"
printf '200\n' >"$tmp/sys/class/backlight/bl0/max_brightness"
printf '137\n' >"$tmp/sys/class/backlight/bl0/brightness"
printf '3\n' >"$tmp/sys/class/leds/asus::kbd_backlight/max_brightness"
printf '2\n' >"$tmp/sys/class/leds/asus::kbd_backlight/brightness"
printf '1\n' >"$tmp/sys/class/leds/input3::capslock/brightness"

run_hook() {
    BACKLIGHT_SYSFS_ROOT="$tmp/sys" BACKLIGHT_STATE_DIR="$tmp/state" \
        bash "$hook" "$@"
}

# Suspend: save the real values, let the firmware reset both to minimum, then
# resume and check they came back. A non-keyboard LED must be left alone.
run_hook pre suspend
[[ -f "$tmp/state/backlight-bl0" ]] || fail 'pre did not save the panel backlight'
[[ -f "$tmp/state/led-asus::kbd_backlight" ]] || fail 'pre did not save the keyboard backlight'
[[ ! -e "$tmp/state/led-input3::capslock" ]] || fail 'pre must ignore non-keyboard LEDs'

printf '1\n' >"$tmp/sys/class/backlight/bl0/brightness"
printf '0\n' >"$tmp/sys/class/leds/asus::kbd_backlight/brightness"
printf '0\n' >"$tmp/sys/class/leds/input3::capslock/brightness"

run_hook post suspend
[[ $(cat "$tmp/sys/class/backlight/bl0/brightness") == 137 ]] ||
    fail 'post did not restore the panel backlight'
[[ $(cat "$tmp/sys/class/leds/asus::kbd_backlight/brightness") == 2 ]] ||
    fail 'post did not restore the keyboard backlight'
[[ $(cat "$tmp/sys/class/leds/input3::capslock/brightness") == 0 ]] ||
    fail 'post must not touch a non-keyboard LED'
[[ ! -e "$tmp/state" ]] || fail 'post must remove its state directory'

# Hibernate uses the same pre/post arguments; the hook must not special-case
# the sleep type, or hibernate would keep the firmware minimum.
run_hook pre hibernate
printf '1\n' >"$tmp/sys/class/backlight/bl0/brightness"
run_hook post hibernate
[[ $(cat "$tmp/sys/class/backlight/bl0/brightness") == 137 ]] ||
    fail 'post hibernate did not restore the panel backlight'

# A post without a matching pre (hook installed while the machine was already
# asleep, or a failed pre) must be a no-op instead of writing stale data.
printf '55\n' >"$tmp/sys/class/backlight/bl0/brightness"
run_hook post suspend
[[ $(cat "$tmp/sys/class/backlight/bl0/brightness") == 55 ]] ||
    fail 'post without saved state must not change brightness'

# No backlight/LED devices on a desktop: pre and post must still exit cleanly.
mkdir -p "$tmp/empty/sys/class"
run_hook_empty() {
    BACKLIGHT_SYSFS_ROOT="$tmp/empty/sys" BACKLIGHT_STATE_DIR="$tmp/empty/state" \
        bash "$hook" "$@"
}
run_hook_empty pre suspend
run_hook_empty post suspend

echo 'PASS: backlight restore hook'
