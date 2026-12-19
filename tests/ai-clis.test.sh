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

# Claude Code and Codex CLI are first-class picker items next to OpenCode.
assert_contains "$SCRIPT" 'section_claude() {'
assert_contains "$SCRIPT" 'section_codex() {'
assert_contains "$SCRIPT" '[claude]="Claude Code CLI'
assert_contains "$SCRIPT" '[codex]="Codex CLI'
assert_contains "$SCRIPT" 'opencode claude codex cli-anything'
assert_contains "$SCRIPT" 'curl -fsSL https://claude.ai/install.sh | bash'
assert_contains "$SCRIPT" 'curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh'
assert_contains "$SCRIPT" 'dnf -y install bubblewrap'
assert_contains "$README" '| `claude`'
assert_contains "$README" '| `codex`'
assert_contains "$README" 'claude.ai/install.sh'
assert_contains "$README" 'CODEX_NON_INTERACTIVE=1'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^section_claude\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/claude.sh"
awk '/^section_codex\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/codex.sh"
[[ -s "$tmp/claude.sh" && -s "$tmp/codex.sh" ]] ||
    fail 'could not extract Claude/Codex sections'
source "$tmp/claude.sh"
source "$tmp/codex.sh"

REAL_USER=$(id -un)
FAILED_STEPS=()
CALL_LOG="$tmp/calls.log"
: > "$CALL_LOG"

warn() { printf 'WARN %s\n' "$*"; }
ok() { printf 'OK %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
step() {
    local desc="$1"; shift
    if "$@"; then
        ok "$desc"
    else
        err "FAILED: $desc"
        FAILED_STEPS+=("$desc")
    fi
}
dnf() {
    printf 'DNF %s\n' "$*" >> "$CALL_LOG"
    return 0
}
as_user() {
    local cmd="$1"
    printf '%s\n' "$cmd" >> "$CALL_LOG"
    case "$cmd" in
        *claude.ai/install.sh*)
            [[ "${SIMULATE_MISSING:-0}" == 1 ]] && return 0
            mkdir -p "$REAL_HOME/.local/bin"
            printf '#!/usr/bin/env bash\nprintf "2.9.9 (Claude Code)\\n"\n' \
                > "$REAL_HOME/.local/bin/claude"
            chmod +x "$REAL_HOME/.local/bin/claude"
            return 0 ;;
        *chatgpt.com/codex/install.sh*)
            [[ "${SIMULATE_MISSING:-0}" == 1 ]] && return 0
            mkdir -p "$REAL_HOME/.local/bin"
            printf '#!/usr/bin/env bash\nprintf "codex-cli 0.177.4\\n"\n' \
                > "$REAL_HOME/.local/bin/codex"
            chmod +x "$REAL_HOME/.local/bin/codex"
            return 0 ;;
        *--version*)
            bash -c "$cmd" ;;
    esac
}

# 1. Claude Code installs per-user and reports its version.
REAL_HOME="$tmp/claude-home"
mkdir -p "$REAL_HOME"
FAILED_STEPS=()
: > "$CALL_LOG"
section_claude > "$tmp/claude.out" 2>&1 ||
    fail "section_claude failed: $(<"$tmp/claude.out")"
[[ -x "$REAL_HOME/.local/bin/claude" ]] || fail 'Claude launcher not created'
grep -Fq 'OK Claude Code: 2.9.9 (Claude Code)' "$tmp/claude.out" ||
    fail 'Claude version was not reported'
grep -Fq 'curl -fsSL https://claude.ai/install.sh | bash' "$CALL_LOG" ||
    fail 'Claude official installer was not used'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'Claude fresh install recorded a failure'

# 2. Claude re-run is idempotent and skips the installer.
: > "$CALL_LOG"
section_claude > "$tmp/claude-second.out" 2>&1 || fail 'second section_claude failed'
grep -Fq 'already present' "$tmp/claude-second.out" ||
    fail 'Claude re-run did not report the existing install'
if grep -Fq 'claude.ai/install.sh' "$CALL_LOG"; then
    fail 'Claude re-run executed the installer again'
fi

# 3. Codex installs its bubblewrap prerequisite and standalone launcher.
REAL_HOME="$tmp/codex-home"
mkdir -p "$REAL_HOME"
FAILED_STEPS=()
: > "$CALL_LOG"
section_codex > "$tmp/codex.out" 2>&1 ||
    fail "section_codex failed: $(<"$tmp/codex.out")"
[[ -x "$REAL_HOME/.local/bin/codex" ]] || fail 'Codex launcher not created'
grep -Fq 'DNF -y install bubblewrap' "$CALL_LOG" ||
    fail 'Codex section did not install bubblewrap'
grep -Fq 'curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh' "$CALL_LOG" ||
    fail 'Codex standalone installer was not used non-interactively'
grep -Fq 'OK Codex CLI: codex-cli 0.177.4' "$tmp/codex.out" ||
    fail 'Codex version was not reported'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'Codex fresh install recorded a failure'

# 4. Codex re-run keeps bubblewrap but skips the installer.
: > "$CALL_LOG"
section_codex > "$tmp/codex-second.out" 2>&1 || fail 'second section_codex failed'
grep -Fq 'already present' "$tmp/codex-second.out" ||
    fail 'Codex re-run did not report the existing install'
if grep -Fq 'chatgpt.com/codex/install.sh' "$CALL_LOG"; then
    fail 'Codex re-run executed the installer again'
fi

# 5. A missing launcher after install is a recorded failure.
REAL_HOME="$tmp/fail-home"
mkdir -p "$REAL_HOME"
FAILED_STEPS=()
export SIMULATE_MISSING=1
section_claude > "$tmp/claude-fail.out" 2>&1 || true
section_codex > "$tmp/codex-fail.out" 2>&1 || true
unset SIMULATE_MISSING
[[ " ${FAILED_STEPS[*]:-} " == *'Claude Code (launcher missing)'* ]] ||
    fail 'missing Claude launcher was not recorded'
[[ " ${FAILED_STEPS[*]:-} " == *'Codex CLI (launcher missing)'* ]] ||
    fail 'missing Codex launcher was not recorded'

# 6. No usable home directory: warn and skip cleanly for both.
REAL_HOME="$tmp/no-such-home"
FAILED_STEPS=()
section_claude > "$tmp/claude-nohome.out" 2>&1 || fail 'Claude missing-home skip failed'
section_codex > "$tmp/codex-nohome.out" 2>&1 || fail 'Codex missing-home skip failed'
grep -Fq 'No home directory' "$tmp/claude-nohome.out" ||
    fail 'Claude missing-home warning missing'
grep -Fq 'No home directory' "$tmp/codex-nohome.out" ||
    fail 'Codex missing-home warning missing'
[[ ${#FAILED_STEPS[@]} -eq 2 ]] || fail 'missing-home failures were not recorded'

echo 'PASS: Claude Code and Codex CLI install per-user with idempotent sections'
