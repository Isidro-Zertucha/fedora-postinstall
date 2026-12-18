#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# The RPM build cannot self-update: the updater refuses to replace a system
# package. The section must use the official AppImage in the user's own folder
# and warn if the old RPM is present, but must not remove it automatically.
section=$(awk '/^section_fastclient\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'install_fastclient_appimage_user "$target"' <<<"$section" ||
    fail 'the FastClient section must install the AppImage with the user-owned helper'
grep -Fq 'cannot self-update. Remove it to avoid duplicates: dnf remove fast-client' <<<"$section" ||
    fail 'the FastClient section must warn about the old system RPM'
if grep -Fq 'dnf -y remove fast-client' <<<"$section"; then
    fail 'the FastClient section must not remove the RPM automatically'
fi
if grep -Fq 'FastClient.rpm' <<<"$section"; then
    fail 'the FastClient section must not install the non-self-updating RPM'
fi
grep -Fq 'https://files.fastclient.net/releases/latest/linux-x86_64/FastClient.AppImage' "$SCRIPT" ||
    fail 'the helper must download the official latest AppImage'
grep -Fq 'install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"' "$SCRIPT" ||
    fail 'the AppImage directory must be created for the desktop user'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"

# The published AppImage carries usr/share/applications/FastClient.desktop and
# usr/share/icons/hicolor/128x128/apps/FastClient.png. A fake AppImage exposes
# the same layout so the section runs through its real desktop-integration path.
cat > "$tmp/fake.AppImage" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == "--appimage-extract" ]] || exit 1
mkdir -p squashfs-root/usr/share/applications squashfs-root/usr/share/icons/hicolor/128x128/apps
printf '[Desktop Entry]\nName=FastClient\nExec=FastClient\nIcon=FastClient\nMimeType=x-scheme-handler/fastclient\n' \
    > squashfs-root/usr/share/applications/FastClient.desktop
: > squashfs-root/usr/share/icons/hicolor/128x128/apps/FastClient.png
EOF
chmod +x "$tmp/fake.AppImage"

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<STUBS
REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
FAKE_APPIMAGE="$tmp/fake.AppImage"
header() { :; }
warn()   { :; }
err()    { printf 'ERR %s\n' "\$*" >> "\$ACTION_LOG"; }
log()    { :; }
ok()     { printf 'OK %s\n' "\$*" >> "\$ACTION_LOG"; }
dnf()    { printf 'DNF %s\n' "\$*" >> "\$ACTION_LOG"; }
rpm()    { [[ "\$1" == "-q" ]]; }
step()   {
    local desc="\$1"; shift
    printf 'STEP %s\n' "\$desc" >> "\$ACTION_LOG"
    "\$@" >> "\$ACTION_LOG" 2>&1
}
install_fastclient_appimage_user() {
    printf 'APPIMAGE %s\n' "\$*" >> "\$ACTION_LOG"
    install -D -m 0755 "\$FAKE_APPIMAGE" "\$1"
}
STUBS
    printf '%s\n' "$section"
    printf '%s\n' 'section_fastclient'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_fastclient failed'

assert_contains "$ACTION_LOG" 'APPIMAGE '
if grep -Fq 'DNF -y remove fast-client' "$ACTION_LOG"; then
    fail 'the section must not remove the RPM automatically'
fi
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "FastClient desktop integration failed: $(cat "$ACTION_LOG")"
fi

target="$tmp/home/.local/opt/FastClient/FastClient.AppImage"
[[ -f "$target" ]] || fail 'the FastClient AppImage was not installed'
[[ -L "$tmp/home/.local/bin/fastclient" ]] || fail 'the FastClient command link was not created'
[[ "$(readlink -f "$tmp/home/.local/bin/fastclient")" == "$target" ]] ||
    fail 'the command link must point at the installed AppImage'

desktop="$tmp/home/.local/share/applications/FastClient.desktop"
[[ -f "$desktop" ]] || fail 'the FastClient desktop entry was not installed'
grep -Fq "Exec=$target %U" "$desktop" ||
    fail 'the desktop entry must exec the installed AppImage, not its internal AppRun'

icon="$tmp/home/.local/share/icons/hicolor/128x128/apps/FastClient.png"
[[ -f "$icon" ]] || fail 'the FastClient icon was not installed'

echo 'PASS: FastClient is installed user-writable so its updater works'
