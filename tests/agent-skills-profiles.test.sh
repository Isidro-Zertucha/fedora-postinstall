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

# The public profiles and the independent pipeline list. These strings are the
# published contract; change them only with the README table and the tokens.
assert_contains "$SCRIPT" 'AGENT_SKILLS_CORE=(grilling grill-with-docs domain-modeling codebase-design tdd \'
assert_contains "$SCRIPT" 'AGENT_SKILLS_EXTRAS=(pr research prototype retro improve-codebase-architecture \'
assert_contains "$SCRIPT" 'AGENT_SKILLS_OPTIONAL=(to-questionnaire wizard grill-me)'
assert_contains "$SCRIPT" 'AGENT_SKILLS_PIPELINE=(to-spec to-tickets implement setup-matt-pocock-skills)'
assert_contains "$README" '| `agent-skills`'
# The picker offers the profiles with X marks instead of requiring a flag.
assert_contains "$SCRIPT" '==> Agent skills profile'
assert_contains "$SCRIPT" 'SPACE choose · ENTER next'
assert_contains "$README" 'a profile step'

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

profile_names() { agent_skills_profile_list "$1" | paste -sd ' ' -; }
profile_sorted() { agent_skills_profile_list "$1" | LC_ALL=C sort | paste -sd ' ' -; }

core="grilling grill-with-docs domain-modeling codebase-design tdd diagnosing-bugs code-review handoff writing-for-agents"
extras="pr research prototype retro improve-codebase-architecture wait-what"
optional="to-questionnaire wizard grill-me"
pipeline="to-spec to-tickets implement setup-matt-pocock-skills"

[[ "$(profile_names core)" == "$core" ]] || fail 'core profile membership changed'
[[ "$(profile_names extras)" == "$core $extras" ]] || fail 'extras must contain core plus the six extras'
[[ "$(profile_names full)" == "$core $extras $optional" ]] ||
    fail 'full must contain core, extras and the three optional skills'
[[ "$(profile_names pipeline)" == "$core $pipeline" ]] ||
    fail 'pipeline must contain core plus the four single-workspace pipeline skills'
if agent_skills_profile_list pipeline | grep -Fxq implement-spec; then
    fail 'pipeline must not install implement-spec: OpenCode 2 has no per-subagent worktree'
fi
if agent_skills_profile_list nope >/dev/null 2>&1; then
    fail 'an unknown profile must fail'
fi

# Never shipped, in any profile: the router (ask-matt) needs the complete set,
# and triage/teach/wayfinder were explicitly excluded.
for profile in core extras full pipeline; do
    names=$(agent_skills_profile_list "$profile")
    for banned in ask-matt triage teach wayfinder misc in-progress; do
        if grep -Fxq -- "$banned" <<<"$names"; then
            fail "$profile must not contain $banned"
        fi
    done
done

# Every candidate gets a source path, otherwise the tarball check would fail
# only at install time.
all_names=(
    "${AGENT_SKILLS_CORE[@]}" "${AGENT_SKILLS_EXTRAS[@]}"
    "${AGENT_SKILLS_OPTIONAL[@]}" "${AGENT_SKILLS_PIPELINE[@]}"
)
for name in "${all_names[@]}"; do
    [[ -n "${AGENT_SKILL_PATHS[$name]:-}" ]] || fail "no pinned source path for $name"
done

# Build one fixture tarball shaped like codeload's, with every selected skill
# and every auxiliary file that upstream ships beside SKILL.md.
fixture="$tmp/fixture/skills-$POCOCK_SKILLS_COMMIT"
mkdir -p "$fixture"
printf 'MIT fixture\n' > "$fixture/LICENSE"
for name in "${all_names[@]}"; do
    path=${AGENT_SKILL_PATHS[$name]}
    mkdir -p "$fixture/$path/agents"
    printf -- '---\nname: %s\ndescription: fixture\n---\n' "$name" \
        > "$fixture/$path/SKILL.md"
    printf 'codex metadata\n' > "$fixture/$path/agents/openai.yaml"
done
add_aux() {
    mkdir -p "$fixture/${1%/*}"
    printf 'fixture\n' > "$fixture/$1"
}
for extra in \
    skills/engineering/domain-modeling/GLOSSARY-FORMAT.md \
    skills/engineering/domain-modeling/ADR-FORMAT.md \
    skills/engineering/codebase-design/DESIGN-IT-TWICE.md \
    skills/engineering/codebase-design/DEEPENING.md \
    skills/engineering/tdd/tests.md \
    skills/engineering/tdd/mocking.md \
    skills/engineering/diagnosing-bugs/scripts/hitl-loop.template.sh \
    skills/productivity/writing-for-agents/SKILL-MECHANICS.md \
    skills/engineering/pr/CREDITS.md \
    skills/engineering/prototype/LOGIC.md \
    skills/engineering/prototype/UI.md \
    skills/engineering/improve-codebase-architecture/HTML-REPORT.md \
    skills/engineering/setup-matt-pocock-skills/domain.md \
    skills/engineering/setup-matt-pocock-skills/issue-tracker-github.md \
    skills/engineering/setup-matt-pocock-skills/issue-tracker-gitlab.md \
    skills/engineering/setup-matt-pocock-skills/issue-tracker-local.md \
    skills/engineering/setup-matt-pocock-skills/triage-labels.md \
    skills/engineering/wizard/template.sh; do
    add_aux "$extra"
done
chmod +x "$fixture/skills/engineering/diagnosing-bugs/scripts/hitl-loop.template.sh"
chmod +x "$fixture/skills/engineering/wizard/template.sh"
FIXTURE_TGZ="$tmp/skills.tar.gz"
tar -czf "$FIXTURE_TGZ" -C "$tmp/fixture" "skills-$POCOCK_SKILLS_COMMIT"

new_home() { REAL_HOME="$tmp/$1"; mkdir -p "$REAL_HOME"; }

assert_profile_install() {
    local profile="$1" home="$2"
    local dest="$home/.config/opencode/skills"
    local manifest="$home/.config/opencode/agent-skills/manifest.json"
    local got want name rel src

    got=$(find "$dest" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' |
          LC_ALL=C sort | paste -sd ' ' -)
    want=$(profile_sorted "$profile")
    [[ "$got" == "$want" ]] ||
        fail "profile $profile installed [$got], wanted [$want]"

    while IFS= read -r name; do
        [[ -f "$dest/$name/SKILL.md" ]] || fail "missing $dest/$name/SKILL.md"
        [[ ! -d "$dest/$name/agents" ]] || fail "$name kept its agents/ directory"
        [[ -f "$dest/$name/.installed-from" ]] ||
            fail "$name has no .installed-from record"
        src="$fixture/${AGENT_SKILL_PATHS[$name]}"
        while IFS= read -r rel; do
            [[ -f "$dest/$name/$rel" ]] ||
                fail "profile $profile is missing $name/$rel"
        done < <( cd "$src" && find . -type f ! -path './agents/*' -printf '%P\n' )
    done < <(agent_skills_profile_list "$profile")

    agent_skills_profile_list "$profile" | LC_ALL=C sort > "$tmp/expected"
    python3 - "$manifest" "$tmp/expected" <<'PY' || fail "profile $profile manifest mismatch"
import json, sys
manifest = json.load(open(sys.argv[1]))
got = sorted(manifest["skills"])
want = [line.strip() for line in open(sys.argv[2]) if line.strip()]
if manifest.get("tag") != "v1.3.2":
    raise SystemExit("wrong tag")
if manifest.get("commit") != "d1478fcb140db0b93c0c8df17bcfd311844749d0":
    raise SystemExit("wrong commit")
if got != want:
    raise SystemExit(f"skills {got!r} != {want!r}")
PY
}

for profile in core extras full pipeline; do
    new_home "profile-$profile"
    install_agent_skills "$profile" >/dev/null ||
        fail "install_agent_skills $profile failed"
    assert_profile_install "$profile" "$REAL_HOME"
done

# An existing directory is never overwritten, even when it belongs to core and
# the selected profile is extras.
new_home clobber
mkdir -p "$REAL_HOME/.config/opencode/skills/handoff"
printf 'SENTINEL\n' > "$REAL_HOME/.config/opencode/skills/handoff/SKILL.md"
install_agent_skills extras >/dev/null || fail 'extras install with a pre-existing skill failed'
[[ $(<"$REAL_HOME/.config/opencode/skills/handoff/SKILL.md") == SENTINEL ]] ||
    fail 'an existing core skill was overwritten by the extras profile'
[[ -f "$REAL_HOME/.config/opencode/skills/pr/SKILL.md" ]] ||
    fail 'extras were not installed around the existing skill'

# Installing core and then extras keeps the core hashes in the manifest.
new_home cumulative
install_agent_skills core >/dev/null || fail 'core install failed'
install_agent_skills extras >/dev/null || fail 'extras install after core failed'
agent_skills_profile_list extras | LC_ALL=C sort > "$tmp/expected"
python3 - "$REAL_HOME/.config/opencode/agent-skills/manifest.json" "$tmp/expected" <<'PY' || fail 'the manifest dropped core skills when extras was added'
import json, sys
manifest = json.load(open(sys.argv[1]))
want = [line.strip() for line in open(sys.argv[2]) if line.strip()]
if sorted(manifest["skills"]) != want:
    raise SystemExit("manifest did not grow cumulatively")
PY

# A local edit is reported and left in place in a non-core profile too.
new_home edited
install_agent_skills extras >/dev/null || fail 'extras install failed'
printf '\nlocal edit\n' >> "$REAL_HOME/.config/opencode/skills/pr/SKILL.md"
out=$(install_agent_skills extras 2>&1)
[[ "$out" == *"Locally modified skills left untouched: pr"* ]] ||
    fail "a local edit in an extra was not reported: $out"
grep -Fq 'local edit' "$REAL_HOME/.config/opencode/skills/pr/SKILL.md" ||
    fail 'the local edit in an extra was overwritten'

# Hard Skill-tool references read from the pinned SKILL.md files. Every target
# must be installed by the same cumulative profile.
while IFS=: read -r profile from target; do
    agent_skills_profile_list "$profile" | grep -Fxq -- "$target" ||
        fail "$from ($profile) references missing skill $target"
done <<'REFS'
extras:retro:writing-for-agents
extras:improve-codebase-architecture:codebase-design
extras:improve-codebase-architecture:grilling
extras:improve-codebase-architecture:domain-modeling
full:grill-me:grilling
pipeline:implement:tdd
pipeline:implement:code-review
pipeline:to-spec:setup-matt-pocock-skills
pipeline:to-tickets:setup-matt-pocock-skills
REFS

echo 'PASS: agent-skills profiles install cumulative sets with their auxiliary files'
