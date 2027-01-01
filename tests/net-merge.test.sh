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

bash -n "$SCRIPT" || fail 'script has a bash syntax error'

# net-merge is an opt-in System section installed from its signed dnf repo,
# with the signing key fingerprint verified before import.
assert_contains "$SCRIPT" 'ensure_net_merge_repo() {'
assert_contains "$SCRIPT" 'section_net-merge() {'
assert_contains "$SCRIPT" '[net-merge]="net-merge — combine Wi-Fi, Ethernet and phone tethering (signed dnf repo)"'
assert_contains "$SCRIPT" '"base codecs snapper virt tailscale protonvpn privacy net-merge kudu"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]protonvpn[[:space:]]net-merge([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'net-merge must be an optional section right after protonvpn'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*net-merge' "$SCRIPT"; then
    fail 'net-merge must not be a default section'
fi
assert_contains "$SCRIPT" '[net-merge]="adds a vendor dnf repo (pkg.net-merge.org)'
assert_contains "$SCRIPT" '0168C7AB77721656904811AE904F61E7F4F1C2A1'
assert_contains "$SCRIPT" 'https://pkg.net-merge.org/rpm/net-merge.repo'
assert_contains "$SCRIPT" 'https://pkg.net-merge.org/rpm/key.asc'
assert_contains "$SCRIPT" 'grep -q '\''^repo_gpgcheck *= *1'\'' "$tmp/net-merge.repo"'
assert_contains "$README" '| `net-merge`'
assert_contains "$README" 'pkg.net-merge.org'
assert_contains "$README" 'not** bonding'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^ensure_net_merge_repo\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/helpers.sh"
awk '/^section_net-merge\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/helpers.sh" && -s "$tmp/section.sh" ]] ||
    fail 'could not extract net-merge helpers/section'

# Never pipes a remote installer into a shell; dnf repo only.
assert_not_contains "$tmp/section.sh" '| sh'
assert_not_contains "$tmp/section.sh" '| bash'
assert_contains "$tmp/section.sh" 'ensure_net_merge_repo'
assert_contains "$tmp/section.sh" 'dnf -y install net-merge'

export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'ACTION_LOG=%q\n' "$ACTION_LOG"
    cat <<'STUBS'
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
ensure_net_merge_repo() { printf 'ENSURE_REPO\n' >> "$ACTION_LOG"; }
dnf() { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'FAILED_STEPS=()' 'section_net-merge' \
        'printf "FAILED=%s\n" "${#FAILED_STEPS[@]}" >> "$ACTION_LOG"'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_net-merge failed under stubs'
assert_contains "$ACTION_LOG" 'ENSURE_REPO'
assert_contains "$ACTION_LOG" 'DNF -y install net-merge'
assert_contains "$ACTION_LOG" 'WARN net-merge load-balances new connections'
assert_contains "$ACTION_LOG" 'VPN apps on this computer'
assert_contains "$ACTION_LOG" 'CAP_NET_ADMIN/CAP_NET_RAW'
assert_contains "$ACTION_LOG" 'FAILED=0'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_net-merge reported an error: $(cat "$ACTION_LOG")"
fi

echo 'PASS: net-merge installs from its signed repo as an opt-in System section'
