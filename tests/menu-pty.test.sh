#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"

fail() { echo "FAIL: $*" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Build a harness with the real picker and the real section metadata, stubbing
# only what a standalone function needs. `script` gives it a genuine pty whose
# row count tput reads, so the viewport check uses real terminal geometry.
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    sed -n '/^DEFAULT_SECTIONS=/,/^)/p' "$SCRIPT"
    sed -n '/^OPTIONAL_SECTIONS=/,/^)/p' "$SCRIPT"
    awk '/^declare -A SECTION_DESC=\(/ { p=1 } p { print } p && /^\)/ { exit }' "$SCRIPT"
    awk '/^declare -A SECTION_NOTICE=\(/ { p=1 } p { print } p && /^\)/ { exit }' "$SCRIPT"
    awk '/^MENU_CATEGORY_NAMES=\(/ { p=1 } p { print } p && /^\)/ { exit }' "$SCRIPT"
    awk '/^MENU_CATEGORY_MEMBERS=\(/ { p=1 } p { print } p && /^\)/ { exit }' "$SCRIPT"
    cat <<'STUBS'
BOLD=''
NC=''
MENU_INPUT_FD=0
AGENT_SKILLS_PROFILE=core
validate_menu_categories() { :; }
clear() { :; }
err() { printf 'ERR %s\n' "$*"; }
log() { :; }
STUBS
    awk '/^read_menu_key\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT"
    awk '/^run_menu\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT"
    printf '%s\n' 'run_menu' \
        "printf 'RESULT sections=%s profile=%s\\n' \"\$ONLY_SECTIONS\" \"\${AGENT_SKILLS_PROFILE:-}\""
} > "$tmp/harness.sh"

# Seven rights open Gaming; ten downs put the cursor on anvildroid
# (index 10 of 11 members). The extra keys are the ones a terminal driver can
# emit: none may change the selection.
KEYS='\e[C\e[C\e[C\e[C\e[C\e[C\e[C\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e\e[5~\e[6~\e[H\e[F\e[1;5A\e[1;5Bq'

for rows in 30 24 16; do
    printf '%b' "$KEYS" > "$tmp/in"
    TERM=xterm script -q -c "stty rows $rows cols 100; bash '$tmp/harness.sh'" /dev/null \
        < "$tmp/in" > "$tmp/out" || fail "pty run failed at $rows rows"

    # Last rendered frame only, after stripping SGR/reverse-video escapes.
    sed -E $'s/\x1b\[[0-9;]*[A-Za-z]//g' "$tmp/out" |
        awk '/==> Select sections/{ n=NR } /^ERR /{ end=NR-2 } { line[NR]=$0 } END { end = end ? end : NR; for (i=n; i<=end; i++) print line[i] }' \
        > "$tmp/frame"
    [[ -s "$tmp/frame" ]] || fail "no picker frame at $rows rows"

    rows_drawn=$(grep -Ec '^[[:space:]]*[0-9]+\) \[[ x]\]' "$tmp/frame" || true)
    case "$rows" in
        30|24) expected_rows=11 ;;
        16)    expected_rows=8 ;;
    esac
    [[ "$rows_drawn" == "$expected_rows" ]] ||
        fail "at $rows rows expected $expected_rows member rows, got $rows_drawn"

    total_lines=$(wc -l < "$tmp/frame")
    (( total_lines <= rows )) || fail "frame overflows $rows rows: $total_lines lines"

    grep -Fq '11) [ ] anvildroid' "$tmp/frame" ||
        fail "at $rows rows the cursor row (anvildroid) is not visible"

    # Reverse video must be on that row, not on a row scrolled out of view.
    grep -Fq $'\e[7m  11) [ ] anvildroid' "$tmp/out" ||
        fail "at $rows rows the highlighted row is not anvildroid"

    if (( rows == 16 )); then
        grep -Fq 'more above' "$tmp/frame" || fail 'missing above indicator at 16 rows'
    fi
done

# Nothing starts checked: the first frame must show every row blank, so a user
# who just presses ENTER cannot install defaults they never saw.
printf 'q' > "$tmp/in"
TERM=xterm script -q -c "stty rows 24 cols 100; bash '$tmp/harness.sh'" /dev/null \
    < "$tmp/in" > "$tmp/out" || fail 'pty default-state run failed'
grep -Fq 'total: 0' "$tmp/out" || fail 'picker must start with nothing selected'
grep -Fq '1) [ ] base' "$tmp/out" || fail 'base must start unchecked'
grep -Fq '1) [x] base' "$tmp/out" && fail 'base must not start pre-checked'

# Arrow right still changes category; an ESC-only press must not quit.
printf '%b' '\e[C\e[C\e[Cq' > "$tmp/in"
TERM=xterm script -q -c "stty rows 24 cols 100; bash '$tmp/harness.sh'" /dev/null \
    < "$tmp/in" > "$tmp/out" || fail 'pty category run failed'
grep -Fq 'step 4/12: Utilities' "$tmp/out" || fail 'right arrow did not advance category'
[[ $(grep -Fc 'Cancelled.' "$tmp/out") -eq 1 ]] || fail 'ESC or arrows quit the picker early'

# Selecting anvildroid surfaces its risk notice before the install is confirmed.
printf '%b' '\e[C\e[C\e[C\e[C\e[C\e[C\e[C\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B\e[B \e[C\e[C\e[C\e[C\nq' > "$tmp/in"
TERM=xterm script -q -c "stty rows 24 cols 100; bash '$tmp/harness.sh'" /dev/null \
    < "$tmp/in" > "$tmp/out" || fail 'pty review run failed'
grep -Fq '==> Review selection' "$tmp/out" || fail 'review screen was not reached'
grep -Fq '! anvildroid: experimental Waydroid/COD Mobile account risk' "$tmp/out" ||
    fail 'anvildroid risk notice is missing from the review screen'
grep -Fq 'layer-shell (KDE, Hyprland, Sway)' "$tmp/out" ||
    fail 'layer-shell compositor note is missing from the review screen'
grep -Fq 'not GNOME or X11' "$tmp/out" ||
    fail 'layer-shell unsupported compositors are missing from the review screen'

# Marking agent-skills opens a profile step whose options are X-marked; choosing
# extras is carried into review and into AGENT_SKILLS_PROFILE.
printf '%b' '\e[C\e[C\e[C\e[C\e[C\e[C\e[B\e[B\e[B\e[B\e[B\e[B\e[B \n\n\n\n\n\n\e[B \n\n' > "$tmp/in"
TERM=xterm script -q -c "stty rows 24 cols 100; bash '$tmp/harness.sh'" /dev/null \
    < "$tmp/in" > "$tmp/out" || fail 'pty agent-skills profile run failed'
grep -Fq '==> Agent skills profile' "$tmp/out" ||
    fail 'agent-skills profile step did not open'
grep -Fq '1) [x] core' "$tmp/out" || fail 'core profile option is missing'
grep -Fq '2) [ ] extras' "$tmp/out" || fail 'extras profile option is missing'
grep -Fq '3) [ ] full' "$tmp/out" || fail 'full profile option is missing'
grep -Fq '2) [x] extras' "$tmp/out" || fail 'choosing extras did not mark it with an x'
grep -Fq '[x] agent-skills (extras)' "$tmp/out" ||
    fail 'review did not show the chosen agent-skills profile'
grep -Fq 'RESULT sections=agent-skills profile=extras' "$tmp/out" ||
    fail 'picker did not set the chosen agent-skills profile'

# Enter accepts the default core profile without extra keys.
printf '%b' '\e[C\e[C\e[C\e[C\e[C\e[C\e[B\e[B\e[B\e[B\e[B\e[B\e[B \n\n\n\n\n\n\n\n' > "$tmp/in"
TERM=xterm script -q -c "stty rows 24 cols 100; bash '$tmp/harness.sh'" /dev/null \
    < "$tmp/in" > "$tmp/out" || fail 'pty agent-skills default profile run failed'
grep -Fq '[x] agent-skills (core)' "$tmp/out" ||
    fail 'review did not show the default core profile'
grep -Fq 'RESULT sections=agent-skills profile=core' "$tmp/out" ||
    fail 'picker did not keep the default core profile'

echo 'PASS: picker keeps the cursor visible at 30/24/16 pty rows and shows risk notices'
