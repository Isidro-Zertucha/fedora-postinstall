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

# AnvilDroid is an opt-in catalog section in the Gaming picker step.
assert_contains "$SCRIPT" 'section_anvildroid() {'
assert_contains "$SCRIPT" '[anvildroid]="'
assert_contains "$SCRIPT" '"gaming faugus gametweaks wine lutris heroic aurora heronite fastclient fullsteam nexus anvildroid"'
if grep -Eq '^DEFAULT_SECTIONS=.*anvildroid' "$SCRIPT"; then
    fail 'anvildroid must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*anvildroid' "$SCRIPT"; then
    fail 'anvildroid must be an optional section'
fi
assert_contains "$README" '| `anvildroid`'
assert_contains "$README" 'COD Mobile'
assert_contains "$README" 'Allow experimental NVIDIA support? [s/N]'
assert_contains "$README" 'Answering `s` or `y` acknowledges the experimental path'
assert_contains "$README" 'Wayland with `layer-shell`'
assert_contains "$README" 'KDE Plasma, Hyprland and Sway'
assert_contains "$README" 'not on GNOME or X11'

# The RPM must be resolved from the release API and digest-verified like the
# other GitHub-backed installs; no checked-in version or digest is acceptable.
assert_contains "$SCRIPT" 'install_latest_github_rpm "anvildroid/anvildroid" "-1.x86_64.rpm" "anvildroid.rpm"'
assert_not_contains "$SCRIPT" 'refresh_latest_github_rpm "AnvilDroid"'
assert_not_contains "$SCRIPT" 'anvildroid/anvildroid" "-1-x86_64.rpm"'

# Safety invariants: the section never touches boot, SELinux, kernel args, an
# existing Waydroid image, or a hidden curl-to-shell. Device identity spoofing
# is warned about as a GUI choice, never automated here.
section=$(awk '/^section_anvildroid\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_anvildroid'
for forbidden in 'grub' 'setenforce' 'SELINUX=' 'sysctl' 'nvidia-drm.modeset' 'waydroid init' 'curl -fsSL'; do
    if grep -Eqi -- "$forbidden" <<<"$section"; then
        fail "section_anvildroid must not use '$forbidden'"
    fi
done
grep -Fq -- 'device identity spoofing' <<<"$section" || fail 'section must warn about device identity spoofing'
grep -Fq -- 'NVIDIA support' <<<"$section" || fail 'section must gate NVIDIA behind an explicit confirmation'
if grep -Fq -- 'ANVILDROID_NVIDIA' <<<"$section"; then
    fail 'NVIDIA confirmation must be interactive, not an environment variable'
fi

# Functional check: extract the section and run it with stubbed commands.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^section_anvildroid\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/section.sh" ]] || fail 'could not extract section_anvildroid'

OUT_LOG="$tmp/out.log"
ACTION_LOG="$tmp/actions.log"
: > "$OUT_LOG"
: > "$ACTION_LOG"

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<'STUBS'
MENU_INPUT_FD=0
header() { printf 'HEADER %s\n' "$*" >> "$OUT_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$OUT_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$OUT_LOG"; }
log()    { printf 'LOG %s\n' "$*" >> "$OUT_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$OUT_LOG"; }
step()   { printf 'STEP %s\n' "$*" >> "$ACTION_LOG"; }
install_latest_github_rpm() { printf 'INSTALL %s\n' "$*" >> "$ACTION_LOG"; }
lspci()  { printf '%s\n' "${FAKE_LSPCI:-}"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'XDG_SESSION_TYPE=wayland section_anvildroid'
} > "$tmp/harness.sh"
export OUT_LOG ACTION_LOG

run_section() {
    local mode=$1 gpu=$2 answer=$3
    : > "$OUT_LOG"
    : > "$ACTION_LOG"
    printf '%b' "$answer" > "$tmp/in"
    export FAKE_LSPCI="$gpu"
    if [[ "$mode" == tty ]]; then
        TERM=xterm script -q -c "bash '$tmp/harness.sh'" /dev/null < "$tmp/in" >> "$OUT_LOG" 2>&1
    else
        bash "$tmp/harness.sh" < /dev/null >> "$OUT_LOG" 2>&1
    fi
}

NVIDIA_GPU='01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GA104 [10de:2484]'
AMD_GPU='00:01.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Vega 8'

# No keyboard (cron, pipe, SSH without a TTY): never accept experimental NVIDIA.
run_section no-tty "$NVIDIA_GPU" 's\n'
assert_contains "$OUT_LOG" 'ERR NVIDIA needs an explicit opt-in'
if [[ -s "$ACTION_LOG" ]]; then
    fail "NVIDIA without a keyboard must not run install steps: $(cat "$ACTION_LOG")"
fi

# A plain Enter on a real keyboard is also "no".
run_section tty "$NVIDIA_GPU" '\n'
assert_contains "$OUT_LOG" 'NVIDIA support'
if [[ -s "$ACTION_LOG" ]]; then
    fail "declining the NVIDIA prompt must not run install steps: $(cat "$ACTION_LOG")"
fi

# Explicit 's' proceeds, but only through digest-verified helpers.
run_section tty "$NVIDIA_GPU" 's\n'
assert_contains "$OUT_LOG" 'NVIDIA opt-in accepted'
assert_contains "$ACTION_LOG" 'dnf -y install waydroid'
assert_contains "$ACTION_LOG" 'systemctl enable --now waydroid-container.service'
assert_contains "$ACTION_LOG" 'install_latest_github_rpm anvildroid/anvildroid -1.x86_64.rpm anvildroid.rpm'

# 'y' is also accepted in the English UI; 's' remains the documented answer.
run_section tty "$NVIDIA_GPU" 'y\n'
assert_contains "$OUT_LOG" 'NVIDIA opt-in accepted'
assert_contains "$ACTION_LOG" 'install_latest_github_rpm anvildroid/anvildroid -1.x86_64.rpm anvildroid.rpm'

run_section tty "$NVIDIA_GPU" 'Y\n'
assert_contains "$OUT_LOG" 'NVIDIA opt-in accepted'
assert_contains "$ACTION_LOG" 'install_latest_github_rpm anvildroid/anvildroid -1.x86_64.rpm anvildroid.rpm'

# AMD (the default target) needs no prompt.
run_section tty "$AMD_GPU" ''
assert_contains "$ACTION_LOG" 'install_latest_github_rpm anvildroid/anvildroid -1.x86_64.rpm anvildroid.rpm'
assert_not_contains "$OUT_LOG" 'ERR NVIDIA'

echo 'PASS: AnvilDroid section wiring, digest verification, and NVIDIA opt-in gate'
