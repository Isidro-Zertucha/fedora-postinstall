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

# The pipeline is a real opt-in section now, but it installs only the
# single-workspace skills: to-spec, to-tickets, implement and setup.
assert_contains "$SCRIPT" 'section_agent-pipeline() {'
assert_contains "$SCRIPT" 'AGENT_SKILLS_PIPELINE=(to-spec to-tickets implement setup-matt-pocock-skills)'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]agent-pipeline([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'agent-pipeline must be registered in OPTIONAL_SECTIONS'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*agent-pipeline' "$SCRIPT"; then
    fail 'agent-pipeline must not be a default section'
fi
assert_contains "$SCRIPT" '[agent-pipeline]="spec → tickets → implement'
if ! grep -Fq 'agent-pipeline' <<<"$(grep '^MENU_CATEGORY_MEMBERS=' -A7 "$SCRIPT")"; then
    fail 'agent-pipeline must be in the interactive picker'
fi

# The old capability gate is gone: the probe looked for a session `worktree`
# field that OpenCode cannot expose for a child session.
assert_not_contains "$SCRIPT" 'AGENT_PIPELINE_ENABLED'
assert_not_contains "$SCRIPT" 'agent_pipeline_missing_capability'
assert_not_contains "$SCRIPT" 'agent_pipeline_supported'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^# --- agent-skills helpers/ { p=1 } p { print } /^# --- end agent-skills/ { exit }' \
    "$SCRIPT" > "$tmp/fn.sh"
[[ -s "$tmp/fn.sh" ]] || fail 'could not extract the agent-skills helpers'

# `--with agent-pipeline` must pass section validation.
awk '/^validate_sections\(\) \{/ { p=1 } p { print } p && /^\}$/ { exit }' \
    "$SCRIPT" > "$tmp/validate.sh"
[[ -s "$tmp/validate.sh" ]] || fail 'could not extract validate_sections'
DEFAULT_SECTIONS=(base)
OPTIONAL_SECTIONS=(agent-skills agent-pipeline)
err() { printf 'ERR %s\n' "$*" >&2; }
source "$tmp/validate.sh"
( validate_sections --with agent-pipeline ) ||
    fail '--with agent-pipeline was rejected'
if ( validate_sections --with not-a-section ) >/dev/null 2>&1; then
    fail 'validation accepted an unknown section'
fi

# Exercise the section body with stubs. It must pass the `pipeline` profile,
# report the single-workspace limits, and never install implement-spec.
awk '/^section_agent-pipeline\(\) \{/ { p=1 } p { print } p && /^\}$/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/section.sh" ]] || fail 'could not extract section_agent-pipeline'

header() { printf 'HEADER %s\n' "$*"; }
warn() { printf 'WARN %s\n' "$*"; }
err() { printf 'ERR %s\n' "$*" >&2; }
log() { :; }
ok() { printf 'OK %s\n' "$*"; }
FAILED_STEPS=()
REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME"
POCOCK_SKILLS_VERSION="v1.3.2"
POCOCK_SKILLS_COMMIT="d1478fcb140db0b93c0c8df17bcfd311844749d0"
LOG_FILE="$tmp/test.log"
opencode_major_version() { printf '2\n'; }
agent_any_present() { return 0; }
agent_skills_profile_list() {
    printf '%s\n' grilling implement to-spec to-tickets setup-matt-pocock-skills
}
install_agent_skills() { printf 'INSTALL %s\n' "$1"; }
source "$tmp/section.sh"

out=$(section_agent-pipeline 2>&1)
[[ "$out" == *'INSTALL pipeline'* ]] ||
    fail "the section did not install the pipeline profile: $out"
[[ "$out" == *'one ticket at a time'* ]] ||
    fail "the section did not state the single-workspace model: $out"
[[ "$out" == *'implement-spec is not installed'* ]] ||
    fail "the section did not explain the implement-spec exclusion: $out"
[[ "$out" != *"INSTALL implement-spec"* ]] ||
    fail 'the section must never install implement-spec'

# No supported coding agent: warn and skip instead of failing the run.
agent_any_present() { return 1; }
out=$(section_agent-pipeline 2>&1)
[[ "$out" == *'No coding agent'* ]] || fail "missing coding agents were not reported: $out"
[[ "$out" != *'INSTALL pipeline'* ]] || fail 'the section installed without any supported agent'
agent_any_present() { return 0; }

# An install failure is recorded in FAILED_STEPS.
opencode_major_version() { printf '2\n'; }
install_agent_skills() { return 1; }
FAILED_STEPS=()
section_agent-pipeline > "$tmp/failure.out" 2>&1 || true
out=$(<"$tmp/failure.out")
[[ "$out" == *'FAILED: agent-pipeline'* ]] ||
    fail "an install failure was not reported: $out"
[[ ${#FAILED_STEPS[@]} -eq 1 && "${FAILED_STEPS[0]}" == agent-pipeline* ]] ||
    fail "an install failure was not recorded: ${FAILED_STEPS[*]:-}"

assert_contains "$README" 'agent-pipeline'
assert_contains "$README" 'one workspace'
assert_contains "$README" 'implement-spec'

echo 'PASS: agent-pipeline is an opt-in single-workspace section'
