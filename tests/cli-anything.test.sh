#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# bash -n first: a broken function or heredoc here would break every later
# section, not just this one.
bash -n "$SCRIPT" || fail 'script has a bash syntax error'

assert_contains "$SCRIPT" 'section_cli-anything() {'
assert_contains "$SCRIPT" 'install_cli_anything_opencode_commands() {'

# It is an opt-in development tool, not a default: the postinstall must not add
# another always-on network package to every run.
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]cli-anything([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'cli-anything must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*cli-anything' "$SCRIPT"; then
    fail 'cli-anything must not be a default section'
fi
assert_contains "$SCRIPT" '"cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot"'
assert_contains "$SCRIPT" '[cli-anything]="CLI-Hub'

# CLI-Hub is a per-user uv tool: no system Python packages, no root runtime.
assert_contains "$SCRIPT" 'uv tool install cli-anything-hub'
assert_contains "$SCRIPT" 'uv tool update-shell'
assert_contains "$SCRIPT" 'cli-hub list'
assert_contains "$SCRIPT" 'cli-hub install'
assert_contains "$SCRIPT" 'uv tool upgrade cli-anything-hub'

# OpenCode 2 reads commands/; older builds use command/, and HARNESS.md must sit
# beside the command files because they reference it by relative path.
assert_contains "$SCRIPT" '.config/opencode/commands'
assert_contains "$SCRIPT" '.config/opencode/command'
assert_contains "$SCRIPT" 'opencode-commands/$f'
assert_contains "$SCRIPT" 'cli-anything-plugin/HARNESS.md'

assert_contains "$README" '| `cli-anything`'
assert_contains "$README" 'cli-hub'
assert_contains "$README" 'HARNESS.md'

# Exercise the helper with a mocked curl: the command files must land in the
# user's OpenCode commands directory and the old singular path must still work.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^install_cli_anything_opencode_commands\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/fn.sh"
[[ -s "$tmp/fn.sh" ]] || fail 'could not extract install_cli_anything_opencode_commands'

REAL_HOME="$tmp/home"
REAL_USER=$(id -un)
mkdir -p "$REAL_HOME/.config/opencode"

curl() {
    local out=''
    while (( $# )); do
        case "$1" in
            -o) out="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    [[ -n "$out" ]] || return 1
    printf 'fixture\n' > "$out"
}

source "$tmp/fn.sh"

install_cli_anything_opencode_commands ||
    fail 'helper failed for the commands/ layout'
for f in cli-anything.md cli-anything-refine.md cli-anything-test.md \
         cli-anything-validate.md cli-anything-list.md HARNESS.md; do
    [[ -f "$REAL_HOME/.config/opencode/commands/$f" ]] ||
        fail "missing commands/$f"
done

rm -rf "$REAL_HOME/.config/opencode/commands"
mkdir -p "$REAL_HOME/.config/opencode/command"
install_cli_anything_opencode_commands ||
    fail 'helper failed for the legacy command/ layout'
[[ -f "$REAL_HOME/.config/opencode/command/cli-anything.md" ]] ||
    fail 'legacy command/ layout was not used'
[[ -f "$REAL_HOME/.config/opencode/command/HARNESS.md" ]] ||
    fail 'HARNESS.md was not copied with the commands'

echo 'PASS: CLI-Anything section installs CLI-Hub and OpenCode commands'
