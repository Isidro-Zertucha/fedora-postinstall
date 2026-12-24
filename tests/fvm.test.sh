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

# FVM is part of the dev toolchain: standalone release binary with checksum
# verification, linked into ~/.local/bin; no Flutter SDK download at install.
assert_contains "$SCRIPT" 'install_fvm_user() {'
assert_contains "$SCRIPT" 'install_fvm_user'
assert_contains "$SCRIPT" 'configure_fvm_shell() {'
assert_contains "$SCRIPT" 'append_shell_block() {'
assert_contains "$SCRIPT" 'latest_github_asset "btwld/fvm" "$suffix"'
assert_contains "$SCRIPT" 'sha256sum -c -'
assert_contains "$SCRIPT" 'export PATH="$HOME/fvm/default/bin:$HOME/.local/bin:$PATH"'
assert_contains "$SCRIPT" 'set -gx PATH "$HOME/fvm/default/bin" "$HOME/.local/bin" $PATH'
assert_contains "$SCRIPT" 'fvm install stable && fvm global stable'
assert_contains "$SCRIPT" 'Do not also install Flutter from snap/dnf or the VS Code installer'
assert_contains "$SCRIPT" '[fvm]="FVM — Flutter Version Management (SDKs downloaded on demand)"'
assert_contains "$README" '| `fvm`'
assert_contains "$README" 'FVM'
assert_contains "$README" 'Flutter Version Management'
assert_contains "$README" 'Flutter SDKs downloaded on demand'
assert_contains "$README" 'fvm/default/bin'
assert_contains "$README" 'fvm use <version>'
assert_contains "$README" 'do not also install Flutter'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^install_fvm_user\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/fn.sh"
awk '/^append_shell_block\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/shell-block.sh"
awk '/^configure_fvm_shell\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/shell.sh"
[[ -s "$tmp/fn.sh" && -s "$tmp/shell-block.sh" && -s "$tmp/shell.sh" ]] ||
    fail 'could not extract FVM install/shell helpers'

# Fixture shaped like the published release: fvm/fvm + fvm/src/LICENSE.
mkdir -p "$tmp/fixture/fvm/src"
cat > "$tmp/fixture/fvm/fvm" <<'EOF'
#!/usr/bin/env bash
printf '4.3.2\n'
EOF
chmod +x "$tmp/fixture/fvm/fvm"
printf 'fixture license\n' > "$tmp/fixture/fvm/src/LICENSE"
FIXTURE_TGZ="$tmp/fvm.tar.gz"
tar -czf "$FIXTURE_TGZ" -C "$tmp/fixture" fvm
FIXTURE_SHA=$(sha256sum "$FIXTURE_TGZ" | awk '{ print $1 }')

REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME/.fvm_flutter"
FAILED_STEPS=()
CALL_LOG="$tmp/calls.log"
: > "$CALL_LOG"

uname() { printf 'x86_64\n'; }
warn() { printf 'WARN %s\n' "$*"; }
ok() { printf 'OK %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
as_user() { bash -c "$1"; }
latest_github_asset() {
    printf 'LATEST %s %s\n' "$1" "$2" >> "$CALL_LOG"
    if [[ "${LOOKUP_FAIL:-0}" == 1 ]]; then
        return 0
    fi
    printf '%s\t%s\n' "https://example.invalid/fvm.tar.gz" "${LOOKUP_SHA:-$FIXTURE_SHA}"
}
curl() {
    local out=''
    printf 'CURL' >> "$CALL_LOG"
    printf ' %s' "$@" >> "$CALL_LOG"
    printf '\n' >> "$CALL_LOG"
    while (( $# )); do
        case "$1" in
            -o) out="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    [[ -n "$out" ]] || return 1
    cp "$FIXTURE_TGZ" "$out"
}

source "$tmp/fn.sh"

# 1. Fresh install extracts the binary, preserves the license, links it into
# ~/.local/bin and warns about an old v1 directory without deleting it.
install_fvm_user > "$tmp/fresh.out" 2>&1 ||
    fail "install_fvm_user failed: $(<"$tmp/fresh.out")"
[[ -x "$REAL_HOME/fvm/bin/fvm" ]] || fail 'fvm binary not installed'
[[ -f "$REAL_HOME/fvm/LICENSE" ]] || fail 'FVM license was not installed'
[[ -d "$REAL_HOME/.fvm_flutter" ]] || fail 'legacy ~/.fvm_flutter was removed'
grep -Fq 'Old FVM v1 directory found' "$tmp/fresh.out" ||
    fail 'legacy FVM v1 warning was not shown'
[[ -L "$REAL_HOME/.local/bin/fvm" ]] || fail '~/.local/bin/fvm link missing'
[[ "$(readlink -f "$REAL_HOME/.local/bin/fvm")" == "$REAL_HOME/fvm/bin/fvm" ]] ||
    fail '~/.local/bin/fvm does not point at the installed binary'
[[ $(bash "$REAL_HOME/fvm/bin/fvm") == '4.3.2' ]] ||
    fail 'installed FVM fixture does not run'
grep -Fq 'LATEST btwld/fvm -linux-x64.tar.gz' "$CALL_LOG" ||
    fail 'FVM release lookup did not use the linux x64 asset'
grep -Fq 'OK FVM 4.3.2' "$tmp/fresh.out" ||
    fail 'install did not report the FVM version'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'fresh install recorded a failure'

# 2. Second run is idempotent and does not touch the network.
: > "$CALL_LOG"
install_fvm_user > "$tmp/second.out" 2>&1 || fail 'second install_fvm_user failed'
grep -Fq 'already present' "$tmp/second.out" ||
    fail 'second run did not report the existing FVM'
[[ ! -s "$CALL_LOG" ]] || fail 'second run made network calls'

# 3. A checksum mismatch aborts before installing.
rm -rf "$REAL_HOME/fvm" "$REAL_HOME/.local/bin/fvm"
FAILED_STEPS=()
export LOOKUP_SHA=0000000000000000000000000000000000000000000000000000000000000000
if install_fvm_user > "$tmp/badsha.out" 2>&1; then
    fail 'install_fvm_user accepted a bad checksum'
fi
unset LOOKUP_SHA
grep -Fq 'SHA-256 verification' "$tmp/badsha.out" ||
    fail 'checksum failure was not reported'
[[ ! -e "$REAL_HOME/fvm/bin/fvm" ]] || fail 'FVM was installed despite a bad checksum'
[[ " ${FAILED_STEPS[*]:-} " == *'FVM (checksum mismatch)'* ]] ||
    fail 'checksum failure was not recorded'

# 4. Release lookup failure is reported cleanly.
FAILED_STEPS=()
export LOOKUP_FAIL=1
if install_fvm_user > "$tmp/lookup.out" 2>&1; then
    fail 'install_fvm_user succeeded without a release asset'
fi
unset LOOKUP_FAIL
grep -Fq 'Could not resolve the latest FVM release' "$tmp/lookup.out" ||
    fail 'release lookup failure was not reported'
[[ " ${FAILED_STEPS[*]:-} " == *'FVM (release lookup failed)'* ]] ||
    fail 'release lookup failure was not recorded'

# 5. No usable home directory: warn and skip instead of failing the run.
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
install_fvm_user > "$tmp/nohome.out" 2>&1 ||
    fail 'missing home should skip cleanly'
grep -Fq 'No home directory' "$tmp/nohome.out" ||
    fail 'missing home was not reported'
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == fvm* ]] ||
    fail 'missing home did not record an FVM failure'

# 6. Shell setup adds the FVM default bin (and ~/.local/bin) once per shell.
source "$tmp/shell-block.sh"
source "$tmp/shell.sh"
REAL_HOME="$tmp/fvm-shell-home"
mkdir -p "$REAL_HOME"
FAILED_STEPS=()
for spec in \
    'bash:.bashrc:export PATH="$HOME/fvm/default/bin:$HOME/.local/bin:$PATH"' \
    'zsh:.zshrc:export PATH="$HOME/fvm/default/bin:$HOME/.local/bin:$PATH"' \
    'fish:.config/fish/config.fish:set -gx PATH "$HOME/fvm/default/bin" "$HOME/.local/bin" $PATH'; do
    shell=${spec%%:*}
    rest=${spec#*:}
    rc="$REAL_HOME/${rest%%:*}"
    expected=${rest#*:}
    configure_fvm_shell "$shell" > "$tmp/fvm-shell-$shell.out" 2>&1 ||
        fail "configure_fvm_shell $shell failed"
    grep -Fq -- "$expected" "$rc" ||
        fail "FVM PATH setup missing for $shell"
    configure_fvm_shell "$shell" > "$tmp/fvm-shell-$shell-again.out" 2>&1 ||
        fail "second configure_fvm_shell $shell failed"
    [[ $(grep -Fc 'fvm shell setup (fedora-postinstall)' "$rc") -eq 1 ]] ||
        fail "FVM shell setup duplicated for $shell"
done
warn() { printf 'WARN %s\n' "$*"; }
configure_fvm_shell tcsh > "$tmp/fvm-shell-unknown.out" 2>&1 ||
    fail 'unknown shell should warn, not fail'
grep -Fq 'not recognised' "$tmp/fvm-shell-unknown.out" ||
    fail 'unknown shell warning was not printed'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'FVM shell setup recorded a failure'

echo 'PASS: dev installs FVM from a SHA-256-verified release and links it on PATH'
