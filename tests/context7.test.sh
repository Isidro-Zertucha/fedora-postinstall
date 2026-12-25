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

# Context7 is an optional Development section that registers the hosted MCP
# server for all three coding agents, with no local Node/npm dependency.
assert_contains "$SCRIPT" 'section_context7() {'
assert_contains "$SCRIPT" '[context7]="Context7 live library docs MCP'
assert_contains "$SCRIPT" 'CONTEXT7_MCP_URL="https://mcp.context7.com/mcp"'
if grep -Eq '^DEFAULT_SECTIONS=.*context7' "$SCRIPT"; then
    fail 'context7 must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]engram[[:space:]]context7([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'context7 must be an optional section right after engram'
fi
assert_contains "$SCRIPT" 'agent-guardrails engram context7 android-sdk kotlin deskdive godot"'
assert_contains "$README" '| `context7` |'
assert_contains "$README" 'mcp.context7.com/mcp'
assert_contains "$README" 'OpenCode 2'
assert_contains "$README" 'Claude Code'
assert_contains "$README" 'Codex CLI'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^# --- context7 helpers/ { p=1 } p { print } /^# --- end context7/ { exit }' \
    "$SCRIPT" > "$tmp/helpers.sh"
awk '/^section_context7\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/helpers.sh" && -s "$tmp/section.sh" ]] ||
    fail 'could not extract context7 helpers/section'

# The remote Streamable HTTP endpoint means no npx package needs installing.
for file in "$tmp/helpers.sh" "$tmp/section.sh"; do
    if grep -Fq 'npx' "$file" || grep -Fq '@upstash/context7-mcp' "$file"; then
        fail 'context7 must not depend on npx/@upstash/context7-mcp'
    fi
done
if grep -Eq '^[[:space:]]*[^#[:space:]].*codex mcp add' "$SCRIPT"; then
    fail 'context7 must not call codex mcp add (it starts an OAuth login)'
fi
assert_contains "$SCRIPT" 'tomllib'
assert_contains "$SCRIPT" '[mcp_servers.context7]'
assert_contains "$tmp/section.sh" 'configure_context7_opencode'
assert_contains "$tmp/section.sh" 'configure_context7_claude'
assert_contains "$tmp/section.sh" 'configure_context7_codex'

OUT_LOG="$tmp/out.log"
ACTION_LOG="$tmp/actions.log"
LOG_FILE="$tmp/install.log"
CONTEXT7_MCP_URL="https://mcp.context7.com/mcp"
mkdir -p "$tmp/home"
: > "$LOG_FILE"

warn()   { printf 'WARN %s\n' "$*" >> "$OUT_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$OUT_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$OUT_LOG"; }
log()    { printf 'LOG %s\n' "$*" >> "$OUT_LOG"; }
header() { printf 'HEADER %s\n' "$*" >> "$OUT_LOG"; }

opencode_major_version() { printf '%s\n' "${TEST_OPENCODE_MAJOR:-}"; }
claude_cli_present() { [[ "${TEST_CLAUDE:-0}" == 1 ]]; }
codex_cli_present() { [[ "${TEST_CODEX:-0}" == 1 ]]; }
opencode_bin() { printf '/fake/opencode\n'; }
claude_cli_bin() { printf '/fake/claude\n'; }
codex_cli_bin() { printf '/fake/codex\n'; }
agent_config_home() { printf '%s\n' "$CFG_HOME"; }

as_user() {
    local cmd="$1"
    printf 'AS_USER %s\n' "$cmd" >> "$ACTION_LOG"
    case "$cmd" in
        *"/fake/opencode' mcp add"*)
            [[ "${TEST_ADD_FAIL:-}" == opencode ]] && return 1
            return 0
            ;;
        *"/fake/claude' mcp get context7"*)
            [[ "${TEST_CLAUDE_EXISTS:-0}" == 1 ]] || return 1
            printf '%s\n' "${TEST_CLAUDE_GET:-context7 url: https://mcp.context7.com/mcp}"
            return 0
            ;;
        *"/fake/claude' mcp add"*)
            [[ "${TEST_ADD_FAIL:-}" == claude ]] && return 1
            return 0
            ;;
    esac
    return 0
}

source "$tmp/helpers.sh"
source "$tmp/section.sh"

run_section() {
    : > "$OUT_LOG"
    : > "$ACTION_LOG"
    FAILED_STEPS=()
    REAL_USER="$(id -un)" REAL_HOME="${TEST_REAL_HOME:-$tmp/home}"
    section_context7
}

# Config-state helper handles OpenCode JSON, JSONC comments/trailing commas,
# v1 and v2 shapes, invalid files and the two-file conflict.
CFG_HOME="$tmp/state"
state=$(opencode_context7_state "$CFG_HOME") || fail 'state helper failed on absent config'
[[ "$state" == absent ]] || fail "expected absent, got $state"
mkdir -p "$CFG_HOME/opencode"
printf '{"mcp":{"servers":{"context7":{"type":"remote","url":"https://mcp.context7.com/mcp"}}}}\n' \
    > "$CFG_HOME/opencode/opencode.json"
state=$(opencode_context7_state "$CFG_HOME") || fail 'state helper failed on v2 config'
[[ "$state" == present ]] || fail "expected present in mcp.servers, got $state"
rm -f "$CFG_HOME/opencode/opencode.json"
cat > "$CFG_HOME/opencode/opencode.jsonc" <<'JSONC'
{
  // docs at https://context7.com — comment must not be stripped as a string
  "mcp": {
    "context7": {
      "type": "remote",
      "url": "https://mcp.context7.com/mcp",
    },
  },
}
JSONC
state=$(opencode_context7_state "$CFG_HOME") || fail 'state helper failed on JSONC config'
[[ "$state" == present ]] || fail "expected present in v1/JSONC config, got $state"
printf '{"mcp":{"servers":{"other":{"type":"remote","url":"https://example.com"}}}}\n' \
    > "$CFG_HOME/opencode/opencode.jsonc"
state=$(opencode_context7_state "$CFG_HOME") || fail 'state helper failed on other-only config'
[[ "$state" == absent ]] || fail "expected absent with only another server, got $state"
printf '{ not json\n' > "$CFG_HOME/opencode/opencode.jsonc"
state=$(opencode_context7_state "$CFG_HOME") || fail 'state helper failed on invalid config'
[[ "$state" == invalid ]] || fail "expected invalid, got $state"
mkdir -p "$CFG_HOME/opencode"
printf '{}\n' > "$CFG_HOME/opencode/opencode.json"
state=$(opencode_context7_state "$CFG_HOME") || fail 'state helper failed on conflict'
[[ "$state" == conflict ]] || fail "expected conflict, got $state"

# All three agents present and fresh: each gets the remote HTTP registration.
CFG_HOME="$tmp/fresh"
TEST_REAL_HOME="$tmp/fresh-home"
mkdir -p "$TEST_REAL_HOME"
TEST_OPENCODE_MAJOR=2 TEST_CLAUDE=1 TEST_CODEX=1 run_section
assert_contains "$ACTION_LOG" "AS_USER '/fake/opencode' mcp add --global --url https://mcp.context7.com/mcp context7"
assert_contains "$ACTION_LOG" "AS_USER '/fake/claude' mcp get context7"
assert_contains "$ACTION_LOG" "AS_USER '/fake/claude' mcp add --scope user --transport http context7 https://mcp.context7.com/mcp"
if grep -Fq '/fake/codex' "$ACTION_LOG"; then
    fail 'Codex must be configured in config.toml, not via codex mcp add (OAuth prompt)'
fi
assert_contains "$OUT_LOG" 'OK Context7 configured for OpenCode'
assert_contains "$OUT_LOG" 'OK Context7 configured for Claude Code'
assert_contains "$OUT_LOG" 'OK Context7 configured for Codex CLI'
assert_contains "$OUT_LOG" 'OK Context7 ready: restart the agent'
assert_not_contains "$OUT_LOG" 'ERR '
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'fresh context7 setup recorded a failure'
codex_cfg="$TEST_REAL_HOME/.codex/config.toml"
[[ -f "$codex_cfg" ]] || fail 'fresh Codex config was not created'
assert_contains "$codex_cfg" '[mcp_servers.context7]'
assert_contains "$codex_cfg" 'url = "https://mcp.context7.com/mcp"'
# Existing Codex settings are preserved when the table is appended.
printf 'model = "gpt-5"\n\n[mcp_servers.other]\nurl = "https://other.example/mcp"\n' \
    > "$codex_cfg"
TEST_OPENCODE_MAJOR=0 TEST_CLAUDE=0 TEST_CODEX=1 run_section
assert_contains "$codex_cfg" 'model = "gpt-5"'
assert_contains "$codex_cfg" '[mcp_servers.other]'
assert_contains "$codex_cfg" '[mcp_servers.context7]'
python3 - "$codex_cfg" <<'PY' || fail 'merged Codex config is not valid TOML'
import sys, tomllib
with open(sys.argv[1], "rb") as fh:
    data = tomllib.load(fh)
assert data["model"] == "gpt-5"
assert data["mcp_servers"]["other"]["url"] == "https://other.example/mcp"
assert data["mcp_servers"]["context7"]["url"] == "https://mcp.context7.com/mcp"
PY

# Existing entries for all three agents are detected and left untouched.
CFG_HOME="$tmp/existing"
TEST_REAL_HOME="$tmp/existing-home"
mkdir -p "$TEST_REAL_HOME/.codex" "$CFG_HOME/opencode"
cat > "$TEST_REAL_HOME/.codex/config.toml" <<'TOML'
# keep this comment
[mcp_servers.context7]
url = "https://mcp.context7.com/mcp"
TOML
cat > "$CFG_HOME/opencode/opencode.jsonc" <<'JSONC'
{
  "mcp": {
    "servers": {
      "context7": {
        "type": "remote",
        "url": "https://mcp.context7.com/mcp",
        "headers": {"CONTEXT7_API_KEY": "keep-me"},
      },
    },
  },
}
JSONC
codex_before=$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")
TEST_OPENCODE_MAJOR=2 TEST_CLAUDE=1 TEST_CODEX=1 \
TEST_CLAUDE_EXISTS=1 run_section
if grep -Fq 'mcp add' "$ACTION_LOG"; then
    fail 'existing context7 entries must not be overwritten'
fi
assert_contains "$OUT_LOG" 'OK Context7 already in OpenCode config — left untouched'
assert_contains "$OUT_LOG" 'OK Context7 already configured for Claude Code — left untouched'
assert_contains "$OUT_LOG" 'OK Context7 already configured for Codex CLI — left untouched'
assert_contains "$OUT_LOG" 'OK Context7 ready: restart the agent'
assert_not_contains "$OUT_LOG" 'ERR '
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'existing context7 entries caused a failure'
[[ "$codex_before" == "$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")" ]] ||
    fail 'existing Codex config was modified'

# Existing entries pointing somewhere else are left untouched with guidance.
CFG_HOME="$tmp/different-cfg"
TEST_REAL_HOME="$tmp/different-home"
mkdir -p "$TEST_REAL_HOME/.codex"
printf '[mcp_servers.context7]\nurl = "https://example.com/mcp"\n' \
    > "$TEST_REAL_HOME/.codex/config.toml"
codex_before=$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")
TEST_OPENCODE_MAJOR="" TEST_CLAUDE=1 TEST_CODEX=1 \
TEST_CLAUDE_EXISTS=1 TEST_CLAUDE_GET='context7 url: https://example.com/mcp' run_section
if grep -Fq 'mcp add' "$ACTION_LOG"; then
    fail 'a different existing context7 entry must not be overwritten'
fi
assert_contains "$OUT_LOG" "claude mcp remove context7 --scope user"
assert_contains "$OUT_LOG" "codex mcp remove context7"
assert_contains "$OUT_LOG" 'WARN Claude Code already has a different'
assert_contains "$OUT_LOG" 'WARN Codex CLI already has a different'
[[ "$codex_before" == "$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")" ]] ||
    fail 'different Codex config was modified'

# Invalid or conflicting Codex TOML is reported without editing the file.
CFG_HOME="$tmp/codex-invalid-cfg"
TEST_REAL_HOME="$tmp/codex-invalid-home"
mkdir -p "$TEST_REAL_HOME/.codex"
printf 'broken = [\n' > "$TEST_REAL_HOME/.codex/config.toml"
codex_before=$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")
TEST_OPENCODE_MAJOR=0 TEST_CLAUDE=0 TEST_CODEX=1 run_section
assert_contains "$OUT_LOG" 'WARN Codex config'
assert_contains "$OUT_LOG" 'is not valid TOML — not touching it'
[[ ${#FAILED_STEPS[@]} -eq 1 ]] || fail 'invalid Codex TOML must be recorded'
[[ "$codex_before" == "$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")" ]] ||
    fail 'invalid Codex config was modified'

CFG_HOME="$tmp/codex-conflict-cfg"
TEST_REAL_HOME="$tmp/codex-conflict-home"
mkdir -p "$TEST_REAL_HOME/.codex"
printf 'mcp_servers = { other = { url = "https://other.example/mcp" } }\n' \
    > "$TEST_REAL_HOME/.codex/config.toml"
codex_before=$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")
TEST_OPENCODE_MAJOR=0 TEST_CLAUDE=0 TEST_CODEX=1 run_section
assert_contains "$OUT_LOG" 'cannot take a [mcp_servers.context7] table'
[[ ${#FAILED_STEPS[@]} -eq 1 ]] || fail 'Codex TOML conflict must be recorded'
[[ "$codex_before" == "$(sha256sum "$TEST_REAL_HOME/.codex/config.toml")" ]] ||
    fail 'conflicting Codex config was modified'

# Invalid or ambiguous OpenCode config is reported as a failed setup without
# editing the files.
CFG_HOME="$tmp/invalid"
mkdir -p "$CFG_HOME/opencode"
printf '{ broken\n' > "$CFG_HOME/opencode/opencode.json"
TEST_OPENCODE_MAJOR=2 TEST_CLAUDE=0 TEST_CODEX=0 run_section
assert_not_contains "$ACTION_LOG" 'opencode'
assert_contains "$OUT_LOG" 'WARN OpenCode config is not valid JSON/JSONC'
assert_contains "$OUT_LOG" "opencode mcp add --global --url https://mcp.context7.com/mcp context7"
[[ ${#FAILED_STEPS[@]} -eq 1 ]] || fail 'invalid OpenCode config must be recorded as a failed setup'

CFG_HOME="$tmp/conflict"
mkdir -p "$CFG_HOME/opencode"
printf '{}\n' > "$CFG_HOME/opencode/opencode.json"
printf '{}\n' > "$CFG_HOME/opencode/opencode.jsonc"
TEST_OPENCODE_MAJOR=2 TEST_CLAUDE=0 TEST_CODEX=0 run_section
assert_contains "$OUT_LOG" 'WARN Both opencode.json and opencode.jsonc exist'
[[ ${#FAILED_STEPS[@]} -eq 1 ]] || fail 'conflicting OpenCode configs must be recorded'

# A failed add command propagates into FAILED_STEPS.
CFG_HOME="$tmp/addfail"
TEST_OPENCODE_MAJOR=2 TEST_CLAUDE=0 TEST_CODEX=0 TEST_ADD_FAIL=opencode run_section
assert_contains "$OUT_LOG" 'ERR FAILED: context7 OpenCode registration'
assert_not_contains "$OUT_LOG" 'OK Context7 ready'
[[ ${#FAILED_STEPS[@]} -eq 1 ]] || fail 'failed context7 add must be recorded'

# Only OpenCode 1 present (unsupported) or no agents: no changes, no failure.
CFG_HOME="$tmp/v1only"
TEST_OPENCODE_MAJOR=1 TEST_CLAUDE=0 TEST_CODEX=0 run_section
assert_contains "$OUT_LOG" 'WARN No coding agent (OpenCode 2, Claude Code or Codex CLI) found'
[[ ! -s "$ACTION_LOG" ]] || fail 'no supported agent must not run any agent command'
[[ ${#FAILED_STEPS[@]} -eq 0 ]] || fail 'no supported agent should be a warning, not a failure'

# Missing home directory is a failure and touches nothing.
CFG_HOME="$tmp/nohome"
TEST_REAL_HOME="$tmp/does-not-exist" TEST_OPENCODE_MAJOR=2 TEST_CLAUDE=1 TEST_CODEX=1 run_section
assert_contains "$OUT_LOG" "WARN No home directory for $(id -un) — skipping context7"
[[ ! -s "$ACTION_LOG" ]] || fail 'missing home must not run any agent command'
[[ ${#FAILED_STEPS[@]} -eq 1 ]] || fail 'missing home must be recorded as a failure'

echo 'PASS: context7 registers remote MCP for OpenCode, Claude Code and Codex without overwriting user entries'
