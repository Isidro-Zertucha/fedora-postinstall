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

# Godot Engine is opt-in Development: Fedora's own package, no vendor repo,
# no Flathub sandbox and no pinned upstream tarball.
assert_contains "$SCRIPT" 'section_godot() {'
assert_contains "$SCRIPT" 'step "Godot Engine (Fedora package)" dnf -y install godot'
assert_contains "$SCRIPT" '[godot]="Godot Engine — 2D/3D game engine and editor (Fedora package)"'
assert_contains "$SCRIPT" '"cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]godot([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'godot must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*godot' "$SCRIPT"; then
    fail 'godot must not be a default section'
fi
assert_contains "$README" '| `godot`'
assert_contains "$README" 'Godot Engine'
assert_contains "$README" 'Export templates stay an opt-in download'
assert_contains "$README" '`godot` uses Fedora'"'"'s package'

section=$(awk -v start="section_godot() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_godot'
for forbidden in 'flatpak install' 'install_latest_github_rpm' 'godotengine.org' 'curl -fsSL' 'dnf copr'; do
    assert_not_contains <(printf '%s\n' "$section") "$forbidden"
done

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<'STUBS'
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
dnf() { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_godot'
} > "$tmp/harness.sh"

bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_godot failed under stubs'
assert_contains "$ACTION_LOG" 'DNF -y install godot'
assert_contains "$ACTION_LOG" 'OK Godot updates through dnf/update-all'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_godot reported an error: $(cat "$ACTION_LOG")"
fi

echo 'PASS: Godot installs from Fedora repos as an opt-in section'
