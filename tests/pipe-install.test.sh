#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"
ADVANCED="$ROOT/ADVANCED.md"
MENU_TEST="$ROOT/tests/menu.test.sh"
URL='https://raw.githubusercontent.com/Isidro-Zertucha/fedora-postinstall/main/fedora-postinstall.sh'

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}
assert_not_contains() {
    ! grep -Fq -- "$2" "$1" || fail "unexpected '$2' in $1"
}
assert_line() {
    grep -Fxq -- "$2" "$1" || fail "expected exact line '$2' in $1"
}

# require_root must show the piped remote invocation, with and without args.
assert_contains "$SCRIPT" 'err "  curl -fsSL $REPO_RAW | sudo bash"'
assert_contains "$SCRIPT" 'err "  curl -fsSL $REPO_RAW | sudo bash -s -- $*"'
assert_not_contains "$SCRIPT" 'sudo bash -c \"\$(curl -fsSL $REPO_RAW)\"'

# Help and header comments must describe the same pipe form.
assert_line "$SCRIPT" '  curl -fsSL $REPO_RAW | sudo bash'
assert_line "$SCRIPT" '  curl -fsSL $REPO_RAW | sudo bash -s -- [flags]'
assert_not_contains "$SCRIPT" 'as bash -c "$(curl …)"'
assert_not_contains "$SCRIPT" '# bash -c "$(curl …)" form'

# README keeps exactly one installation command: the pipe.
assert_contains "$README" "curl -fsSL $URL | sudo bash"
assert_not_contains "$README" 'sudo bash -c "$(curl -fsSL'
assert_not_contains "$README" 'curl -fsSLO '
assert_not_contains "$README" 'sudo ./fedora-postinstall.sh'
assert_not_contains "$README" 'Why `bash -c "$(curl …)"`'

# Advanced examples pass flags through bash -s --.
assert_contains "$ADVANCED" "curl -fsSL $URL | sudo bash -s -- --only codecs,gaming"
assert_contains "$ADVANCED" "curl -fsSL $URL | sudo bash -s -- --with privacy --dns cloudflare"
assert_not_contains "$ADVANCED" 'Use `bash -c "$(curl …)"`'

# The menu test must pin the same command, not the retired form.
assert_contains "$MENU_TEST" "curl -fsSL $URL | sudo bash"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# On this non-root, non-Fedora host the real piped command stops at require_root;
# it must still print the new hint and must not write a log file. The log may
# already exist from a real install on this machine, so compare its state
# instead of requiring it to be absent: require_root must not create or touch it.
log_state() {
    stat -c '%Y:%s' /var/log/fedora-postinstall.log 2>/dev/null || echo absent
}
before_log=$(log_state)
set +e
cat "$SCRIPT" | bash > "$tmp/real.out" 2>&1
real_rc=$?
set -e
(( real_rc != 0 )) || fail 'non-root piped run should stop at require_root'
assert_contains "$tmp/real.out" "curl -fsSL $URL | sudo bash"
[[ "$(log_state)" == "$before_log" ]] || fail 'require_root must stop before touching the log'

# Same pipe into a temporary copy with only environment guards neutralized:
# the real picker must open from /dev/tty and finish on q.
sed \
    -e 's/^require_root .*/:/' \
    -e 's/^require_fedora$/:/' \
    -e 's/^require_mutable_system$/:/' \
    -e 's/^touch "\$LOG_FILE"$/:/' \
    -e 's/^log "User: .*/:/' \
    "$SCRIPT" > "$tmp/harness.sh"
printf 'q' > "$tmp/in"
TERM=xterm script -q -c "stty rows 24 cols 100; cat '$tmp/harness.sh' | bash" /dev/null \
    < "$tmp/in" > "$tmp/harness.out"
assert_contains "$tmp/harness.out" '==> Select sections'
assert_contains "$tmp/harness.out" 'Cancelled.'

echo 'PASS: piped install command, flags and TTY picker are wired'
