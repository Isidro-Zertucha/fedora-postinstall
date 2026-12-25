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

# Android SDK is an opt-in Development section: command-line tools only (no
# Android Studio), pinned release with SHA-256 verification, javm supplies JDK.
assert_contains "$SCRIPT" 'section_android-sdk() {'
assert_contains "$SCRIPT" 'install_android_sdk_user() {'
assert_contains "$SCRIPT" 'install_android_cmdline_tools() {'
assert_contains "$SCRIPT" 'configure_android_shell() {'
assert_contains "$SCRIPT" 'configure_fvm_shell() {'
assert_contains "$SCRIPT" 'ANDROID_CMDLINE_TOOLS_VERSION="17093898"'
assert_contains "$SCRIPT" 'ANDROID_CMDLINE_TOOLS_SHA256="c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3"'
assert_contains "$SCRIPT" 'ANDROID_SDK_PLATFORM="android-36"'
assert_contains "$SCRIPT" 'ANDROID_BUILD_TOOLS="36.0.0"'
assert_contains "$SCRIPT" 'https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS_VERSION}_latest.zip'
assert_contains "$SCRIPT" 'printf '\''%s  %s\n'\'' "$ANDROID_CMDLINE_TOOLS_SHA256" "$archive"'
assert_contains "$SCRIPT" 'sha256sum -c -'
assert_contains "$SCRIPT" '--licenses'
assert_contains "$SCRIPT" '"platform-tools" "platforms;$ANDROID_SDK_PLATFORM" "build-tools;$ANDROID_BUILD_TOOLS"'
assert_contains "$SCRIPT" 'export ANDROID_HOME="$HOME/Android/Sdk"'
assert_contains "$SCRIPT" 'set -gx ANDROID_HOME "$HOME/Android/Sdk"'
assert_contains "$SCRIPT" '[android-sdk]="Android SDK command-line tools + platform/build-tools (no Android Studio)"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]android-sdk([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'android-sdk must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*android-sdk' "$SCRIPT"; then
    fail 'android-sdk must not be a default section'
fi
if ! grep -Fq 'context7 android-sdk kotlin deskdive godot"' "$SCRIPT"; then
    fail 'android-sdk must be in the Development category'
fi

section=$(awk -v start="section_android-sdk() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_android-sdk'
for forbidden in 'android-studio' 'com.google.AndroidStudio' 'snap install' 'dnf -y install flutter'; do
    if grep -Fq -- "$forbidden" <<<"$section"; then
        fail "android-sdk must not install Android Studio/Flutter via $forbidden"
    fi
done
grep -Fq 'install_android_sdk_user' <<<"$section" ||
    fail 'android-sdk section must call install_android_sdk_user'

assert_contains "$README" '| `android-sdk` |'
assert_contains "$README" 'Android SDK without Android Studio'
assert_contains "$README" 'cmdline-tools'
assert_contains "$README" 'android-36'
assert_contains "$README" 'build-tools;36.0.0'
assert_contains "$README" 'ANDROID_HOME'
assert_contains "$README" 'javm'
assert_contains "$README" 'FVM'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

extract_fn() {
    awk -v start="$1() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' \
        "$SCRIPT"
}

extract_fn append_shell_block > "$tmp/shell-block.sh"
extract_fn configure_android_shell > "$tmp/android-shell.sh"
extract_fn ensure_javm_lts_jdk > "$tmp/ensure-javm.sh"
extract_fn install_android_cmdline_tools > "$tmp/cmdline.sh"
extract_fn android_sdkmanager_accept > "$tmp/accept.sh"
extract_fn android_sdkmanager_install > "$tmp/install-pkgs.sh"
extract_fn install_android_sdk_user > "$tmp/sdk-user.sh"
for f in shell-block android-shell ensure-javm cmdline accept install-pkgs sdk-user; do
    [[ -s "$tmp/$f.sh" ]] || fail "could not extract $f helper"
done

REAL_USER=$(id -un)
warn() { printf 'WARN %s\n' "$*"; }
ok()   { printf 'OK %s\n' "$*"; }
err()  { printf 'ERR %s\n' "$*" >&2; }
step() {
    local desc="$1"; shift
    if "$@"; then ok "$desc"; else err "FAILED: $desc"; FAILED_STEPS+=("$desc"); fi
}
FAILED_STEPS=()
as_user() { bash -c "$1"; }

source "$tmp/shell-block.sh"
source "$tmp/android-shell.sh"

# 1. Android environment is added once per shell, including ANDROID_HOME and
# both SDK bin directories.
REAL_HOME="$tmp/shell-home"
mkdir -p "$REAL_HOME"
for spec in \
    'bash:.bashrc:export ANDROID_HOME="$HOME/Android/Sdk"; export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"' \
    'zsh:.zshrc:export ANDROID_HOME="$HOME/Android/Sdk"; export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"' \
    'fish:.config/fish/config.fish:set -gx ANDROID_HOME "$HOME/Android/Sdk"; set -gx PATH "$ANDROID_HOME/cmdline-tools/latest/bin" "$ANDROID_HOME/platform-tools" $PATH'; do
    shell=${spec%%:*}
    rest=${spec#*:}
    rc="$REAL_HOME/${rest%%:*}"
    expected=${rest#*:}
    configure_android_shell "$shell" > "$tmp/android-shell-$shell.out" 2>&1 ||
        fail "configure_android_shell $shell failed"
    grep -Fq -- "$expected" "$rc" ||
        fail "Android shell setup missing for $shell"
    configure_android_shell "$shell" > "$tmp/android-shell-$shell-again.out" 2>&1 ||
        fail "second configure_android_shell $shell failed"
    [[ $(grep -Fc 'Android SDK environment (fedora-postinstall)' "$rc") -eq 1 ]] ||
        fail "Android shell setup duplicated for $shell"
done
configure_android_shell tcsh > "$tmp/android-shell-unknown.out" 2>&1 ||
    fail 'unknown shell should warn, not fail'
grep -Fq 'not recognised' "$tmp/android-shell-unknown.out" ||
    fail 'unknown Android shell warning was not printed'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'Android shell setup recorded a failure'

# Fixture zip shaped like Google's commandlinetools archive: cmdline-tools/ at
# the root. The fake sdkmanager logs its arguments and creates platform-tools.
mkdir -p "$tmp/fixture/cmdline-tools/bin" "$tmp/fixture/cmdline-tools/lib"
cat > "$tmp/fixture/cmdline-tools/bin/sdkmanager" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$SDK_TEST_LOG"
printf 'JAVA_HOME=%s\nANDROID_HOME=%s\nANDROID_SDK_ROOT=%s\n' \
    "${JAVA_HOME:-}" "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" >> "$SDK_TEST_LOG"
if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$ANDROID_HOME/platform-tools"
    printf '#!/bin/sh\nexit 0\n' > "$ANDROID_HOME/platform-tools/adb"
    chmod +x "$ANDROID_HOME/platform-tools/adb"
fi
EOF
chmod +x "$tmp/fixture/cmdline-tools/bin/sdkmanager"
printf 'fixture library\n' > "$tmp/fixture/cmdline-tools/lib/tools.jar"
FIXTURE_ZIP="$tmp/commandlinetools.zip"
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
mkdir -p "$REAL_HOME"
ANDROID_CMDLINE_TOOLS_VERSION="17093898"
ANDROID_CMDLINE_TOOLS_SHA256="$FIXTURE_SHA"
ANDROID_SDK_PLATFORM="android-36"
ANDROID_BUILD_TOOLS="36.0.0"
JAVA_LTS_VERSION="25"
CALL_LOG="$tmp/curl.log"
: > "$CALL_LOG"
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
    cp "$FIXTURE_ZIP" "$out"
}

source "$tmp/ensure-javm.sh"
source "$tmp/cmdline.sh"
source "$tmp/accept.sh"
source "$tmp/install-pkgs.sh"
source "$tmp/sdk-user.sh"

# 2. Fresh command-line tools install downloads the pinned archive, verifies
# SHA-256, unpacks into the user's SDK and is idempotent afterwards.
install_android_cmdline_tools > "$tmp/cmdline-fresh.out" 2>&1 ||
    fail "install_android_cmdline_tools failed: $(<"$tmp/cmdline-fresh.out")"
sdk="$REAL_HOME/Android/Sdk"
[[ -x "$sdk/cmdline-tools/latest/bin/sdkmanager" ]] ||
    fail 'sdkmanager was not installed under ~/Android/Sdk'
[[ -f "$sdk/cmdline-tools/latest/lib/tools.jar" ]] ||
    fail 'command-line tools payload was not extracted'
grep -Fq 'commandlinetools-linux-17093898_latest.zip' "$CALL_LOG" ||
    fail 'command-line tools URL did not use the pinned release'
grep -Fq 'OK Android command-line tools 17093898 installed' "$tmp/cmdline-fresh.out" ||
    fail 'cmdline-tools install did not report success'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'fresh cmdline-tools install recorded a failure'

: > "$CALL_LOG"
install_android_cmdline_tools > "$tmp/cmdline-second.out" 2>&1 ||
    fail 'second install_android_cmdline_tools failed'
grep -Fq 'already present' "$tmp/cmdline-second.out" ||
    fail 'second cmdline-tools run did not report the existing install'
[[ ! -s "$CALL_LOG" ]] || fail 'second cmdline-tools run made network calls'

# 3. A bad checksum aborts before extracting anything.
rm -rf "$REAL_HOME/Android"
FAILED_STEPS=()
ANDROID_CMDLINE_TOOLS_SHA256="0000000000000000000000000000000000000000000000000000000000000000"
if install_android_cmdline_tools > "$tmp/cmdline-badsha.out" 2>&1; then
    fail 'install_android_cmdline_tools accepted a bad checksum'
fi
ANDROID_CMDLINE_TOOLS_SHA256="$FIXTURE_SHA"
grep -Fq 'SHA-256 verification' "$tmp/cmdline-badsha.out" ||
    fail 'cmdline-tools checksum failure was not reported'
[[ ! -e "$sdk/cmdline-tools/latest/bin/sdkmanager" ]] ||
    fail 'cmdline-tools was installed despite a bad checksum'
[[ " ${FAILED_STEPS[*]:-} " == *'android-sdk (cmdline-tools checksum mismatch)'* ]] ||
    fail 'cmdline-tools checksum failure was not recorded'

# 4. Full SDK setup uses the javm LTS JDK and installs exactly the pinned
# packages; no Android Studio or system Java touch.
rm -rf "$REAL_HOME/Android"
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
SDK_TEST_LOG="$tmp/sdk.log"
export SDK_TEST_LOG
: > "$SDK_TEST_LOG"
configure_javm_shell() { ok 'javm shell stub'; }
install_javm_user() { fail 'install_javm_user must not run when javm exists'; }
install_javm_lts() { fail 'install_javm_lts must not run when LTS JDK exists'; }
FAILED_STEPS=()
install_android_sdk_user > "$tmp/sdk-user.out" 2>&1 ||
    fail "install_android_sdk_user failed: $(<"$tmp/sdk-user.out")"
[[ -x "$sdk/platform-tools/adb" ]] ||
    fail 'platform-tools/adb was not installed by sdkmanager'
grep -Fq -- '--licenses' "$SDK_TEST_LOG" ||
    fail 'sdkmanager --licenses was not called'
grep -Fq -- '--install platform-tools platforms;android-36 build-tools;36.0.0' "$SDK_TEST_LOG" ||
    fail 'sdkmanager did not install the pinned platform/build-tools'
grep -Fq "JAVA_HOME=$FAKE_JDK_HOME" "$SDK_TEST_LOG" ||
    fail 'sdkmanager did not run with the javm LTS JAVA_HOME'
grep -Fq "ANDROID_HOME=$sdk" "$SDK_TEST_LOG" ||
    fail 'sdkmanager did not run with the user ANDROID_HOME'
grep -Fq 'Android SDK ready' "$tmp/sdk-user.out" ||
    fail 'Android SDK setup did not report success'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'Android SDK setup recorded a failure'

# 5. Missing home warns and records a failure instead of crashing.
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
install_android_sdk_user > "$tmp/sdk-nohome.out" 2>&1 ||
    fail 'missing home should skip cleanly'
grep -Fq 'No home directory' "$tmp/sdk-nohome.out" ||
    fail 'missing home was not reported'
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == *'android-sdk (no home directory'* ]] ||
    fail 'missing home did not record an Android SDK failure'

echo 'PASS: android-sdk installs verified command-line tools and pinned SDK packages without Android Studio'
