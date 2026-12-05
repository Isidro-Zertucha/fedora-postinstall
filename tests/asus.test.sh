#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# bash -n first: a broken heredoc here silently nukes every later section.
bash -n "$SCRIPT" || fail 'script has a bash syntax error'

assert_contains "$SCRIPT" 'section_asus() {'
assert_contains "$SCRIPT" 'lukenukem/asus-linux'
assert_contains "$SCRIPT" 'dnf -y install asusctl supergfxctl asusctl-rog-gui'
assert_contains "$SCRIPT" 'systemctl enable --now asusd'

# The GUI is part of asusctl's own source package, so it must be installed
# alongside the CLI instead of left as a follow-up the user has to discover.
assert_contains "$SCRIPT" 'copr_enable_guarded lukenukem/asus-linux asusctl supergfxctl asusctl-rog-gui'
assert_contains "$SCRIPT" 'rog-control-center'

# On TUF laptops asusd restores the Aura effect at boot but leaves the LED
# brightness at the firmware default (0 = off). The section must notice the LED,
# turn it on now, and persist it with a udev rule.
if ! grep -Eq '^[[:space:]]*[^#]*asus::kbd_backlight' "$SCRIPT"; then
    fail 'the ASUS section must detect /sys/class/leds/asus::kbd_backlight'
fi
assert_contains "$SCRIPT" '/etc/udev/rules.d/99-asus-kbd-backlight.rules'
assert_contains "$SCRIPT" 'asusctl leds set med'
assert_contains "$SCRIPT" 'asusctl aura effect'

# The firmware also resets the LED on resume, so the section must install the
# sleep hook that puts the user's level back (the boot rule cannot do that).
asus_section=$(awk '/^section_asus\(\) \{/{f=1} f{print} f&&/^}$/{exit}' "$SCRIPT")
grep -q 'install_backlight_restore_hook' <<<"$asus_section" ||
    fail 'section_asus must install the backlight restore hook'

rule=$(awk "/<<'ASUSKBD'/{f=1;next} /^ASUSKBD\$/{f=0} f" "$SCRIPT") ||
    fail 'could not extract the ASUSKBD heredoc'
[[ -n "$rule" ]] || fail 'ASUSKBD heredoc is empty'

grep -q 'ACTION=="add"' <<<"$rule" ||
    fail 'the udev rule must only run when the LED is added'
grep -q 'SUBSYSTEM=="leds"' <<<"$rule" ||
    fail 'the udev rule must match the leds subsystem'
grep -q 'KERNEL=="asus::kbd_backlight"' <<<"$rule" ||
    fail 'the udev rule must match only the ASUS keyboard backlight'
grep -q 'ATTR{brightness}="2"' <<<"$rule" ||
    fail 'the udev rule must restore the backlight brightness'
[[ $(grep -c '^[^#]' <<<"$rule") -eq 1 ]] ||
    fail 'the udev rule must be a single non-comment line'

# The README must say how to change it, not only that it exists.
assert_contains "$README" 'asusctl leds'
assert_contains "$README" 'rog-control-center'

echo 'PASS: ASUS section'
