#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

awk '/^open_menu_input\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$TMP/fn.sh"
[[ -s "$TMP/fn.sh" ]] || fail "could not extract open_menu_input"

{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat "$TMP/fn.sh"
    cat <<EOF
MENU_INPUT_FD=0
open_menu_input; rc=\$?
if [[ -t "\$MENU_INPUT_FD" ]]; then tty=yes; else tty=no; fi
printf 'FD=%s RC=%s TTY=%s\n' "\$MENU_INPUT_FD" "\$rc" "\$tty"
EOF
} > "$TMP/harness.sh"

# A real terminal on fd 0 keeps using fd 0: no extra descriptor is needed.
TERM=xterm script -q -c "bash '$TMP/harness.sh'" /dev/null < /dev/null > "$TMP/pty.out"
assert_contains "$TMP/pty.out" 'FD=0 RC=0 TTY=yes'

# A pipe is the `curl ... | bash` case. The keyboard must come from /dev/tty so
# nothing reads the script source arriving on fd 0. This only applies when the
# process has a controlling terminal to fall back to.
if ( exec 3<>/dev/tty ) >/dev/null 2>&1; then
    printf '' | bash "$TMP/harness.sh" > "$TMP/pipe.out"
    grep -Eq 'FD=[1-9][0-9]* RC=0 TTY=yes' "$TMP/pipe.out" ||
        fail "pipe input must fall back to a TTY: $(cat "$TMP/pipe.out")"
fi

# Files and /dev/null are deliberately non-interactive, even if /dev/tty exists.
printf '' > "$TMP/input"
bash "$TMP/harness.sh" < "$TMP/input" > "$TMP/file.out"
assert_contains "$TMP/file.out" 'FD=0 RC=1 TTY=no'

bash "$TMP/harness.sh" < /dev/null > "$TMP/null.out"
assert_contains "$TMP/null.out" 'FD=0 RC=1 TTY=no'

# A pipe with no controlling terminal must not open /dev/tty either.
printf '' | setsid bash "$TMP/harness.sh" > "$TMP/no-tty.out"
assert_contains "$TMP/no-tty.out" 'FD=0 RC=1 TTY=no'

# Both picker screens and the AnvilDroid confirmation read the resolved fd.
grep -Fq "if [[ ! -t \"\$MENU_INPUT_FD\" ]]; then" "$SCRIPT" ||
    fail 'run_menu must check the resolved keyboard fd'
grep -Fq "if [[ -t \"\$MENU_INPUT_FD\" ]]; then" "$SCRIPT" ||
    fail 'AnvilDroid must check the resolved keyboard fd'

# The install body runs from main after the whole script has been parsed.
grep -Eq '^main\(\) \{' "$SCRIPT" || fail 'missing main() function'
grep -Fqx 'main "$@"' "$SCRIPT" || fail 'main "$@" must be the last call'

echo 'PASS: picker keyboard falls back to /dev/tty only for piped input'
