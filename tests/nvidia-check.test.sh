#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
OUT="$tmp/out"

# The final checklist used to print "modinfo -k ... must print a version" and
# leave the check to the user. It has to run the check itself.
assert_contains "$SCRIPT" 'verify_nvidia_module "$NVIDIA_KERNEL" "$NVIDIA_BRANCH"'
assert_contains "$SCRIPT" '^akmod-nvidia(-|$)'

awk '/^verify_nvidia_module\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/verify.sh"
[[ -s "$tmp/verify.sh" ]] || fail 'could not extract verify_nvidia_module'
source "$tmp/verify.sh"

ok()  { printf 'OK %s\n' "$*" >> "$OUT"; }
err() { printf 'ERR %s\n' "$*" >> "$OUT"; }
modinfo() { printf '%s\n' "${FAKE_MODINFO:-}"; }

run_verify() {
    : > "$OUT"
    REBOOT_BLOCKED=""
    local status=0
    verify_nvidia_module "$1" "$2" || status=$?
    return "$status"
}

# Module present for the target kernel: pass and show the version.
FAKE_MODINFO='595.10.1'
if ! run_verify 7.3.6-300.fc45.x86_64 ''; then
    fail 'a built module must pass the readiness check'
fi
[[ -z "$REBOOT_BLOCKED" ]] || fail 'a built module must not block the reboot'
assert_contains "$OUT" '595.10.1'

# No module for the target kernel: fail closed instead of booting to a black screen.
FAKE_MODINFO=''
if run_verify 7.3.6-300.fc45.x86_64 ''; then
    fail 'a missing module must fail the readiness check'
fi
[[ -n "$REBOOT_BLOCKED" ]] || fail 'a missing module must block the reboot'
assert_contains "$OUT" 'Do not reboot'

# Wrong branch: the module builds and prints a version, then cannot drive the card.
FAKE_MODINFO='595.10.1'
if run_verify 7.3.6-300.fc45.x86_64 '580xx'; then
    fail 'a module from the wrong branch must fail the readiness check'
fi
[[ -n "$REBOOT_BLOCKED" ]] || fail 'a wrong-branch module must block the reboot'
assert_contains "$OUT" '580.x'

# Legacy GPU with the matching legacy module: pass.
FAKE_MODINFO='580.2.1'
if ! run_verify 7.3.6-300.fc45.x86_64 '580xx'; then
    fail 'a matching legacy module must pass the readiness check'
fi
[[ -z "$REBOOT_BLOCKED" ]] || fail 'a matching legacy module must not block the reboot'

echo 'PASS: NVIDIA readiness is checked automatically against the newest kernel'
