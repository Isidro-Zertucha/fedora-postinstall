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

# The pipeline is written and ready, but deliberately not activated.
assert_contains "$SCRIPT" 'section_agent-pipeline() {'
assert_contains "$SCRIPT" 'AGENT_PIPELINE_ENABLED="no"'
assert_contains "$SCRIPT" 'AGENT_SKILLS_PIPELINE=(to-spec to-tickets implement implement-spec \'
assert_contains "$SCRIPT" 'agent_pipeline_missing_capability() {'
if grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]agent-pipeline([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'agent-pipeline must NOT be registered in OPTIONAL_SECTIONS'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*agent-pipeline' "$SCRIPT"; then
    fail 'agent-pipeline must not be a default section'
fi
if grep -Fq 'agent-pipeline' <<<"$(grep '^MENU_CATEGORY_MEMBERS=' -A7 "$SCRIPT")"; then
    fail 'agent-pipeline must not be in the interactive picker'
fi
assert_contains "$README" 'agent-pipeline'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^# --- agent-skills helpers/ { p=1 } p { print } /^# --- end agent-skills/ { exit }' \
    "$SCRIPT" > "$tmp/fn.sh"
[[ -s "$tmp/fn.sh" ]] || fail 'could not extract the agent-skills helpers'

unset XDG_CONFIG_HOME
POCOCK_SKILLS_VERSION="v1.3.2"
POCOCK_SKILLS_COMMIT="d1478fcb140db0b93c0c8df17bcfd311844749d0"
AGENT_SKILLS_PROFILE="core"
REAL_USER=$(id -un)
as_user() { bash -c "$1"; }
warn() { printf 'WARN %s\n' "$*"; }
ok() { printf 'OK %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
log() { :; }
FAILED_STEPS=()

source "$tmp/fn.sh"

# The probe reads the live OpenAPI document. These fixtures cover the three
# answers it can give: no background child sessions, background child sessions
# without a worktree input, and the fully supported shape.
cat > "$tmp/fake-opencode" <<'EOF'
#!/usr/bin/env bash
[[ "${1:-}" == "api" && "${2:-}" == "get" ]] || exit 1
cat "$SPEC_FILE"
EOF
chmod +x "$tmp/fake-opencode"

make_spec() {
    local parent="$1" worktree="$2"
    python3 - "$parent" "$worktree" > "$tmp/spec.json" <<'PY'
import json, sys
parent = sys.argv[1] == "yes"
worktree = sys.argv[2] == "yes"
props = {}
if parent:
    props["parentID"] = {"type": "string"}
if worktree:
    props["worktree"] = {"type": "boolean"}
print(json.dumps({
    "paths": {"/api/session": {"post": {
        "requestBody": {"content": {"application/json": {
            "schema": {"type": "object", "properties": props}
        }}}
    }}}
}))
PY
}

opencode_bin() { printf '%s\n' "$tmp/fake-opencode"; }
export SPEC_FILE="$tmp/spec.json"

make_spec no no
out=$(agent_pipeline_missing_capability)
[[ "$out" == *"background subagents"* ]] ||
    fail "missing parentID was not reported: $out"

make_spec yes no
out=$(agent_pipeline_missing_capability)
[[ "$out" == *"one worktree per subagent"* ]] ||
    fail "the missing per-subagent worktree was not reported: $out"
if agent_pipeline_supported; then
    fail 'the pipeline must stay unsupported without a worktree input'
fi

make_spec yes yes
[[ -z "$(agent_pipeline_missing_capability)" ]] ||
    fail 'a session worktree input should clear the capability probe'
agent_pipeline_supported || fail 'the probe should pass once the input exists'

# An unreachable or invalid API is reported, not guessed.
SPEC_FILE="$tmp/does-not-exist.json"
out=$(agent_pipeline_missing_capability) || true
[[ "$out" == *"not reachable"* ]] ||
    fail "an unreachable API was not reported: $out"

# The section must refuse before it tries to install anything.
awk '/^section_agent-pipeline\(\) \{/ { p=1 } p { print } p && /^\}$/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/section.sh" ]] || fail 'could not extract section_agent-pipeline'
header() { printf 'HEADER %s\n' "$*"; }
agent_pipeline_missing_capability() { printf 'test-gap\n'; }
AGENT_PIPELINE_ENABLED="no"
source "$tmp/section.sh"
out=$(section_agent-pipeline 2>&1)
[[ "$out" == *"stays disabled"* ]] ||
    fail "the disabled pipeline section did not refuse: $out"
[[ "$out" == *"test-gap"* ]] || fail 'the refusal did not quote the missing capability'

echo 'PASS: agent-pipeline stays gated and its capability probe is verified'
