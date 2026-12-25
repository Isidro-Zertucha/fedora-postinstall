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

assert_contains "$SCRIPT" 'section_engram() {'
assert_contains "$SCRIPT" 'ENGRAM_VERSION="v3.7.2"'
assert_contains "$SCRIPT" 'ENGRAM_SHA256_AMD64="8db9d5db1c1574b8b830aac4ffbe86c024014aed6b9a3f0406ac3361a152cdf0"'
assert_contains "$SCRIPT" 'ENGRAM_SHA256_ARM64="cdbbcb68d3e842d3e52e27edccef55e6fe98ce3cdbc90cd79894323b029efb50"'
assert_not_contains "$SCRIPT" "'\$bin' setup codex"
assert_not_contains "$SCRIPT" "'\$bin' setup claude-code"
assert_not_contains "$SCRIPT" 'engram_configure_codex'
assert_not_contains "$SCRIPT" 'engram_configure_claude'
assert_contains "$SCRIPT" '[engram]="persistent memory for OpenCode (SQLite + MCP)"'
assert_contains "$SCRIPT" '"cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]engram([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'engram must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*engram' "$SCRIPT"; then
    fail 'engram must not be a default section'
fi
assert_contains "$README" '| `engram`'

# The binary is pinned and verified, never a latest lookup.
assert_contains "$SCRIPT" 'engram_${version}_linux_${arch}.tar.gz'
assert_contains "$SCRIPT" 'sha256sum -c -'
assert_contains "$SCRIPT" 'plugin_sha256='

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^# --- agent-skills helpers/ { p=1 } p { print } /^# --- end agent-skills/ { exit }' \
    "$SCRIPT" > "$tmp/skills.sh"
awk '/^# --- engram helpers/ { p=1 } p { print } /^# --- end engram/ { exit }' \
    "$SCRIPT" > "$tmp/engram.sh"
awk '/^section_engram\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/skills.sh" && -s "$tmp/engram.sh" && -s "$tmp/section.sh" ]] ||
    fail 'could not extract the engram helpers'

unset XDG_CONFIG_HOME
REAL_USER=$(id -un)
REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME"
warn() { printf 'WARN %s\n' "$*"; }
ok() { printf 'OK %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
log() { :; }
header() { :; }
FAILED_STEPS=()
LOG_FILE="$tmp/install.log"
SETUP_LOG="$tmp/setup.log"
: > "$SETUP_LOG"

# A tarball shaped like the release: one executable named engram.
mkdir -p "$tmp/build" "$tmp/bin"
printf '#!/usr/bin/env bash\nprintf "engram 9.9.9\\n"\n' > "$tmp/build/engram"
chmod +x "$tmp/build/engram"
FIXTURE_TGZ="$tmp/engram.tar.gz"
tar -czf "$FIXTURE_TGZ" -C "$tmp/build" engram
FIXTURE_SHA=$(sha256sum "$FIXTURE_TGZ" | awk '{ print $1 }')

ENGRAM_VERSION="v9.9.9"
ENGRAM_SHA256_AMD64="$FIXTURE_SHA"
ENGRAM_SHA256_ARM64="$FIXTURE_SHA"
CURL_CALLS=0
curl() {
    local out=''
    while (( $# )); do
        case "$1" in
            -o) out="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    [[ -n "$out" ]] || return 1
    CURL_CALLS=$((CURL_CALLS + 1))
    cp "$FIXTURE_TGZ" "$out"
}

# The setup shim records calls and writes the plugin, like the real CLI.
as_user() {
    case "$1" in
        *"setup opencode"*)
            printf 'opencode\n' >> "$SETUP_LOG"
            mkdir -p "$REAL_HOME/.config/opencode/plugins"
            printf 'plugin fixture\n' > "$REAL_HOME/.config/opencode/plugins/engram.ts"
            ;;
        *"setup codex"*|*"setup claude-code"*) return 1 ;;
        *doctor*) return 0 ;;
    esac
    return 0
}

source "$tmp/skills.sh"
source "$tmp/engram.sh"

[[ $(engram_arch) == amd64 || $(engram_arch) == arm64 ]] ||
    fail 'engram_arch did not map the host architecture'

# 1. Download and checksum verification.
path=$(engram_download) || fail 'engram_download failed'
[[ -x "$path" ]] || fail 'the downloaded engram is not executable'
[[ $("$path" version) == 'engram 9.9.9' ]] || fail 'the downloaded binary does not run'
rm -rf "$(dirname "$path")"

ENGRAM_SHA256_AMD64="0000000000000000000000000000000000000000000000000000000000000000"
if path=$(engram_download 2>/dev/null); then
    fail 'a bad checksum was accepted'
fi
[[ -n "$path" ]] && fail 'engram_download printed a path after a bad checksum'
ENGRAM_SHA256_AMD64="$FIXTURE_SHA"

# 2. Install, then a second call must not download again.
install_engram_binary "$tmp/bin/engram" || fail 'install_engram_binary failed'
[[ $("$tmp/bin/engram" version) == 'engram 9.9.9' ]] || fail 'installed binary is wrong'
calls=$CURL_CALLS
install_engram_binary "$tmp/bin/engram" || fail 'install_engram_binary is not idempotent'
[[ "$calls" -eq "$CURL_CALLS" ]] || fail 'a matching version was downloaded again'

# 3. Setup runs once, then the marker skips it. Editing the plugin or bumping
#    the recorded version forces setup again.
configure_engram_opencode "$tmp/bin/engram" || fail 'configure_engram_opencode failed'
[[ $(wc -l < "$SETUP_LOG") -eq 1 ]] || fail 'setup did not run exactly once'
marker="$REAL_HOME/.config/opencode/engram-setup/setup"
[[ -f "$marker" ]] || fail 'setup marker missing'
assert_contains "$marker" 'version=9.9.9'
assert_contains "$marker" 'plugin_sha256='

configure_engram_opencode "$tmp/bin/engram" || fail 'second configure failed'
[[ $(wc -l < "$SETUP_LOG") -eq 1 ]] || fail 'the marker did not skip a second setup'

printf 'locally changed\n' >> "$REAL_HOME/.config/opencode/plugins/engram.ts"
configure_engram_opencode "$tmp/bin/engram" || fail 'configure after plugin edit failed'
[[ $(wc -l < "$SETUP_LOG") -eq 2 ]] || fail 'a changed plugin did not trigger setup'

sed -i 's/^version=.*/version=0/' "$marker"
configure_engram_opencode "$tmp/bin/engram" || fail 'configure after version bump failed'
[[ $(wc -l < "$SETUP_LOG") -eq 3 ]] || fail 'a version bump did not trigger setup'

# 3b. Legacy Claude Code/Codex markers are left untouched and warn with exact
#     manual cleanup commands.
state_dir="$REAL_HOME/.config/opencode/engram-setup"
: > "$state_dir/codex"
: > "$state_dir/claude-code"
legacy_out=$(engram_warn_legacy_agents)
assert_contains <(printf '%s\n' "$legacy_out") 'claude mcp remove engram --scope user'
assert_contains <(printf '%s\n' "$legacy_out") 'claude plugin uninstall engram@engram --scope user'
assert_contains <(printf '%s\n' "$legacy_out") 'claude plugin marketplace remove engram'
assert_contains <(printf '%s\n' "$legacy_out") 'codex mcp remove engram'
assert_contains <(printf '%s\n' "$legacy_out") 'codex plugin remove engram@engram'
assert_contains <(printf '%s\n' "$legacy_out") 'codex plugin marketplace remove engram'
[[ -f "$state_dir/codex" && -f "$state_dir/claude-code" ]] ||
    fail 'legacy marker files should not be removed automatically'
rm -f "$state_dir/codex" "$state_dir/claude-code"

# 4. Engram without OpenCode 2 must not install or configure anything, even if
#    Claude Code and Codex CLI are present.
SENTINEL="$tmp/SHOULD_NOT_EXIST"
source "$tmp/section.sh"
opencode_major_version() { :; }
claude_cli_present() { return 0; }
codex_cli_present() { return 0; }
install_engram_binary() { : > "$SENTINEL"; }
configure_engram_opencode() { : > "$SENTINEL"; }
section_engram >/dev/null 2>&1
[[ ! -e "$SENTINEL" ]] || fail 'engram touched the system without OpenCode 2'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'missing OpenCode should be a warning, not a failure'

# 5. With OpenCode 2 present, the section installs and configures OpenCode only.
: > "$SETUP_LOG"
opencode_major_version() { printf '2\n'; }
engram_arch() { printf 'amd64\n'; }
install_engram_binary() { printf 'installed\n' >> "$SETUP_LOG"; }
configure_engram_opencode() { printf 'opencode\n' >> "$SETUP_LOG"; }
as_user() { return 0; }
opencode_bin() { :; }
step_soft() { :; }
section_engram >/dev/null 2>&1
[[ $(grep -c '^installed$' "$SETUP_LOG") -eq 1 ]] || fail 'binary was not installed with OpenCode 2 present'
[[ $(grep -c '^opencode$' "$SETUP_LOG") -eq 1 ]] || fail 'OpenCode was not configured exactly once'
[[ $(wc -l < "$SETUP_LOG") -eq 2 ]] || fail 'unexpected extra setup calls'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'OpenCode setup should not fail'

echo 'PASS: engram installs a pinned, checksum-verified binary and configures OpenCode only'
