#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# Morrow's Tauri updater writes Morrow.AppImage.update beside the running
# AppImage and renames it over the original, so the app file and its directory
# must belong to the user. The old /opt + /usr/local/bin layout was root-owned.
assert_contains "$SCRIPT" 'install_latest_github_appimage_user "Aarav2709/Morrow"'
assert_contains "$SCRIPT" 'install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"'

# Upgrading from the old layout has to remove the root-owned copy and its
# /usr/local/bin link; otherwise the stale binary shadows the new one on PATH.
legacy=$(awk '/^remove_legacy_morrow\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$legacy" ]] || fail 'Morrow must clean up its old /opt layout'
assert_contains <(printf '%s\n' "$legacy") '/opt/morrow/Morrow.AppImage'
assert_contains <(printf '%s\n' "$legacy") '/usr/local/bin/morrow'
assert_contains <(printf '%s\n' "$legacy") '/usr/share/applications/Morrow.desktop'
assert_contains <(printf '%s\n' "$legacy") '/usr/share/icons/hicolor/128x128/apps/morrow.png'
assert_contains "$SCRIPT" 'step "Morrow legacy /opt layout (cannot self-update)" remove_legacy_morrow'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"

# The published v2.3.0 AppImage carries usr/share/applications/Morrow.desktop
# and usr/share/icons/hicolor/128x128/apps/morrow.png. A fake AppImage exposes
# the same layout so the section is exercised through its real code path.
cat > "$tmp/fake.AppImage" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == "--appimage-extract" ]] || exit 1
mkdir -p squashfs-root/usr/share/applications squashfs-root/usr/share/icons/hicolor/128x128/apps
printf '[Desktop Entry]\nName=Morrow\nExec=morrow\nIcon=morrow\n' \
    > squashfs-root/usr/share/applications/Morrow.desktop
: > squashfs-root/usr/share/icons/hicolor/128x128/apps/morrow.png
EOF
chmod +x "$tmp/fake.AppImage"

awk '/^section_morrow\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" |
    sed "s#\$REAL_HOME/AppImages/Morrow.AppImage#$tmp/fake.AppImage#g" > "$tmp/section.sh"
if grep -Fq '/opt/morrow' "$tmp/section.sh"; then
    fail 'the Morrow section must install into the user app folder, not /opt'
fi

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<STUBS
REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { :; }
warn()   { :; }
err()    { printf 'ERR %s\n' "\$*" >> "\$ACTION_LOG"; }
log()    { :; }
ok()     { printf 'OK %s\n' "\$*" >> "\$ACTION_LOG"; }
dnf()    { :; }
remove_legacy_morrow() { :; }
step()   {
    local desc="\$1"; shift
    printf 'STEP %s\n' "\$desc" >> "\$ACTION_LOG"
    "\$@" >> "\$ACTION_LOG" 2>&1
}
install_latest_github_appimage_user() {
    printf 'APPIMAGE %s\n' "\$*" >> "\$ACTION_LOG"
}
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_morrow'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_morrow failed'

assert_contains "$ACTION_LOG" 'APPIMAGE Aarav2709/Morrow _amd64.AppImage'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "Morrow desktop integration failed: $(cat "$ACTION_LOG")"
fi

desktop="$tmp/home/.local/share/applications/Morrow.desktop"
icon="$tmp/home/.local/share/icons/hicolor/128x128/apps/morrow.png"
[[ -f "$desktop" ]] || fail 'Morrow desktop entry was not installed'
[[ -f "$icon" ]] || fail 'Morrow icon was not installed'
grep -Fq "Exec=$tmp/fake.AppImage %F" "$desktop" ||
    fail 'the desktop entry must exec the installed AppImage, not its internal AppRun'
[[ -L "$tmp/home/.local/bin/morrow" ]] || fail 'Morrow command link was not created'
[[ "$(readlink -f "$tmp/home/.local/bin/morrow")" == "$tmp/fake.AppImage" ]] ||
    fail 'Morrow command link must point at the installed AppImage'

echo 'PASS: Morrow is installed user-writable so its updater works'
