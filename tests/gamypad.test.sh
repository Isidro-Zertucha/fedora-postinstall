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

# Gamypad is an opt-in Gaming section: Linux AppImage + phone APK + uinput rule.
assert_contains "$SCRIPT" 'section_gamypad() {'
assert_contains "$SCRIPT" '[gamypad]="Gamypad — Android phone as a virtual Xbox 360 controller (AppImage + phone APK)"'
assert_contains "$SCRIPT" '"steam gametweaks heroic aurora heronite fastclient fullsteam nexus anvildroid gamypad"'
if grep -Eq '^DEFAULT_SECTIONS=.*gamypad' "$SCRIPT"; then
    fail 'gamypad must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*gamypad' "$SCRIPT"; then
    fail 'gamypad must be an optional section'
fi
assert_contains "$SCRIPT" 'install_latest_github_file_user() ('
assert_contains "$SCRIPT" 'install_latest_github_appimage_user "abhijeetsagr-g/gamypad" "-x86_64.AppImage"'
assert_contains "$SCRIPT" 'install_latest_github_file_user "abhijeetsagr-g/gamypad" "Gamypad-Android-*.apk"'
assert_contains "$SCRIPT" 'MODE="0660", TAG+="uaccess"'
assert_contains "$README" '| `gamypad`'
assert_contains "$README" 'virtual Xbox 360 controller'
assert_contains "$README" 'Gamypad-Android.apk'

# The APK helper must verify the release API digest before installing.
helper=$(awk '/^install_latest_github_file_user\(\) \(/ { p=1 } p { print } p && /^\)$/ { exit }' "$SCRIPT")
[[ -n "$helper" ]] || fail 'could not extract install_latest_github_file_user'
grep -Fq 'latest_github_asset "$repo" "$suffix"' <<<"$helper" ||
    fail 'APK helper must resolve the latest release asset'
grep -Fq 'sha256sum -c -' <<<"$helper" ||
    fail 'APK helper must verify SHA-256'
grep -Fq 'install -D -o "$REAL_USER" -g "$group" -m 0644 "$file" "$target"' <<<"$helper" ||
    fail 'APK helper must install user-owned into the target path'

# Functional check with stubbed GitHub helpers and redirected /etc paths.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"
mkdir -p "$tmp/etc"

awk '/^section_gamypad\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" |
    sed -e "s#/etc/udev/rules.d#$tmp/etc/udev/rules.d#g" \
        -e "s#/etc/modules-load.d#$tmp/etc/modules-load.d#g" > "$tmp/section.sh"
[[ -s "$tmp/section.sh" ]] || fail 'could not extract section_gamypad'
if grep -Eq 'curl[^|]*\|[[:space:]]*(ba)?sh' "$tmp/section.sh"; then
    fail 'gamypad must not pipe a remote script into a shell'
fi

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<STUBS
REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { :; }
warn()   { printf 'WARN %s\n' "\$*" >> "\$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "\$*" >> "\$ACTION_LOG"; }
log()    { :; }
ok()     { printf 'OK %s\n' "\$*" >> "\$ACTION_LOG"; }
dnf()    { printf 'DNF %s\n' "\$*" >> "\$ACTION_LOG"; }
modprobe() { printf 'MODPROBE %s\n' "\$*" >> "\$ACTION_LOG"; }
step()   {
    local desc="\$1"; shift
    printf 'STEP %s\n' "\$desc" >> "\$ACTION_LOG"
    "\$@" >> "\$ACTION_LOG" 2>&1
}
step_soft() { printf 'SOFT %s\n' "\$1" >> "\$ACTION_LOG"; }
install_latest_github_appimage_user() {
    printf 'APPIMAGE %s\n' "\$*" >> "\$ACTION_LOG"
}
install_latest_github_file_user() {
    printf 'FILE %s\n' "\$*" >> "\$ACTION_LOG"
}
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_gamypad'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_gamypad failed'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "gamypad section reported an error: $(cat "$ACTION_LOG")"
fi
assert_contains "$ACTION_LOG" 'APPIMAGE abhijeetsagr-g/gamypad -x86_64.AppImage'
assert_contains "$ACTION_LOG" 'FILE abhijeetsagr-g/gamypad Gamypad-Android-*.apk'
assert_contains "$ACTION_LOG" 'WARN Gamypad creates a virtual gamepad'
assert_contains "$ACTION_LOG" 'SOFT Load uinput module'
assert_contains "$ACTION_LOG" 'SOFT Reload udev rules for /dev/uinput'

desktop="$tmp/home/.local/share/applications/gamypad.desktop"
[[ -f "$desktop" ]] || fail 'Gamypad desktop entry was not installed'
grep -Fq "Exec=$tmp/home/AppImages/Gamypad.AppImage" "$desktop" ||
    fail 'desktop entry must exec the installed AppImage'
[[ -L "$tmp/home/.local/bin/gamypad" ]] || fail 'gamypad command link was not created'
[[ "$(readlink "$tmp/home/.local/bin/gamypad")" == "$tmp/home/AppImages/Gamypad.AppImage" ]] ||
    fail 'gamypad command link must point at the installed AppImage'
rule="$tmp/etc/udev/rules.d/99-gamypad-uinput.rules"
[[ -f "$rule" ]] || fail 'uinput udev rule was not installed'
grep -Fq 'MODE="0660", TAG+="uaccess"' "$rule" ||
    fail 'uinput rule must grant uaccess with a usable ACL mask'
[[ -f "$tmp/etc/modules-load.d/gamypad-uinput.conf" ]] ||
    fail 'uinput modules-load file was not installed'
grep -Fxq 'uinput' "$tmp/etc/modules-load.d/gamypad-uinput.conf" ||
    fail 'modules-load file must load uinput'

echo 'PASS: Gamypad section installs the AppImage, phone APK, desktop entry and uinput rule'
