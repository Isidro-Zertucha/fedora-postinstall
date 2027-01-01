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

# HyperFrames is an opt-in Media & creativity section that installs the npm
# CLI and its core agent skills, next to FilmCraft in the picker.
assert_contains "$SCRIPT" 'hyperframes_node_ok() {'
assert_contains "$SCRIPT" 'section_hyperframes() {'
assert_contains "$SCRIPT" '[hyperframes]="HyperFrames — HTML-to-MP4 motion graphics CLI + agent skills (npm)"'
assert_contains "$SCRIPT" '"vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft hyperframes drift audacity blender drawio upscayl photos opencodesign artcraft neutron"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]filmcraft[[:space:]]hyperframes[[:space:]]drift([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'hyperframes must be an optional section between filmcraft and drift'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*hyperframes' "$SCRIPT"; then
    fail 'hyperframes must not be a default section'
fi
assert_contains "$README" '| `hyperframes`'
assert_contains "$README" 'HyperFrames'
assert_contains "$README" 'heygen-com/hyperframes'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^hyperframes_node_version\(\) \{/ { p=1 } /^section_hyperframes\(\) \{/ { exit } p { print }' \
    "$SCRIPT" > "$tmp/helpers.sh"
awk '/^section_hyperframes\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
[[ -s "$tmp/helpers.sh" && -s "$tmp/section.sh" ]] ||
    fail 'could not extract hyperframes helpers/section'

# Node threshold: 22.19 is the minimum documented by HyperFrames.
for v in 22.19.0 22.20.1 23.0.0 24.0.0; do
    mkdir -p "$tmp/node-$v"
    printf '#!/bin/sh\necho v%s\n' "$v" > "$tmp/node-$v/node"
    chmod +x "$tmp/node-$v/node"
    (
        PATH="$tmp/node-$v:/usr/bin:/bin"
        # shellcheck disable=SC1090
        source "$tmp/helpers.sh"
        hyperframes_node_ok || exit 1
    ) || fail "Node v$v must satisfy HyperFrames"
done
for v in 20.19.0 22.18.9 22.9.0; do
    mkdir -p "$tmp/node-$v"
    printf '#!/bin/sh\necho v%s\n' "$v" > "$tmp/node-$v/node"
    chmod +x "$tmp/node-$v/node"
    (
        PATH="$tmp/node-$v:/usr/bin:/bin"
        source "$tmp/helpers.sh"
        ! hyperframes_node_ok
    ) || fail "Node v$v must be rejected"
done

# Section body: fresh machine installs CLI globally and core skills as user.
mkdir -p "$tmp/bin"
cat > "$tmp/bin/node" <<'EOF'
#!/bin/sh
echo v22.19.0
EOF
cat > "$tmp/bin/npm" <<'EOF'
#!/bin/sh
printf 'NPM %s\n' "$*" >> "$ACTION_LOG"
EOF
cat > "$tmp/bin/ffmpeg" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$tmp/bin/node" "$tmp/bin/npm" "$tmp/bin/ffmpeg"

export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    printf 'ACTION_LOG=%q\n' "$ACTION_LOG"
    cat <<'STUBS'
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
dnf() { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
rpm() { return 1; }
as_user() {
    printf 'AS_USER %s\n' "$*" >> "$ACTION_LOG"
}
STUBS
    cat "$tmp/helpers.sh"
    cat "$tmp/section.sh"
    printf '%s\n' 'FAILED_STEPS=()' 'REAL_USER=isidro' "REAL_HOME=$tmp/home" \
        'section_hyperframes' \
        'printf "FAILED=%s\\n" "${#FAILED_STEPS[@]}" >> "$ACTION_LOG"'
} > "$tmp/harness.sh"
mkdir -p "$tmp/home"

PATH="$tmp/bin:/usr/bin:/bin" bash "$tmp/harness.sh" >/dev/null 2>&1 ||
    fail 'section_hyperframes failed under stubs'
assert_contains "$ACTION_LOG" 'NPM install -g hyperframes'
assert_contains "$ACTION_LOG" "AS_USER HOME='$tmp/home'"
assert_contains "$ACTION_LOG" 'skills update'
assert_contains "$ACTION_LOG" 'FAILED=0'
if grep -Fq 'ERR ' "$ACTION_LOG"; then
    fail "section_hyperframes reported an error: $(cat "$ACTION_LOG")"
fi

# Old Node: tries the Fedora package, then reports a clear failure instead of
# installing a CLI that cannot run.
cat > "$tmp/bin/node" <<'EOF'
#!/bin/sh
echo v20.0.0
EOF
chmod +x "$tmp/bin/node"
: > "$ACTION_LOG"
PATH="$tmp/bin:/usr/bin:/bin" bash "$tmp/harness.sh" >/dev/null 2>&1 ||
    fail 'section_hyperframes hard-failed on old Node'
assert_contains "$ACTION_LOG" 'DNF -y install nodejs npm'
assert_contains "$ACTION_LOG" 'Node.js >= 22.19'
assert_contains "$ACTION_LOG" 'FAILED=1'
if grep -Fq 'NPM install -g hyperframes' "$ACTION_LOG"; then
    fail 'must not install the CLI when Node is too old'
fi

echo 'PASS: HyperFrames installs CLI + core agent skills as an opt-in section'
