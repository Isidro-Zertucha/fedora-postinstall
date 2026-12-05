#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

assert_contains "$SCRIPT" 'install_latest_github_appimage_user "domsvoboda/nexus-launcher" "-x86_64.AppImage"'
assert_contains "$SCRIPT" '"$REAL_HOME/.local/opt/xodus-nexus/Nexus-Launcher.AppImage"'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"
export DUMP_DIR="$tmp/dump"
export FAKE_APPIMAGE="$tmp/fake.AppImage"
mkdir -p "$DUMP_DIR"
: > "$ACTION_LOG"

# The published AppImage carries xodus-nexus.desktop at the archive root and
# the 512x512 icon under usr/share/icons. Reproduce that layout so the section
# is exercised through its real extraction and rewrite path.
cat > "$FAKE_APPIMAGE" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == "--appimage-extract" ]] || exit 1
mkdir -p squashfs-root/usr/share/icons/hicolor/512x512/apps
cat > squashfs-root/xodus-nexus.desktop <<'DESKTOP'
[Desktop Entry]
Name=Nexus Launcher
Exec=AppRun --no-sandbox %U
Icon=xodus-nexus
Type=Application
Categories=Game;
DESKTOP
: > squashfs-root/usr/share/icons/hicolor/512x512/apps/xodus-nexus.png
EOF
chmod +x "$FAKE_APPIMAGE"

awk '/^section_nexus\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/section.sh"

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'REAL_USER=%q\n' "$(id -un)"
    printf 'REAL_HOME=%q\n' "$tmp/home"
    printf 'ACTION_LOG=%q\n' "$ACTION_LOG"
    printf 'DUMP_DIR=%q\n' "$DUMP_DIR"
    printf 'FAKE_APPIMAGE=%q\n' "$FAKE_APPIMAGE"
    cat <<'STUBS'
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { :; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
log()    { :; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
dnf()    { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
ln()     { printf 'LN %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc=$1; shift
    printf 'STEP %s :: %s\n' "$desc" "$*" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
install() {
    printf 'INSTALL %s\n' "$*" >> "$ACTION_LOG"
    local src dst
    for src in "$@"; do
        if [[ -f "$src" ]]; then
            cp "$src" "$DUMP_DIR/$(basename "$src")"
            break
        fi
    done
}
install_latest_github_appimage_user() {
    printf 'APPIMAGE %s\n' "$*" >> "$ACTION_LOG"
    local target=${3:?}
    mkdir -p "$(dirname "$target")"
    cp "$FAKE_APPIMAGE" "$target"
    chmod +x "$target"
}
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_nexus'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_nexus failed'

assert_contains "$ACTION_LOG" 'DNF -y install fuse fuse-libs webkit2gtk4.1 gtk3 nss libXtst alsa-lib desktop-file-utils'
assert_contains "$ACTION_LOG" 'APPIMAGE domsvoboda/nexus-launcher -x86_64.AppImage'
assert_contains "$ACTION_LOG" "INSTALL -d -o $(id -un) -g $(id -gn) -m 0755 $tmp/home/.local/opt/xodus-nexus $tmp/home/.local/bin $tmp/home/.local/share/applications"
assert_contains "$ACTION_LOG" "--appimage-extract"
assert_contains "$ACTION_LOG" "INSTALL -D -o $(id -un) -g $(id -gn) -m 0644 "
assert_contains "$ACTION_LOG" 'First run: open Settings'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "Nexus Launcher integration failed: $(cat "$ACTION_LOG")"
fi

# The menu entry must point at the installed AppImage, not at the archive's
# internal AppRun, and the icon must resolve without a system-wide theme.
[[ -f "$DUMP_DIR/nexus.desktop" ]] || fail 'desktop entry was not installed'
assert_contains "$DUMP_DIR/nexus.desktop" "Exec=$tmp/home/.local/opt/xodus-nexus/Nexus-Launcher.AppImage %U"
assert_contains "$DUMP_DIR/nexus.desktop" "Icon=$tmp/home/.local/opt/xodus-nexus/icon.png"
assert_contains "$DUMP_DIR/nexus.desktop" 'Name=Nexus Launcher'

echo 'PASS: Nexus Launcher AppImage, command link, desktop entry and icon'
