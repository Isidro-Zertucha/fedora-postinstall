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

# Opt-in development tooling: never a default and never a plugin.
assert_contains "$SCRIPT" 'section_agent-skills() {'
assert_contains "$SCRIPT" 'POCOCK_SKILLS_VERSION="v1.3.2"'
assert_contains "$SCRIPT" 'POCOCK_SKILLS_COMMIT="d1478fcb140db0b93c0c8df17bcfd311844749d0"'
assert_contains "$SCRIPT" 'AGENT_SKILLS_CORE=(grilling grill-with-docs domain-modeling codebase-design tdd \'
assert_contains "$SCRIPT" '"cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot"'
assert_contains "$SCRIPT" '[agent-skills]="curated TDD/debug/review/doc skills'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]agent-skills([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'agent-skills must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*agent-skills' "$SCRIPT"; then
    fail 'agent-skills must not be a default section'
fi
assert_contains "$README" '| `agent-skills`'

# Exercise the installer against a fixture tarball shaped like codeload's, with
# a mocked curl. This covers the destination, auxiliary files, the removed
# Codex metadata, the manifest, no-clobber, local-edit detection and XDG.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

awk '/^# --- agent-skills helpers/ { p=1 } p { print } /^# --- end agent-skills/ { exit }' \
    "$SCRIPT" > "$tmp/fn.sh"
[[ -s "$tmp/fn.sh" ]] || fail 'could not extract the agent-skills helpers'

# Build the fixture repository tree.
fixture="$tmp/fixture/skills-d1478fcb140db0b93c0c8df17bcfd311844749d0"
mkdir -p "$fixture/skills/engineering" "$fixture/skills/productivity"
printf 'MIT fixture\n' > "$fixture/LICENSE"

skill_paths=(
    "engineering/grill-with-docs"
    "engineering/domain-modeling"
    "engineering/codebase-design"
    "engineering/tdd"
    "engineering/diagnosing-bugs"
    "engineering/code-review"
    "productivity/grilling"
    "productivity/handoff"
    "productivity/writing-for-agents"
)
for path in "${skill_paths[@]}"; do
    mkdir -p "$fixture/skills/$path/agents"
    printf -- '---\nname: %s\ndescription: fixture\n---\n' "${path##*/}" \
        > "$fixture/skills/$path/SKILL.md"
    printf 'codex metadata\n' > "$fixture/skills/$path/agents/codex.md"
done
for extra in \
    engineering/domain-modeling/GLOSSARY-FORMAT.md \
    engineering/domain-modeling/ADR-FORMAT.md \
    engineering/codebase-design/DESIGN-IT-TWICE.md \
    engineering/codebase-design/DEEPENING.md \
    engineering/tdd/tests.md \
    engineering/tdd/mocking.md \
    engineering/diagnosing-bugs/scripts/hitl-loop.template.sh \
    productivity/writing-for-agents/SKILL-MECHANICS.md; do
    mkdir -p "$fixture/skills/${extra%/*}"
    printf 'fixture\n' > "$fixture/skills/$extra"
done
chmod +x "$fixture/skills/engineering/diagnosing-bugs/scripts/hitl-loop.template.sh"
FIXTURE_TGZ="$tmp/skills.tar.gz"
tar -czf "$FIXTURE_TGZ" -C "$tmp/fixture" \
    "skills-d1478fcb140db0b93c0c8df17bcfd311844749d0"

# Shims.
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

curl() {
    local out=''
    while (( $# )); do
        case "$1" in
            -o) out="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    [[ -n "$out" ]] || return 1
    cp "$FIXTURE_TGZ" "$out"
}

source "$tmp/fn.sh"

assert_skill_tree() {
    local home="$1" prefix="$2"
    local dest="$home/.config/opencode/skills"
    [[ -n "$prefix" ]] && dest="$home/$prefix/opencode/skills"
    for name in grilling grill-with-docs domain-modeling codebase-design tdd \
                diagnosing-bugs code-review handoff writing-for-agents; do
        [[ -f "$dest/$name/SKILL.md" ]] || fail "missing $dest/$name/SKILL.md"
        [[ ! -d "$dest/$name/agents" ]] || fail "$name kept its agents/ directory"
    done
    [[ -f "$dest/tdd/tests.md" ]] || fail 'tdd auxiliary file missing'
    [[ -f "$dest/diagnosing-bugs/scripts/hitl-loop.template.sh" ]] ||
        fail 'diagnosing-bugs script missing'
    [[ -x "$dest/diagnosing-bugs/scripts/hitl-loop.template.sh" ]] ||
        fail 'diagnosing-bugs script is not executable'
    [[ -f "$dest/../agent-skills/manifest.json" ]] || fail 'manifest.json missing'
    [[ -f "$dest/../agent-skills/licenses/LICENSE" ]] || fail 'LICENSE copy missing'
    [[ -L "$home/.agents/skills/tdd" && -L "$home/.claude/skills/tdd" ]] ||
        fail 'Codex/Claude compatibility skill links missing'
    [[ "$(readlink -f "$home/.agents/skills/tdd")" == "$(readlink -f "$dest/tdd")" ]] ||
        fail 'Codex skill link does not point at the installed skill'
    [[ -f "$dest/tdd/.installed-from" ]] || fail 'per-skill .installed-from record missing'
    python3 -m json.tool "$dest/../agent-skills/manifest.json" >/dev/null ||
        fail 'manifest.json is not valid JSON'
}

# 1. Default ~/.config install.
REAL_HOME="$tmp/home1"
mkdir -p "$REAL_HOME"
install_agent_skills || fail 'install_agent_skills failed'
assert_skill_tree "$REAL_HOME" ''

# 2. Second run is idempotent and does not touch the manifest.
before=$(sha256sum "$REAL_HOME/.config/opencode/agent-skills/manifest.json")
out=$(install_agent_skills 2>&1)
[[ "$out" == *"already installed"* ]] || fail "second run did not report idempotency: $out"
after=$(sha256sum "$REAL_HOME/.config/opencode/agent-skills/manifest.json")
[[ "$before" == "$after" ]] || fail 'second run rewrote the manifest'

# 3. An existing skill directory is never overwritten.
REAL_HOME="$tmp/home2"
mkdir -p "$REAL_HOME/.config/opencode/skills/handoff"
printf 'SENTINEL\n' > "$REAL_HOME/.config/opencode/skills/handoff/SKILL.md"
install_agent_skills || fail 'install_agent_skills failed with a pre-existing skill'
[[ $(<"$REAL_HOME/.config/opencode/skills/handoff/SKILL.md") == SENTINEL ]] ||
    fail 'an existing skill directory was overwritten'
[[ -f "$REAL_HOME/.config/opencode/skills/tdd/SKILL.md" ]] ||
    fail 'missing skills were not installed around the existing one'

# 4. A local edit is detected and left in place.
REAL_HOME="$tmp/home1"
printf '\nlocal edit\n' >> "$REAL_HOME/.config/opencode/skills/tdd/SKILL.md"
out=$(install_agent_skills 2>&1)
[[ "$out" == *"Locally modified skills left untouched: tdd"* ]] ||
    fail "local edit was not reported: $out"
grep -Fq 'local edit' "$REAL_HOME/.config/opencode/skills/tdd/SKILL.md" ||
    fail 'the local edit was overwritten'

# 5. XDG_CONFIG_HOME is respected for the real user.
REAL_HOME="$tmp/home3"
mkdir -p "$REAL_HOME" "$tmp/xdg"
export XDG_CONFIG_HOME="$tmp/xdg"
install_agent_skills || fail 'install_agent_skills failed with XDG_CONFIG_HOME'
[[ -f "$tmp/xdg/opencode/skills/tdd/SKILL.md" ]] ||
    fail 'XDG_CONFIG_HOME was not used'
unset XDG_CONFIG_HOME

echo 'PASS: agent-skills installs nine pinned Pocock skills without clobbering'
