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
assert_contains "$SCRIPT" '"gaming wine lutris heroic faugus aurora fastclient fullsteam anvildroid"'
if grep -Eq '^DEFAULT_SECTIONS=.*anvildroid' "$SCRIPT"; then
    fail 'anvildroid must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*anvildroid' "$SCRIPT"; then
    fail 'anvildroid must be an optional section'
fi
assert_contains "$README" '| `anvildroid`'
assert_contains "$README" 'COD Mobile'
assert_contains "$README" 'ANVILDROID_NVIDIA=1'

# The RPM must be resolved from the release API and digest-verified like the
# other GitHub-backed installs; no checked-in version or digest is acceptable.
assert_contains "$SCRIPT" 'install_latest_github_rpm "anvildroid/anvildroid" "-1-x86_64.rpm" "anvildroid.rpm"'
assert_contains "$SCRIPT" 'refresh_latest_github_rpm "AnvilDroid" "anvildroid/anvildroid" "-1-x86_64.rpm" "^anvildroid-controller$"'
assert_not_contains "$SCRIPT" 'anvildroid/anvildroid" "-1.x86_64.rpm"'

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
grep -Fq -- 'ANVILDROID_NVIDIA' <<<"$section" || fail 'section must gate NVIDIA behind an explicit opt-in'

# Functional check: extract the section and run it with stubbed commands.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^section_anvildroid\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/section.sh" ]] || fail 'could not extract section_anvildroid'

OUT_LOG="$tmp/out.log"
ACTION_LOG="$tmp/actions.log"
: > "$OUT_LOG"
: > "$ACTION_LOG"

header() { printf '%s\n' "$*" >> "$OUT_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$OUT_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$OUT_LOG"; }
log()    { printf 'LOG %s\n' "$*" >> "$OUT_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$OUT_LOG"; }
step()   { printf 'STEP %s\n' "$*" >> "$ACTION_LOG"; }
install_latest_github_rpm() { printf 'INSTALL %s\n' "$*" >> "$ACTION_LOG"; }
lspci()  { printf '%s\n' "${FAKE_LSPCI:-}"; }

run_section() {
    local opt_in=$1 gpu=$2
    : > "$OUT_LOG"
    : > "$ACTION_LOG"
    (
        export OUT_LOG ACTION_LOG FAKE_LSPCI="$gpu"
        source "$tmp/section.sh"
        XDG_SESSION_TYPE=wayland ANVILDROID_NVIDIA="$opt_in" section_anvildroid
    )
}

NVIDIA_GPU='01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GA104 [10de:2484]'
AMD_GPU='00:01.0 VGA compatible controller [0300]: Advanced Micro Devices, Inc. [AMD/ATI] Vega 8'

# NVIDIA without the explicit opt-in must install nothing.
run_section '' "$NVIDIA_GPU"
assert_not_contains "$OUT_LOG" 'installed'
assert_contains "$OUT_LOG" 'ANVILDROID_NVIDIA=1'
if [[ -s "$ACTION_LOG" ]]; then
    fail "NVIDIA without opt-in must not run install steps: $(cat "$ACTION_LOG")"
fi

# NVIDIA with the opt-in proceeds, but only through digest-verified helpers.
run_section '1' "$NVIDIA_GPU"
assert_contains "$ACTION_LOG" 'dnf -y install waydroid'
assert_contains "$ACTION_LOG" 'systemctl enable --now waydroid-container.service'
assert_contains "$ACTION_LOG" 'install_latest_github_rpm anvildroid/anvildroid -1-x86_64.rpm anvildroid.rpm'

# AMD (the default target) needs no extra opt-in.
run_section '' "$AMD_GPU"
assert_contains "$ACTION_LOG" 'install_latest_github_rpm anvildroid/anvildroid -1-x86_64.rpm anvildroid.rpm'
assert_not_contains "$OUT_LOG" 'ERR'

echo 'PASS: AnvilDroid section wiring, digest verification, and NVIDIA opt-in gate'
