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

# javm is part of the dev toolchain: standalone static release binary with
# SHA-256 verification, linked into ~/.local/bin and shell-integrated per user.
assert_contains "$SCRIPT" 'install_javm_user() {'
assert_contains "$SCRIPT" 'configure_javm_shell() {'
assert_contains "$SCRIPT" 'latest_github_asset "felipebz/javm" "$suffix"'
assert_contains "$SCRIPT" 'javm install 25 (or pin .java-version)'
assert_contains "$SCRIPT" "javm init fish | source"
assert_contains "$SCRIPT" 'eval "$(javm init bash)"'
assert_contains "$SCRIPT" '[dev]="git tooling, Podman-as-Docker + Podman Desktop UI, nvm, uv, Go, Rust (rustup), Flutter (FVM), Java (javm)'
assert_contains "$README" '| `dev`'
assert_contains "$README" 'javm'
assert_contains "$README" '.java-version'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^install_javm_user\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/install.sh"
awk '/^configure_javm_shell\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/shell.sh"
[[ -s "$tmp/install.sh" && -s "$tmp/shell.sh" ]] ||
    fail 'could not extract javm helpers'

# Fixture shaped like the published release: javm + LICENSE at archive root.
mkdir -p "$tmp/fixture/javm-linux-x86_64"
cat > "$tmp/fixture/javm-linux-x86_64/javm" <<'EOF'
#!/usr/bin/env bash
printf '1.0.1 (fixture)\n'
EOF
chmod +x "$tmp/fixture/javm-linux-x86_64/javm"
printf 'fixture license\n' > "$tmp/fixture/javm-linux-x86_64/LICENSE"
FIXTURE_TGZ="$tmp/javm.tar.gz"
tar -czf "$FIXTURE_TGZ" -C "$tmp/fixture" javm-linux-x86_64
FIXTURE_SHA=$(sha256sum "$FIXTURE_TGZ" | awk '{ print $1 }')

REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME"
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
    printf '%s\t%s\n' "https://example.invalid/javm.tar.gz" "${LOOKUP_SHA:-$FIXTURE_SHA}"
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

source "$tmp/install.sh"
source "$tmp/shell.sh"

# 1. Fresh install places the binary in ~/.local/bin, keeps the license, and
# looks up the Linux x86_64 release asset.
install_javm_user > "$tmp/fresh.out" 2>&1 ||
    fail "install_javm_user failed: $(<"$tmp/fresh.out")"
[[ -x "$REAL_HOME/.local/bin/javm" ]] || fail 'javm binary not installed'
[[ -f "$REAL_HOME/.local/share/doc/javm/LICENSE" ]] ||
    fail 'javm license was not installed'
[[ $(bash "$REAL_HOME/.local/bin/javm" --version) == '1.0.1 (fixture)' ]] ||
    fail 'installed javm fixture does not run'
grep -Fq 'LATEST felipebz/javm -linux-x86_64.tar.gz' "$CALL_LOG" ||
    fail 'javm release lookup did not use the linux x86_64 asset'
grep -Fq 'OK javm 1.0.1 (fixture)' "$tmp/fresh.out" ||
    fail 'install did not report the javm version'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'fresh install recorded a failure'

# 2. Second run is idempotent and does not touch the network.
: > "$CALL_LOG"
install_javm_user > "$tmp/second.out" 2>&1 || fail 'second install_javm_user failed'
grep -Fq 'already present' "$tmp/second.out" ||
    fail 'second run did not report the existing javm'
[[ ! -s "$CALL_LOG" ]] || fail 'second run made network calls'

# 3. A checksum mismatch aborts before installing.
rm -f "$REAL_HOME/.local/bin/javm"
FAILED_STEPS=()
export LOOKUP_SHA=0000000000000000000000000000000000000000000000000000000000000000
if install_javm_user > "$tmp/badsha.out" 2>&1; then
    fail 'install_javm_user accepted a bad checksum'
fi
unset LOOKUP_SHA
grep -Fq 'SHA-256 verification' "$tmp/badsha.out" ||
    fail 'checksum failure was not reported'
[[ ! -e "$REAL_HOME/.local/bin/javm" ]] || fail 'javm was installed despite a bad checksum'
[[ " ${FAILED_STEPS[*]:-} " == *'javm (checksum mismatch)'* ]] ||
    fail 'checksum failure was not recorded'

# 4. Release lookup failure is reported cleanly.
FAILED_STEPS=()
export LOOKUP_FAIL=1
if install_javm_user > "$tmp/lookup.out" 2>&1; then
    fail 'install_javm_user succeeded without a release asset'
fi
unset LOOKUP_FAIL
grep -Fq 'Could not resolve the latest javm release' "$tmp/lookup.out" ||
    fail 'release lookup failure was not reported'
[[ " ${FAILED_STEPS[*]:-} " == *'javm (release lookup failed)'* ]] ||
    fail 'release lookup failure was not recorded'

# 5. No usable home directory: warn and skip instead of failing the run.
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
install_javm_user > "$tmp/nohome.out" 2>&1 ||
    fail 'missing home should skip cleanly'
grep -Fq 'No home directory' "$tmp/nohome.out" ||
    fail 'missing home was not reported'
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == javm* ]] ||
    fail 'missing home did not record a javm failure'

# 6. Shell integration is added idempotently for fish, bash and zsh.
REAL_HOME="$tmp/shell-home"
mkdir -p "$REAL_HOME"
FAILED_STEPS=()
for spec in \
    'fish:javm init fish | source' \
    'bash:eval "$(javm init bash)"' \
    'zsh:eval "$(javm init zsh)"'; do
    shell=${spec%%:*}
    expected=${spec#*:}
    configure_javm_shell "$shell" > "$tmp/shell-$shell.out" 2>&1 ||
        fail "configure_javm_shell $shell failed"
    case "$shell" in
        fish) rc="$REAL_HOME/.config/fish/config.fish" ;;
        bash) rc="$REAL_HOME/.bashrc" ;;
        zsh)  rc="$REAL_HOME/.zshrc" ;;
    esac
    [[ -f "$rc" ]] || fail "shell config missing for $shell: $rc"
    grep -Fq -- "$expected" "$rc" ||
        fail "shell integration line missing for $shell"
    configure_javm_shell "$shell" > "$tmp/shell-$shell-again.out" 2>&1 ||
        fail "second configure_javm_shell $shell failed"
    [[ $(grep -Fc 'javm init' "$rc") -eq 1 ]] ||
        fail "javm shell integration duplicated for $shell"
done
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'shell integration recorded a failure'

echo 'PASS: dev installs javm from a SHA-256-verified release and wires shell integration'
