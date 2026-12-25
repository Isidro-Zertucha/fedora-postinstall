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

assert_contains "$SCRIPT" 'section_agent-guardrails() {'
assert_contains "$SCRIPT" 'install_agent_guardrails() {'
assert_contains "$SCRIPT" '[agent-guardrails]="proportionality rules + secret deny-list'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]agent-guardrails([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'agent-guardrails must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*agent-guardrails' "$SCRIPT"; then
    fail 'agent-guardrails must not be a default section'
fi
assert_contains "$SCRIPT" '"cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot"'
assert_contains "$README" '| `agent-guardrails`'

# The rules must say the things that were missing from the old draft: a named
# delegation reason, independent verification for high risk, worktrees, spec by
# reference, and evidence from the verification commands.
assert_contains "$SCRIPT" 'Delegation needs a named reason'
assert_contains "$SCRIPT" 'Independent verification (high risk only)'
assert_contains "$SCRIPT" 'Use one `git worktree` per parallel writer'
assert_contains "$SCRIPT" 'pass the spec by path'
assert_contains "$SCRIPT" 'quote the output'

# The router separates skills the model may trigger from skills the user must
# ask for. The groups are conditional because extras/full/pipeline are optional.
assert_contains "$SCRIPT" 'Model-invoked (use when the task fits):'
assert_contains "$SCRIPT" 'User-invoked (suggest, do not run on your own):'
assert_contains "$SCRIPT" 'extras (only if installed): `pr`, `research`, `prototype`'
assert_contains "$SCRIPT" 'optional (only if installed): `wizard`'
assert_contains "$SCRIPT" 'pipeline (only if installed): `to-spec`, `to-tickets`, `implement`,'
assert_contains "$SCRIPT" 'Never suggest or invoke a skill that is not installed'

# The policy syntax was verified live: `policies` is the OpenCode 2 key and a
# `tool:glob` resource denies read/edit. The test protects both the syntax and
# the root/nested forms, because `**/x` alone misses a root-level x.
assert_contains "$SCRIPT" '"resource":"%s:%s","effect":"deny"'
assert_contains "$SCRIPT" 'for path in "$pattern" "**/$pattern" "~/$pattern"'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^agent_guardrails_policies_json\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/policies-fn.sh"
assert_not_contains "$tmp/policies-fn.sh" '*secret*'
assert_not_contains "$tmp/policies-fn.sh" '*credentials*'

awk '/^# --- agent-skills helpers/ { p=1 } p { print } /^# --- end agent-skills/ { exit }' \
    "$SCRIPT" > "$tmp/skills.sh"
awk '/^# --- agent-guardrails helpers/ { p=1 } p { print } /^# --- end agent-guardrails/ { exit }' \
    "$SCRIPT" > "$tmp/guardrails.sh"
[[ -s "$tmp/skills.sh" && -s "$tmp/guardrails.sh" ]] ||
    fail 'could not extract the guardrails helpers'

unset XDG_CONFIG_HOME
POCOCK_SKILLS_VERSION="v1.3.2"
POCOCK_SKILLS_COMMIT="d1478fcb140db0b93c0c8df17bcfd311844749d0"
REAL_USER=$(id -un)
as_user() { bash -c "$1"; }
warn() { printf 'WARN %s\n' "$*"; }
ok() { printf 'OK %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
log() { :; }
FAILED_STEPS=()

source "$tmp/skills.sh"
source "$tmp/guardrails.sh"

new_home() { REAL_HOME="$tmp/$1"; mkdir -p "$REAL_HOME/.config/opencode"; }

# 1. Empty config: AGENTS.md and opencode.json are created, valid and complete.
new_home empty
install_agent_guardrails || fail 'install_agent_guardrails failed on an empty config'
cfg="$REAL_HOME/.config/opencode"
[[ -f "$cfg/AGENTS.md" ]] || fail 'AGENTS.md was not created'
assert_contains "$cfg/AGENTS.md" 'Delegation needs a named reason'
assert_contains "$cfg/AGENTS.md" 'Work inline by default'
assert_contains "$REAL_HOME/.codex/AGENTS.md" 'Delegation needs a named reason'
assert_contains "$REAL_HOME/.claude/CLAUDE.md" 'Work inline by default'
[[ -f "$cfg/opencode.json" ]] || fail 'opencode.json was not created'
python3 -m json.tool "$cfg/opencode.json" >/dev/null || fail 'opencode.json is invalid'
assert_contains "$cfg/opencode.json" '"resource":"read:.env"'
assert_contains "$cfg/opencode.json" '"resource":"read:**/.env"'
assert_contains "$cfg/opencode.json" '"resource":"edit:**/.env"'
assert_contains "$cfg/opencode.json" '"resource":"read:**/.ssh/*"'
assert_contains "$cfg/opencode.json" '"resource":"read:.env.example"'
assert_contains "$cfg/opencode.json" '"effect":"allow"'
if grep -Fq '"resource":"read:**/.env.example"' "$cfg/opencode.json"; then :; else
    fail 'the nested .env.example allow entry is missing'
fi

# 2. Second run keeps the file byte-identical.
before=$(sha256sum "$cfg/opencode.json")
out=$(install_agent_guardrails 2>&1)
after=$(sha256sum "$cfg/opencode.json")
[[ "$before" == "$after" ]] || fail 'second run rewrote opencode.json'
[[ "$out" == *'already has policies'* ]] || fail 'second run did not report existing policies'
[[ "$out" == *'AGENTS.md already exists'* ]] || fail 'second run did not preserve AGENTS.md'
[[ -f "$cfg/agent-guardrails/AGENTS.snippet.md" ]] || fail 'AGENTS snippet missing'

# 3. Existing AGENTS.md / CLAUDE.md files are never edited.
new_home agents
printf 'MY OWN RULES\n' > "$REAL_HOME/.config/opencode/AGENTS.md"
mkdir -p "$REAL_HOME/.codex" "$REAL_HOME/.claude"
printf 'MY CODEX RULES\n' > "$REAL_HOME/.codex/AGENTS.md"
printf 'MY CLAUDE RULES\n' > "$REAL_HOME/.claude/CLAUDE.md"
install_agent_guardrails || fail 'install_agent_guardrails failed with AGENTS.md present'
[[ $(<"$REAL_HOME/.config/opencode/AGENTS.md") == 'MY OWN RULES' ]] ||
    fail 'an existing AGENTS.md was overwritten'
[[ $(<"$REAL_HOME/.codex/AGENTS.md") == 'MY CODEX RULES' ]] ||
    fail 'an existing Codex AGENTS.md was overwritten'
[[ $(<"$REAL_HOME/.claude/CLAUDE.md") == 'MY CLAUDE RULES' ]] ||
    fail 'an existing Claude CLAUDE.md was overwritten'
[[ -f "$REAL_HOME/.config/opencode/agent-guardrails/codex.AGENTS.snippet.md" ]] ||
    fail 'Codex rules snippet missing'
[[ -f "$REAL_HOME/.config/opencode/agent-guardrails/claude.CLAUDE.snippet.md" ]] ||
    fail 'Claude rules snippet missing'

# 4. Only opencode.jsonc exists: write opencode.json, leave the jsonc alone.
new_home jsonc
printf '{"theme":"dark"}\n' > "$REAL_HOME/.config/opencode/opencode.jsonc"
install_agent_guardrails || fail 'install_agent_guardrails failed with only jsonc'
[[ -f "$REAL_HOME/.config/opencode/opencode.json" ]] ||
    fail 'opencode.json was not created beside jsonc'
[[ $(<"$REAL_HOME/.config/opencode/opencode.jsonc") == '{"theme":"dark"}' ]] ||
    fail 'the existing jsonc was modified'

# 5. Only opencode.json exists without policies: write opencode.jsonc.
new_home json
printf '{"theme":"dark"}\n' > "$REAL_HOME/.config/opencode/opencode.json"
install_agent_guardrails || fail 'install_agent_guardrails failed with only json'
[[ -f "$REAL_HOME/.config/opencode/opencode.jsonc" ]] ||
    fail 'opencode.jsonc was not created beside json'
python3 -m json.tool "$REAL_HOME/.config/opencode/opencode.jsonc" >/dev/null ||
    fail 'the generated jsonc is invalid'

# 6. Existing policies: neither file is edited.
new_home policies
printf '{"policies":[{"action":"tool.use","resource":"read:x","effect":"deny"}]}\n' \
    > "$REAL_HOME/.config/opencode/opencode.json"
before=$(sha256sum "$REAL_HOME/.config/opencode/opencode.json")
install_agent_guardrails || fail 'install_agent_guardrails failed with policies present'
[[ ! -e "$REAL_HOME/.config/opencode/opencode.jsonc" ]] ||
    fail 'a second config file was created even though policies exist'
[[ "$before" == "$(sha256sum "$REAL_HOME/.config/opencode/opencode.json")" ]] ||
    fail 'an existing config with policies was edited'

# 7. Invalid JSON: do not touch it and do not create a second file.
new_home invalid
printf '{not json\n' > "$REAL_HOME/.config/opencode/opencode.json"
before=$(sha256sum "$REAL_HOME/.config/opencode/opencode.json")
out=$(install_agent_guardrails 2>&1)
[[ "$before" == "$(sha256sum "$REAL_HOME/.config/opencode/opencode.json")" ]] ||
    fail 'an invalid opencode.json was modified'
[[ ! -e "$REAL_HOME/.config/opencode/opencode.jsonc" ]] ||
    fail 'opencode.jsonc was created beside an invalid opencode.json'
[[ "$out" == *'not valid JSON'* ]] || fail 'invalid JSON was not reported'
[[ -f "$REAL_HOME/.config/opencode/agent-guardrails/opencode.policies.snippet.json" ]] ||
    fail 'policies snippet missing for an invalid config'

# 8. Both files: neither is edited.
new_home both
printf '{"theme":"dark"}\n' > "$REAL_HOME/.config/opencode/opencode.json"
printf '{"theme":"light"}\n' > "$REAL_HOME/.config/opencode/opencode.jsonc"
before=$(sha256sum "$REAL_HOME/.config/opencode/opencode.json" \
                  "$REAL_HOME/.config/opencode/opencode.jsonc")
install_agent_guardrails || fail 'install_agent_guardrails failed with both configs'
[[ "$before" == "$(sha256sum "$REAL_HOME/.config/opencode/opencode.json" \
                             "$REAL_HOME/.config/opencode/opencode.jsonc")" ]] ||
    fail 'a config file was edited when both existed'

# 9. XDG_CONFIG_HOME is respected.
REAL_HOME="$tmp/xdghome"
mkdir -p "$REAL_HOME" "$tmp/xdgconf"
export XDG_CONFIG_HOME="$tmp/xdgconf"
install_agent_guardrails || fail 'install_agent_guardrails failed with XDG_CONFIG_HOME'
[[ -f "$tmp/xdgconf/opencode/AGENTS.md" ]] || fail 'XDG_CONFIG_HOME was not used'
unset XDG_CONFIG_HOME

echo 'PASS: agent-guardrails writes rules and a verified secret deny-list'
