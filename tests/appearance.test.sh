#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"
GUIDE="$ROOT/CAELESTIA.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}
assert_not_contains() {
    ! grep -Fq -- "$2" "$1" || fail "did not expect '$2' in $1"
}

# Static contract: opt-in, KDE-only, and placed with the other desktop entries.
assert_contains "$SCRIPT" 'section_appearance() {'
assert_contains "$SCRIPT" '[appearance]="KDE polish'
assert_contains "$SCRIPT" '"flatpak qol appearance mycomputer mousam gsconnect"'
if grep -Eq '^DEFAULT_SECTIONS=.*appearance' "$SCRIPT"; then
    fail 'appearance must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*appearance' "$SCRIPT"; then
    fail 'appearance must be an optional section'
fi
assert_contains "$README" '| `appearance`'
assert_contains "$README" 'CAELESTIA.md'
assert_contains "$GUIDE" 'Caelestia'
assert_contains "$GUIDE" 'apply-launcher-left.py'
assert_contains "$GUIDE" 'apply-logo-size.py'
assert_contains "$GUIDE" 'apply-cli-apply-path.py'
assert_contains "$GUIDE" 'shell.json'
assert_contains "$GUIDE" 'skwd-helm current'

# The section must not use kreadconfig/kwriteconfig against shell.json: it is
# JSON, and the guide is the only place that config is discussed.
if grep -Fq 'shell.json' "$SCRIPT"; then
    fail 'the appearance section must not touch Caelestia shell.json'
fi

# Behaviour: extract the section and run it against stubs, then inspect the
# keys it would write. This is a KDE-only section, so a GNOME/COSMIC box must
# leave without writing anything.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export ACTION_LOG="$tmp/actions.log"
: > "$ACTION_LOG"

awk '/^section_appearance\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/section.sh"
for fn in write_darkly_decoration write_darkly_dolphin_style write_dolphin_layout; do
    awk -v start="$fn() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' \
        "$SCRIPT" >> "$tmp/section.sh"
done
grep -Fq 'section_appearance() {' "$tmp/section.sh" ||
    fail 'could not extract section_appearance'
grep -Fq 'write_dolphin_layout() {' "$tmp/section.sh" ||
    fail 'could not extract the Dolphin layout helper'

run_case() {
    local kde_rc="$1" rpm_rc="$2" copr_rc="$3"
    : > "$ACTION_LOG"
    KDE_RC="$kde_rc" RPM_RC="$rpm_rc" COPR_RC="$copr_rc" ACTION_LOG="$ACTION_LOG" \
        bash -c '
            source "$1"
            header() { :; }
            warn() { printf "WARN %s\n" "$*" >>"$ACTION_LOG"; }
            err() { printf "ERR %s\n" "$*" >>"$ACTION_LOG"; }
            log() { :; }
            ok() { printf "OK %s\n" "$*" >>"$ACTION_LOG"; }
            dnf() { printf "DNF %s\n" "$*" >>"$ACTION_LOG"; }
            rpm() { return "$RPM_RC"; }
            has_kde() { return "$KDE_RC"; }
            copr_enable_guarded() {
                printf "COPR %s\n" "$*" >>"$ACTION_LOG"
                return "$COPR_RC"
            }
            kde_write() {
                printf "WRITE %s %s %s %s\n" "$1" "$2" "$3" "$4" >>"$ACTION_LOG"
            }
            step() {
                local desc="$1"; shift
                printf "STEP %s\n" "$desc" >>"$ACTION_LOG"
                "$@" || true
            }
            FEDORA_VER=45
            REAL_USER=$(id -un)
            REAL_HOME="$HOME"
            section_appearance
        ' _ "$tmp/section.sh"
}

# No KDE: warn once and write nothing.
run_case 1 1 1
grep -Fq 'WARN No KDE Plasma session found' "$ACTION_LOG" ||
    fail 'non-KDE systems must be told why the section skipped'
if grep -Fq 'WRITE ' "$ACTION_LOG"; then
    fail 'non-KDE systems must not receive any KDE config writes'
fi

# KDE with Darkly already installed: every look key lands.
run_case 0 0 1
for line in \
    'WRITE kdeglobals Icons Theme Papirus-Dark' \
    'WRITE kwinrc org.kde.kdecoration2 ButtonsOnRight IAX' \
    'WRITE kwinrc org.kde.kdecoration2 ButtonsOnLeft ' \
    'WRITE kdeglobals KDE widgetStyle darkly' \
    'WRITE kwinrc org.kde.kdecoration2 library org.kde.darkly' \
    'WRITE darklyrc Windeco ButtonSize ButtonLarge' \
    'WRITE darklyrc Windeco TitleAlignment AlignCenter' \
    'WRITE darklyrc Windeco DrawBorderOnMaximizedWindows false' \
    'WRITE darklyrc Style DolphinSidebarOpacity 78' \
    'WRITE darklyrc Style DolphinViewOpacity 92' \
    'WRITE dolphinrc PlacesPanel IconSize 26' \
    'WRITE dolphinrc DetailsMode IconSize 22' \
    'WRITE dolphinrc DetailsMode PreviewSize 48' \
    'WRITE dolphinrc MainWindow MenuBar Disabled'; do
    grep -Fq "$line" "$ACTION_LOG" || fail "missing key write: $line"
done

# KDE without Darkly and with an unusable COPR: Papirus, the button layout and
# Dolphin still land; Darkly-only keys must not be written.
run_case 0 1 1
grep -Fq 'WARN Darkly COPR unusable' "$ACTION_LOG" ||
    fail 'an unusable Darkly COPR must be reported'
grep -Fq 'WRITE kdeglobals Icons Theme Papirus-Dark' "$ACTION_LOG" ||
    fail 'Papirus must still be applied without Darkly'
grep -Fq 'WRITE dolphinrc MainWindow MenuBar Disabled' "$ACTION_LOG" ||
    fail 'Dolphin layout must still be applied without Darkly'
if grep -Fq 'WRITE darklyrc ' "$ACTION_LOG"; then
    fail 'Darkly-only keys must not be written when Darkly is unavailable'
fi

echo 'PASS: KDE appearance section is opt-in, KDE-only and idempotent per key'
