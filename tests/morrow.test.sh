#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

assert_contains "$SCRIPT" 'install_latest_github_appimage "Aarav2709/Morrow" "_amd64.AppImage" "/opt/morrow/Morrow.AppImage" "/usr/local/bin/morrow"'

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
    sed "s#/opt/morrow/Morrow.AppImage#$tmp/fake.AppImage#" > "$tmp/section.sh"

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<'STUBS'
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { :; }
warn()   { :; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
log()    { :; }
ok()     { :; }
step()   { printf 'STEP %s\n' "$*" >> "$ACTION_LOG"; }
install_latest_github_appimage() { printf 'APPIMAGE %s\n' "$*" >> "$ACTION_LOG"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_morrow'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_morrow failed'

assert_contains "$ACTION_LOG" 'install_latest_github_appimage Aarav2709/Morrow _amd64.AppImage'
# The fake AppImage exits non-zero unless the section asks for extraction.
assert_contains "$ACTION_LOG" '--appimage-extract'
assert_contains "$ACTION_LOG" 'usr/share/applications/Morrow.desktop /usr/share/applications/Morrow.desktop'
assert_contains "$ACTION_LOG" 'usr/share/icons/hicolor/128x128/apps/morrow.png /usr/share/icons/hicolor/128x128/apps/morrow.png'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "Morrow desktop integration failed: $(cat "$ACTION_LOG")"
fi

echo 'PASS: Morrow AppImage desktop entry and icon are installed'
