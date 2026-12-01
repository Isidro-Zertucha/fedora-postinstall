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

# The V1 installer path pulls 1.x; V2 lives under /v2/.
assert_contains "$SCRIPT" 'curl -fsSL https://opencode.ai/v2/install | bash'
assert_not_contains "$SCRIPT" 'curl -fsSL https://opencode.ai/install | bash'
assert_contains "$README" 'OpenCode 2'

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# V1 and V2 share ~/.opencode/bin/opencode, so the upgrade decision cannot be a
# presence check: read the major version and treat an existing V1 as needs-install.
assert_contains "$SCRIPT" 'opencode_major_version() {'
assert_contains "$SCRIPT" 'opencode_major=$(opencode_major_version)'
assert_contains "$SCRIPT" '(( opencode_major >= 2 ))'

awk '/^opencode_major_version\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/version.sh"
[[ -s "$tmp/version.sh" ]] || fail 'could not extract opencode_major_version'
source "$tmp/version.sh"

as_user() { bash -c "$1"; }
REAL_HOME="$tmp/home"
mkdir -p "$REAL_HOME/.opencode/bin"

write_binary() {
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" %s\n' "$1" > "$REAL_HOME/.opencode/bin/opencode"
    chmod +x "$REAL_HOME/.opencode/bin/opencode"
}

write_binary 2.3.4
[[ $(opencode_major_version) == 2 ]] || fail 'a V2 install must report major 2'

write_binary 1.19.6
[[ $(opencode_major_version) == 1 ]] || fail 'a V1 install must report major 1'

rm -f "$REAL_HOME/.opencode/bin/opencode"
# Shadow `command -v opencode` so the absent test isn't polluted by a system
# OpenCode found on PATH.
command() {
    if [[ "$1" == "-v" && "$2" == "opencode" ]]; then
        return 1
    fi
    builtin command "$@"
}
[[ -z $(opencode_major_version) ]] || fail 'an absent OpenCode must report nothing'

echo 'PASS: OpenCode 2 installer with a version-aware V1 upgrade path'
