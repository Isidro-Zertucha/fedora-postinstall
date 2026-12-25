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

# Kotlin is an opt-in Development section: official compiler from GitHub with
# API SHA-256 verification, javm JDK, user-owned install under ~/.local.
assert_contains "$SCRIPT" 'section_kotlin() {'
assert_contains "$SCRIPT" 'install_kotlin_user() {'
assert_contains "$SCRIPT" 'configure_kotlin_shell() {'
assert_contains "$SCRIPT" 'ensure_javm_lts_jdk() {'
assert_contains "$SCRIPT" 'latest_github_asset "JetBrains/kotlin" "kotlin-compiler-[0-9]*.zip"'
assert_contains "$SCRIPT" 'sha256sum -c -'
assert_contains "$SCRIPT" '[kotlin]="Kotlin compiler + JDK via javm (kotlinc/kotlin, Gradle wrapper per project)"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]kotlin([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'kotlin must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*kotlin' "$SCRIPT"; then
    fail 'kotlin must not be a default section'
fi
if ! grep -Fq 'android-sdk kotlin deskdive godot"' "$SCRIPT"; then
    fail 'kotlin must be in the Development category'
fi

section=$(awk -v start="section_kotlin() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_kotlin'
grep -Fq 'install_kotlin_user' <<<"$section" ||
    fail 'kotlin section must call install_kotlin_user'
for forbidden in 'sdkman' 'snap install' 'curl -fsSL https://sh.rustup' 'gradle -y'; do
    if grep -Fq -- "$forbidden" <<<"$section"; then
        fail "kotlin section must not run $forbidden"
    fi
done

assert_contains "$README" '| `kotlin` |'
assert_contains "$README" 'Kotlin by JetBrains'
assert_contains "$README" 'kotlinc'
assert_contains "$README" 'Gradle projects use their own wrapper'
assert_contains "$README" 'javm'
assert_contains "$README" 'SDKMAN'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

extract_fn() {
    awk -v start="$1() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' \
        "$SCRIPT"
}

extract_fn append_shell_block > "$tmp/shell-block.sh"
extract_fn configure_local_bin_shell > "$tmp/local-bin-shell.sh"
extract_fn configure_kotlin_shell > "$tmp/kotlin-shell.sh"
extract_fn ensure_javm_lts_jdk > "$tmp/ensure-javm.sh"
extract_fn install_kotlin_user > "$tmp/kotlin-user.sh"
for f in shell-block local-bin-shell kotlin-shell ensure-javm kotlin-user; do
    [[ -s "$tmp/$f.sh" ]] || fail "could not extract $f helper"
done

REAL_USER=$(id -un)
warn() { printf 'WARN %s\n' "$*"; }
ok()   { printf 'OK %s\n' "$*"; }
err()  { printf 'ERR %s\n' "$*" >&2; }
FAILED_STEPS=()
JAVA_LTS_VERSION=25
JAVM_LTS_HOME=""
as_user() { bash -c "$1"; }
rpm() { return 1; }

source "$tmp/shell-block.sh"
source "$tmp/local-bin-shell.sh"
source "$tmp/kotlin-shell.sh"

# 1. Kotlin shell setup adds ~/.local/bin once for bash/zsh/fish, and skips
# adding a second line when FVM already put it on PATH.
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
    configure_kotlin_shell "$shell" > "$tmp/kotlin-shell-$shell.out" 2>&1 ||
        fail "configure_kotlin_shell $shell failed"
    grep -Fq -- "$expected" "$rc" ||
        fail "Kotlin shell setup missing for $shell"
    configure_kotlin_shell "$shell" > "$tmp/kotlin-shell-$shell-again.out" 2>&1 ||
        fail "second configure_kotlin_shell $shell failed"
    [[ $(grep -Fc 'kotlin shell setup (fedora-postinstall)' "$rc") -eq 1 ]] ||
        fail "Kotlin shell setup duplicated for $shell"
done
bash_rc="$tmp/shell-home/.bashrc"
before=$(sha256sum "$bash_rc")
configure_kotlin_shell bash > "$tmp/kotlin-shell-existing.out" 2>&1 ||
    fail 'configure_kotlin_shell failed with ~/.local/bin already present'
[[ "$before" == "$(sha256sum "$bash_rc")" ]] ||
    fail 'configure_kotlin_shell edited an rc that already references ~/.local/bin'
grep -Fq 'already on PATH' "$tmp/kotlin-shell-existing.out" ||
    fail 'existing ~/.local/bin setup was not reported'
configure_kotlin_shell tcsh > "$tmp/kotlin-shell-unknown.out" 2>&1 ||
    fail 'unknown shell should warn, not fail'
grep -Fq 'not recognised' "$tmp/kotlin-shell-unknown.out" ||
    fail 'unknown Kotlin shell warning was not printed'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'Kotlin shell setup recorded a failure'

# Fixture shaped like kotlin-compiler-<version>.zip: kotlinc/ at the root.
mkdir -p "$tmp/fixture/kotlinc/bin" "$tmp/fixture/kotlinc/lib"
cat > "$tmp/fixture/kotlinc/bin/kotlinc" <<'EOF'
#!/usr/bin/env bash
printf 'info: kotlinc-jvm 2.5.0 (JRE 25)\n' >&2
EOF
cat > "$tmp/fixture/kotlinc/bin/kotlin" <<'EOF'
#!/usr/bin/env bash
printf 'Kotlin version 2.5.0 (JRE 25)\n' >&2
EOF
chmod +x "$tmp/fixture/kotlinc/bin/kotlinc" "$tmp/fixture/kotlinc/bin/kotlin"
printf 'fixture stdlib\n' > "$tmp/fixture/kotlinc/lib/kotlin-stdlib.jar"
FIXTURE_ZIP="$tmp/kotlin-compiler.zip"
python3 - "$tmp/fixture" "$FIXTURE_ZIP" <<'PY'
import os, sys, zipfile
root, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for base, _, files in os.walk(root):
        for name in files:
            path = os.path.join(base, name)
            arc = os.path.relpath(path, root)
            info = zipfile.ZipInfo(arc)
            info.external_attr = (os.stat(path).st_mode & 0xFFFF) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(path, "rb") as fh:
                z.writestr(info, fh.read())
PY
FIXTURE_SHA=$(sha256sum "$FIXTURE_ZIP" | awk '{ print $1 }')

REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME/.local/bin" "$tmp/jdk"
cat > "$REAL_HOME/.local/bin/javm" <<'EOF'
#!/usr/bin/env bash
if [[ "${1:-}" == "which" && "${2:-}" == "--home" && "${3:-}" == "temurin@25" ]]; then
    printf '%s\n' "$FAKE_JDK_HOME"
    exit 0
fi
if [[ "${1:-}" == "which" && "${2:-}" == "temurin@25" && -z "${3:-}" ]]; then
    exit 0
fi
exit 1
EOF
chmod +x "$REAL_HOME/.local/bin/javm"
FAKE_JDK_HOME="$tmp/jdk"
export FAKE_JDK_HOME
mkdir -p "$REAL_HOME/.sdkman/candidates/kotlin"
printf 'keep me\n' > "$REAL_HOME/.sdkman/candidates/kotlin/old"
CALL_LOG="$tmp/curl.log"
: > "$CALL_LOG"
latest_github_asset() {
    printf 'LATEST %s %s\n' "$1" "$2" >> "$CALL_LOG"
    if [[ "${LOOKUP_FAIL:-0}" == 1 ]]; then
        return 1
    fi
    printf '%s\t%s\n' "https://example.invalid/kotlin-compiler-2.5.0.zip" \
        "${LOOKUP_SHA:-$FIXTURE_SHA}"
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
    cp "$FIXTURE_ZIP" "$out"
}
configure_javm_shell() { :; }
install_javm_user() { fail 'install_javm_user must not run when javm exists'; }
install_javm_lts() { fail 'install_javm_lts must not run when LTS JDK exists'; }

source "$tmp/ensure-javm.sh"
source "$tmp/kotlin-user.sh"

# 2. Fresh install resolves the latest compiler, verifies SHA-256, installs it
# under ~/.local/opt/kotlinc, links both commands and leaves old SDKMAN Kotlin
# untouched with a manual removal warning.
install_kotlin_user > "$tmp/kotlin-fresh.out" 2>&1 ||
    fail "install_kotlin_user failed: $(<"$tmp/kotlin-fresh.out")"
[[ -x "$REAL_HOME/.local/opt/kotlinc/bin/kotlinc" ]] ||
    fail 'kotlinc was not installed under ~/.local/opt/kotlinc'
[[ -f "$REAL_HOME/.local/opt/kotlinc/lib/kotlin-stdlib.jar" ]] ||
    fail 'Kotlin compiler payload was not extracted'
[[ -L "$REAL_HOME/.local/bin/kotlinc" ]] || fail 'kotlinc link missing'
[[ -L "$REAL_HOME/.local/bin/kotlin" ]] || fail 'kotlin link missing'
[[ "$(readlink -f "$REAL_HOME/.local/bin/kotlinc")" == "$REAL_HOME/.local/opt/kotlinc/bin/kotlinc" ]] ||
    fail 'kotlinc link does not point at the installed compiler'
[[ "$(readlink -f "$REAL_HOME/.local/bin/kotlin")" == "$REAL_HOME/.local/opt/kotlinc/bin/kotlin" ]] ||
    fail 'kotlin link does not point at the installed runner'
grep -Fq 'LATEST JetBrains/kotlin kotlin-compiler-[0-9]*.zip' "$CALL_LOG" ||
    fail 'Kotlin release lookup did not use the compiler zip glob'
grep -Fq 'Old SDKMAN Kotlin directory found' "$tmp/kotlin-fresh.out" ||
    fail 'old SDKMAN Kotlin warning was not printed'
grep -Fq "rm -rf '$REAL_HOME/.sdkman/candidates/kotlin'" "$tmp/kotlin-fresh.out" ||
    fail 'old SDKMAN Kotlin removal command was not supplied'
[[ -f "$REAL_HOME/.sdkman/candidates/kotlin/old" ]] ||
    fail 'old SDKMAN Kotlin directory was deleted automatically'
grep -Fq 'OK Kotlin info: kotlinc-jvm 2.5.0' "$tmp/kotlin-fresh.out" ||
    fail 'Kotlin install did not report the compiler version'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'fresh Kotlin install recorded a failure'

# 3. Re-running replaces the compiler cleanly and cleans staging directories.
: > "$CALL_LOG"
install_kotlin_user > "$tmp/kotlin-second.out" 2>&1 ||
    fail "second install_kotlin_user failed: $(<"$tmp/kotlin-second.out")"
grep -Fq 'OK Kotlin info: kotlinc-jvm 2.5.0' "$tmp/kotlin-second.out" ||
    fail 'second Kotlin install did not succeed'
[[ -z "$(find "$REAL_HOME/.local/opt" -maxdepth 1 -name '.kotlinc.new.*' -print -quit)" ]] ||
    fail 'Kotlin staging directory was left behind'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'second Kotlin install recorded a failure'

# 4. A bad checksum aborts before installing, lookup failures are reported.
rm -rf "$REAL_HOME/.local/opt" "$REAL_HOME/.local/bin/kotlinc" "$REAL_HOME/.local/bin/kotlin"
FAILED_STEPS=()
LOOKUP_SHA="0000000000000000000000000000000000000000000000000000000000000000" \
    install_kotlin_user > "$tmp/kotlin-badsha.out" 2>&1 &&
    fail 'install_kotlin_user accepted a bad checksum'
grep -Fq 'SHA-256 verification' "$tmp/kotlin-badsha.out" ||
    fail 'Kotlin checksum failure was not reported'
[[ ! -e "$REAL_HOME/.local/opt/kotlinc" ]] ||
    fail 'Kotlin was installed despite a bad checksum'
[[ " ${FAILED_STEPS[*]:-} " == *'kotlin (checksum mismatch)'* ]] ||
    fail 'Kotlin checksum failure was not recorded'

FAILED_STEPS=()
LOOKUP_FAIL=1 install_kotlin_user > "$tmp/kotlin-lookup.out" 2>&1 &&
    fail 'install_kotlin_user succeeded without a release asset'
grep -Fq 'Could not resolve the latest Kotlin compiler release' "$tmp/kotlin-lookup.out" ||
    fail 'Kotlin release lookup failure was not reported'
[[ " ${FAILED_STEPS[*]:-} " == *'kotlin (release lookup failed)'* ]] ||
    fail 'Kotlin release lookup failure was not recorded'

# 5. Missing home warns and records a failure instead of crashing.
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
install_kotlin_user > "$tmp/kotlin-nohome.out" 2>&1 ||
    fail 'missing home should skip cleanly'
grep -Fq 'No home directory' "$tmp/kotlin-nohome.out" ||
    fail 'missing home was not reported'
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == *'kotlin (no home directory'* ]] ||
    fail 'missing home did not record a Kotlin failure'

echo 'PASS: kotlin installs a SHA-256-verified compiler with javm JDK and links kotlinc/kotlin'
