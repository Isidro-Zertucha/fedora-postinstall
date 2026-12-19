#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

bash -n "$SCRIPT" || fail 'script has a bash syntax error'

# Go is its own section; Rust is added via the official rustup installer for
# the real user (not as root-owned system packages).
assert_contains "$SCRIPT" 'section_go() {'
assert_contains "$SCRIPT" 'step "Go toolchain" dnf -y install golang'
assert_contains "$SCRIPT" 'section_rust() {'
assert_contains "$SCRIPT" 'install_rust_user() {'
assert_contains "$SCRIPT" 'install_rust_user'
assert_contains "$SCRIPT" 'https://sh.rustup.rs'
assert_contains "$SCRIPT" 'sh -s -- -y'
assert_contains "$SCRIPT" '[rust]="Rust via rustup — stable, rustc, cargo, rustfmt, clippy"'
assert_contains "$README" '| `rust`'
assert_contains "$README" 'Rust via rustup'
assert_contains "$README" 'rustfmt'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^install_rust_user\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/fn.sh"
[[ -s "$tmp/fn.sh" ]] || fail 'could not extract install_rust_user'

REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME"
FAILED_STEPS=()
CALL_LOG="$tmp/calls.log"
: > "$CALL_LOG"

warn() { printf 'WARN %s\n' "$*"; }
ok() { printf 'OK %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
log() { :; }
step() {
    local desc="$1"; shift
    if "$@"; then
        ok "$desc"
    else
        err "FAILED: $desc"
        FAILED_STEPS+=("$desc")
    fi
}
as_user() {
    local cmd="$1"
    printf '%s\n' "$cmd" >> "$CALL_LOG"
    if [[ "$cmd" == *"sh.rustup.rs"* ]]; then
        if [[ "${RUSTUP_SIMULATE_FAIL:-0}" == 1 ]]; then
            return 1
        fi
        mkdir -p "$REAL_HOME/.cargo/bin"
        printf '#!/usr/bin/env bash\nprintf "rustup 1.99.0\\n"\n' > "$REAL_HOME/.cargo/bin/rustup"
        printf '#!/usr/bin/env bash\nprintf "rustc 1.99.0 (fixture)\\n"\n' > "$REAL_HOME/.cargo/bin/rustc"
        printf '#!/usr/bin/env bash\nprintf "cargo 1.99.0 (fixture)\\n"\n' > "$REAL_HOME/.cargo/bin/cargo"
        chmod +x "$REAL_HOME/.cargo/bin/rustup" \
            "$REAL_HOME/.cargo/bin/rustc" "$REAL_HOME/.cargo/bin/cargo"
        return 0
    fi
    if [[ "$cmd" == *"--version"* ]]; then
        eval "$cmd"
    fi
}

source "$tmp/fn.sh"

# 1. Fresh install runs the official installer once and reports the toolchain.
install_rust_user > "$tmp/install.out" 2>&1 ||
    fail "install_rust_user failed: $(<"$tmp/install.out")"
[[ -x "$REAL_HOME/.cargo/bin/rustup" ]] || fail 'rustup proxy not created'
[[ -x "$REAL_HOME/.cargo/bin/rustc" ]] || fail 'rustc not created'
[[ -x "$REAL_HOME/.cargo/bin/cargo" ]] || fail 'cargo not created'
grep -Fq 'OK Rust rustc 1.99.0' "$tmp/install.out" ||
    fail 'install did not report the rustc version'
[[ $(grep -c 'sh.rustup.rs' "$CALL_LOG") -eq 1 ]] ||
    fail 'rustup installer was not run exactly once'

# 2. A second run is a no-op and does not download again.
install_rust_user > "$tmp/second.out" 2>&1 ||
    fail 'second install_rust_user failed'
grep -Fq 'already present' "$tmp/second.out" ||
    fail 'second run did not report the existing rustup'
[[ $(grep -c 'sh.rustup.rs' "$CALL_LOG") -eq 1 ]] ||
    fail 'second run re-executed the rustup installer'

# 3. A failed installer is reported as a failure, not silently accepted.
rm -rf "$REAL_HOME/.cargo"
FAILED_STEPS=()
export RUSTUP_SIMULATE_FAIL=1
if install_rust_user > "$tmp/fail.out" 2>&1; then
    fail 'install_rust_user succeeded without a toolchain'
fi
unset RUSTUP_SIMULATE_FAIL
grep -Fq 'rustup did not install rustc/cargo' "$tmp/fail.out" ||
    fail 'missing toolchain was not reported'
(( ${#FAILED_STEPS[@]} >= 1 )) || fail 'failed Rust install was not recorded'

# 4. No usable home directory: warn and skip instead of failing the run.
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
install_rust_user > "$tmp/nohome.out" 2>&1 ||
    fail 'missing home should skip cleanly'
grep -Fq 'No home directory' "$tmp/nohome.out" ||
    fail 'missing home was not reported'
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == rustup* ]] ||
    fail 'missing home did not record a rustup failure'

echo 'PASS: dev installs Go and per-user Rust via rustup idempotently'
