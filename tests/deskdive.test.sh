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

# DeskDive is an opt-in Development section: latest Linux release tarball from
# GitHub with API SHA-256 verification, user-owned single binary and licenses,
# explicit agent registration only (never auto-edits agent/model configs).
assert_contains "$SCRIPT" 'section_deskdive() {'
assert_contains "$SCRIPT" 'install_deskdive_user() {'
assert_contains "$SCRIPT" 'configure_deskdive_shell() {'
assert_contains "$SCRIPT" 'latest_github_asset "lymvista/DeskDive" "$suffix"'
assert_contains "$SCRIPT" 'suffix="deskdive-${arch}-unknown-linux-gnu.tar.gz"'
assert_contains "$SCRIPT" 'x86_64|amd64) arch=x86_64'
assert_contains "$SCRIPT" 'aarch64|arm64) arch=aarch64'
assert_contains "$SCRIPT" 'sha256sum -c -'
assert_contains "$SCRIPT" '[deskdive]="DeskDive — native AI desktop control for coding agents (MCP, X11/Wayland)"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]deskdive([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'deskdive must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*deskdive' "$SCRIPT"; then
    fail 'deskdive must not be a default section'
fi
if ! grep -Fq 'context7 android-sdk kotlin deskdive godot"' "$SCRIPT"; then
    fail 'deskdive must be in the Development category'
fi

section=$(awk -v start="section_deskdive() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_deskdive'
grep -Fq 'install_deskdive_user' <<<"$section" ||
    fail 'deskdive section must call install_deskdive_user'
grep -Fq 'has_kde' <<<"$section" ||
    fail 'deskdive section must limit KDE registration to KDE'
grep -Fq 'register --overwrite' <<<"$section" ||
    fail 'deskdive section must register the KDE desktop entry'
if grep -Eq '(^|[;&[:space:]])deskdive[[:space:]]+connect|provider add|credential set' <<<"$section"; then
    fail 'deskdive must not auto-connect agents or write model credentials'
fi
if grep -Fq 'curl -fsSL https://raw.githubusercontent.com/lymvista/DeskDive/main/scripts/install.sh' "$SCRIPT"; then
    fail 'deskdive must download the verified release asset, not pipe upstream install.sh'
fi

assert_contains "$README" '| `deskdive` |'
assert_contains "$README" 'DeskDive'
assert_contains "$README" '~/.local/bin/deskdive'
assert_contains "$README" 'MIT/Apache'
assert_contains "$README" 'deskdive doctor'
assert_contains "$README" 'deskdive connect opencode'
assert_contains "$README" 'KDE KWin'
assert_contains "$README" 'update-all` does not replace it'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

extract_fn() {
    awk -v start="$1() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' \
        "$SCRIPT"
}

extract_fn append_shell_block > "$tmp/shell-block.sh"
extract_fn configure_local_bin_shell > "$tmp/local-bin-shell.sh"
extract_fn configure_deskdive_shell > "$tmp/deskdive-shell.sh"
extract_fn install_deskdive_user > "$tmp/deskdive-user.sh"
extract_fn section_deskdive > "$tmp/deskdive-section.sh"
for f in shell-block local-bin-shell deskdive-shell deskdive-user deskdive-section; do
    [[ -s "$tmp/$f.sh" ]] || fail "could not extract $f helper"
done

REAL_USER=$(id -un)
warn() { printf 'WARN %s\n' "$*"; }
ok()   { printf 'OK %s\n' "$*"; }
err()  { printf 'ERR %s\n' "$*" >&2; }
header() { printf 'HEADER %s\n' "$*"; }
FAILED_STEPS=()
as_user() { bash -c "$1"; }
step() {
    local desc="$1"; shift
    if "$@"; then ok "$desc"; else err "FAILED: $desc"; FAILED_STEPS+=("$desc"); fi
}

source "$tmp/shell-block.sh"
source "$tmp/local-bin-shell.sh"
source "$tmp/deskdive-shell.sh"
source "$tmp/deskdive-user.sh"
source "$tmp/deskdive-section.sh"

# 1. Shell setup adds ~/.local/bin once per shell and skips when already there.
REAL_HOME="$tmp/shell-home"
mkdir -p "$REAL_HOME"
for spec in \
    'bash:.bashrc:export PATH="$HOME/.local/bin:$PATH"' \
    'zsh:.zshrc:export PATH="$HOME/.local/bin:$PATH"' \
    'fish:.config/fish/config.fish:set -gx PATH "$HOME/.local/bin" $PATH'; do
    shell=${spec%%:*}
    rest=${spec#*:}
    rc="$REAL_HOME/${rest%%:*}"
    expected=${rest#*:}
    configure_deskdive_shell "$shell" > "$tmp/shell-$shell.out" 2>&1 ||
        fail "configure_deskdive_shell $shell failed"
    grep -Fq -- "$expected" "$rc" ||
        fail "DeskDive shell setup missing for $shell"
    configure_deskdive_shell "$shell" > "$tmp/shell-$shell-again.out" 2>&1 ||
        fail "second configure_deskdive_shell $shell failed"
    [[ $(grep -Fc 'deskdive shell setup (fedora-postinstall)' "$rc") -eq 1 ]] ||
        fail "DeskDive shell setup duplicated for $shell"
done
bash_rc="$tmp/shell-home/.bashrc"
before=$(sha256sum "$bash_rc")
configure_deskdive_shell bash > "$tmp/shell-existing.out" 2>&1 ||
    fail 'configure_deskdive_shell failed with ~/.local/bin already present'
[[ "$before" == "$(sha256sum "$bash_rc")" ]] ||
    fail 'configure_deskdive_shell edited an rc that already references ~/.local/bin'
grep -Fq 'already on PATH' "$tmp/shell-existing.out" ||
    fail 'existing ~/.local/bin setup was not reported'
configure_deskdive_shell tcsh > "$tmp/shell-unknown.out" 2>&1 ||
    fail 'unknown shell should warn, not fail'
grep -Fq 'not recognised' "$tmp/shell-unknown.out" ||
    fail 'unknown DeskDive shell warning was not printed'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'DeskDive shell setup recorded a failure'

# Fixture shaped like the official Linux tarball: deskdive + license files.
mkdir -p "$tmp/fixture/THIRD_PARTY_LICENSES"
cat > "$tmp/fixture/deskdive" <<'EOF'
#!/usr/bin/env bash
printf 'deskdive 0.4.2\n'
EOF
chmod +x "$tmp/fixture/deskdive"
printf 'MIT fixture\n' > "$tmp/fixture/LICENSE-MIT"
printf 'Apache fixture\n' > "$tmp/fixture/LICENSE-APACHE"
printf 'Notice fixture\n' > "$tmp/fixture/NOTICE"
printf 'third party\n' > "$tmp/fixture/THIRD_PARTY_LICENSES/example.txt"
FIXTURE_TGZ="$tmp/deskdive.tar.gz"
tar -czf "$FIXTURE_TGZ" -C "$tmp/fixture" \
    deskdive LICENSE-MIT LICENSE-APACHE NOTICE THIRD_PARTY_LICENSES
FIXTURE_SHA=$(sha256sum "$FIXTURE_TGZ" | awk '{ print $1 }')

REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME"
CALL_LOG="$tmp/curl.log"
: > "$CALL_LOG"
FAKE_UNAME="${FAKE_UNAME:-x86_64}"
uname() { printf '%s\n' "${FAKE_UNAME:-x86_64}"; }
latest_github_asset() {
    printf 'LATEST %s %s\n' "$1" "$2" >> "$CALL_LOG"
    if [[ "${LOOKUP_FAIL:-0}" == 1 ]]; then
        return 1
    fi
    printf '%s\t%s\n' "https://example.invalid/$2" "${LOOKUP_SHA:-$FIXTURE_SHA}"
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
    [[ "${CURL_FAIL:-0}" == 1 ]] && return 1
    [[ -n "$out" ]] || return 1
    cp "$FIXTURE_TGZ" "$out"
}

# 2. Fresh install resolves the x86_64 Linux asset, verifies SHA-256, installs
# the user-owned binary and licenses, and reports its version.
install_deskdive_user > "$tmp/fresh.out" 2>&1 ||
    fail "install_deskdive_user failed: $(<"$tmp/fresh.out")"
bin="$REAL_HOME/.local/bin/deskdive"
[[ -x "$bin" ]] || fail 'DeskDive binary was not installed in ~/.local/bin'
[[ $(bash "$bin" --version) == 'deskdive 0.4.2' ]] ||
    fail 'installed DeskDive fixture does not run'
for lic in LICENSE-MIT LICENSE-APACHE NOTICE; do
    [[ -f "$REAL_HOME/.local/share/doc/deskdive/$lic" ]] ||
        fail "DeskDive license $lic was not installed"
done
grep -Fq 'LATEST lymvista/DeskDive deskdive-x86_64-unknown-linux-gnu.tar.gz' "$CALL_LOG" ||
    fail 'DeskDive release lookup did not use the x86_64 Linux asset'
grep -Fq 'OK DeskDive deskdive 0.4.2 — installed at' "$tmp/fresh.out" ||
    fail 'DeskDive install did not report the binary version'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'fresh DeskDive install recorded a failure'

# 3. AArch64 maps to the aarch64 Linux asset; re-running replaces the binary.
rm -rf "$REAL_HOME/.local/bin/deskdive"
: > "$CALL_LOG"
FAKE_UNAME=aarch64 install_deskdive_user > "$tmp/arm.out" 2>&1 ||
    fail "aarch64 install_deskdive_user failed: $(<"$tmp/arm.out")"
grep -Fq 'LATEST lymvista/DeskDive deskdive-aarch64-unknown-linux-gnu.tar.gz' "$CALL_LOG" ||
    fail 'DeskDive aarch64 lookup did not use the aarch64 Linux asset'
[[ -x "$bin" ]] || fail 'DeskDive aarch64 binary was not installed'
FAKE_UNAME=x86_64 install_deskdive_user > "$tmp/second.out" 2>&1 ||
    fail 'second install_deskdive_user failed'
grep -Fq 'OK DeskDive deskdive 0.4.2' "$tmp/second.out" ||
    fail 'second DeskDive install did not succeed'

# 4. Bad checksum aborts before installing; download and lookup failures are
# reported; unsupported architecture is refused.
rm -rf "$REAL_HOME/.local/bin/deskdive" "$REAL_HOME/.local/share/doc/deskdive"
FAILED_STEPS=()
LOOKUP_SHA="0000000000000000000000000000000000000000000000000000000000000000" \
    install_deskdive_user > "$tmp/badsha.out" 2>&1 &&
    fail 'install_deskdive_user accepted a bad checksum'
grep -Fq 'SHA-256 verification' "$tmp/badsha.out" ||
    fail 'DeskDive checksum failure was not reported'
[[ ! -e "$bin" ]] || fail 'DeskDive was installed despite a bad checksum'
[[ " ${FAILED_STEPS[*]:-} " == *'deskdive (checksum mismatch)'* ]] ||
    fail 'DeskDive checksum failure was not recorded'

FAILED_STEPS=()
CURL_FAIL=1 install_deskdive_user > "$tmp/curl-fail.out" 2>&1 &&
    fail 'install_deskdive_user accepted a download failure'
grep -Fq 'Could not download DeskDive' "$tmp/curl-fail.out" ||
    fail 'DeskDive download failure was not reported'
[[ " ${FAILED_STEPS[*]:-} " == *'deskdive (download failed)'* ]] ||
    fail 'DeskDive download failure was not recorded'

FAILED_STEPS=()
LOOKUP_FAIL=1 install_deskdive_user > "$tmp/lookup.out" 2>&1 &&
    fail 'install_deskdive_user succeeded without a release asset'
grep -Fq 'Could not resolve the latest DeskDive release' "$tmp/lookup.out" ||
    fail 'DeskDive release lookup failure was not reported'
[[ " ${FAILED_STEPS[*]:-} " == *'deskdive (release lookup failed)'* ]] ||
    fail 'DeskDive release lookup failure was not recorded'

FAILED_STEPS=()
FAKE_UNAME=riscv64 install_deskdive_user > "$tmp/arch.out" 2>&1 &&
    fail 'install_deskdive_user accepted an unsupported architecture'
grep -Fq 'unsupported architecture' "$tmp/arch.out" ||
    fail 'DeskDive unsupported architecture was not reported'
[[ " ${FAILED_STEPS[*]:-} " == *'deskdive (unsupported architecture)'* ]] ||
    fail 'DeskDive unsupported architecture was not recorded'

# 5. Section registers only its own KDE entry when KDE is present; never calls
# deskdive connect for agents.
REAL_HOME="$tmp/section-home"
mkdir -p "$REAL_HOME/.local/bin"
printf '#!/bin/sh\nexit 0\n' > "$REAL_HOME/.local/bin/deskdive"
chmod +x "$REAL_HOME/.local/bin/deskdive"
AS_LOG="$tmp/as.log"
: > "$AS_LOG"
install_deskdive_user() { ok 'deskdive install stub'; return 0; }
configure_deskdive_shell() { ok 'deskdive shell stub'; }
has_kde() { return 0; }
as_user() { printf '%s\n' "$1" >> "$AS_LOG"; }
FAILED_STEPS=()
section_deskdive > "$tmp/section-kde.out" 2>&1 ||
    fail 'section_deskdive failed on KDE'
grep -Fq 'register --overwrite' "$AS_LOG" ||
    fail 'DeskDive KDE registration was not invoked'
if grep -Fq 'connect' "$AS_LOG"; then
    fail 'DeskDive section must not invoke connect automatically'
fi
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'KDE DeskDive section recorded a failure'

: > "$AS_LOG"
has_kde() { return 1; }
section_deskdive > "$tmp/section-nonkde.out" 2>&1 ||
    fail 'section_deskdive failed off KDE'
[[ ! -s "$AS_LOG" ]] || fail 'DeskDive registration ran outside KDE'

# 6. Missing home warns and records a failure instead of crashing.
source "$tmp/deskdive-user.sh"
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
install_deskdive_user > "$tmp/nohome.out" 2>&1 ||
    fail 'missing home should skip cleanly'
grep -Fq 'No home directory' "$tmp/nohome.out" ||
    fail 'missing home was not reported'
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == *'deskdive (no home directory'* ]] ||
    fail 'missing home did not record a DeskDive failure'

echo 'PASS: deskdive installs a SHA-256-verified binary, honors its licenses and keeps agent setup explicit'
