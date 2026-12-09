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
assert_contains "$SCRIPT" 'build_brand_icon_theme() {'
assert_contains "$SCRIPT" 'install_brand_icon_theme() {'
assert_contains "$SCRIPT" 'sync_greeter_icon_theme() {'
assert_contains "$SCRIPT" 'willow-icons-light Papirus-Light Papirus-Dark Papirus'
assert_contains "$SCRIPT" 'Inherits=%s,hicolor'
assert_not_contains "$SCRIPT" 'kde_write kdeglobals Icons Theme Papirus-Dark'
if grep -Eq '^DEFAULT_SECTIONS=.*appearance' "$SCRIPT"; then
    fail 'appearance must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*appearance' "$SCRIPT"; then
    fail 'appearance must be an optional section'
fi
assert_contains "$README" '| `appearance`'
assert_contains "$README" 'Willow Light'
assert_contains "$README" 'CAELESTIA.md'
assert_contains "$GUIDE" 'Caelestia'
assert_contains "$GUIDE" 'willow-brand'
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
    KDE_RC="$kde_rc" RPM_RC="$rpm_rc" COPR_RC="$copr_rc" \
        BRAND_RC="${BRAND_RC:-0}" ACTION_LOG="$ACTION_LOG" \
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
            brand_base_theme() {
                [[ "$BRAND_RC" -eq 0 ]] || return 1
                printf "willow-icons-light\n"
            }
            brand_theme_id() { printf "willow-brand\n"; }
            install_brand_icon_theme() {
                printf "BRAND %s %s\n" "$1" "$2" >>"$ACTION_LOG"
            }
            sync_greeter_icon_theme() {
                printf "GREETER %s\n" "$1" >>"$ACTION_LOG"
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
    'BRAND willow-icons-light willow-brand' \
    'WRITE kdeglobals Icons Theme willow-brand' \
    'GREETER willow-brand' \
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

# KDE without any icon pack: warn and leave the icon theme alone, but keep the
# Darkly and Dolphin work usable.
BRAND_RC=1 run_case 0 0 1
grep -Fq 'WARN No icon pack found' "$ACTION_LOG" ||
    fail 'a missing icon pack must be reported'
if grep -Eq '^(BRAND|GREETER) ' "$ACTION_LOG"; then
    fail 'no brand theme should be installed without an icon pack'
fi
if grep -Fq 'WRITE kdeglobals Icons Theme' "$ACTION_LOG"; then
    fail 'the icon theme must not be guessed without an icon pack'
fi
grep -Fq 'WRITE darklyrc Windeco ButtonSize ButtonLarge' "$ACTION_LOG" ||
    fail 'Darkly must still be applied without an icon pack'

# KDE without Darkly and with an unusable COPR: Papirus, the button layout and
# Dolphin still land; Darkly-only keys must not be written.
run_case 0 1 1
grep -Fq 'WARN Darkly COPR unusable' "$ACTION_LOG" ||
    fail 'an unusable Darkly COPR must be reported'
grep -Fq 'WRITE kdeglobals Icons Theme willow-brand' "$ACTION_LOG" ||
    fail 'the icon theme must still be applied without Darkly'
grep -Fq 'WRITE dolphinrc MainWindow MenuBar Disabled' "$ACTION_LOG" ||
    fail 'Dolphin layout must still be applied without Darkly'
if grep -Fq 'WRITE darklyrc ' "$ACTION_LOG"; then
    fail 'Darkly-only keys must not be written when Darkly is unavailable'
fi

# Behaviour: the derived theme keeps the pack for KDE/system icons and copies
# the original hicolor artwork for every application, even when the pack ships
# its own restyled version of the same name. Extract the helpers and run them
# on a synthetic tree so the check does not depend on the host's icon packs.
awk '/^brand_icon_roots\(\) \{/ { p=1 } p { print } /^section_appearance\(\) \{/ { exit }' \
    "$SCRIPT" | sed '$d' > "$tmp/brand.sh"
grep -Fq 'build_brand_icon_theme() {' "$tmp/brand.sh" ||
    fail 'could not extract the brand icon helpers'

gen="$tmp/gen"
mkdir -p "$gen/user/icons/willow-icons-light/48/apps" \
         "$gen/user/icons/Papirus-Light/48/apps" \
         "$gen/share/icons/hicolor/16x16/apps" \
         "$gen/share/icons/hicolor/scalable/apps" \
         "$gen/share/icons/hicolor/64x64@2/apps" \
         "$gen/applications" \
         "$gen/bin"
printf '[Icon Theme]\nName=Willow Light\n' \
    > "$gen/user/icons/willow-icons-light/index.theme"
printf '[Icon Theme]\nName=Papirus Light\n' > "$gen/user/icons/Papirus-Light/index.theme"
: > "$gen/user/icons/willow-icons-light/48/apps/orca.svg"           # accessibility icon
: > "$gen/user/icons/willow-icons-light/48/apps/packed.svg"         # pack restyles an app; original wins
: > "$gen/user/icons/Papirus-Light/48/apps/papirus-only.svg"        # decoy for base detection
: > "$gen/share/icons/hicolor/16x16/apps/orca-ide.png"
: > "$gen/share/icons/hicolor/scalable/apps/firefox.svg"
: > "$gen/share/icons/hicolor/64x64@2/apps/firefox.png"
: > "$gen/share/icons/hicolor/16x16/apps/packed.png"
: > "$gen/share/icons/hicolor/16x16/apps/pinned-app.png"
: > "$gen/share/icons/hicolor/16x16/apps/gone-app.png"
: > "$gen/share/icons/hicolor/16x16/apps/org.kde.kate.png"
: > "$gen/share/icons/hicolor/16x16/apps/kf6-kio.png"
: > "$gen/share/icons/hicolor/16x16/apps/mystery.png"

desktop_entry() {
    printf '[Desktop Entry]\nType=Application\nIcon=%s\n' "$1" \
        > "$gen/applications/$2.desktop"
}
desktop_entry orca-ide orca-ide
desktop_entry firefox firefox
desktop_entry packed packed
desktop_entry org.kde.kate kate
desktop_entry kf6-kio kio
desktop_entry mystery mystery
printf '[Desktop Entry]\nType=Application\nIcon=pinned-app\nNoDisplay=true\n' \
    > "$gen/applications/pinned.desktop"
printf '[Desktop Entry]\nType=Application\nIcon=gone-app\nHidden=true\n' \
    > "$gen/applications/gone.desktop"

cat > "$gen/bin/rpm" <<'RPM'
#!/usr/bin/env bash
case "$*" in
    *'%{NAME}'*kf6-kio.png*) echo kf6-kio ;;
    *'%{NAME}'*mystery.png*) echo mystery-app ;;
    *mystery-app*) echo https://kde.org/ ;;
    *) exit 1 ;;
esac
RPM
chmod +x "$gen/bin/rpm"

PATH="$gen/bin:$PATH" \
BRAND_ICON_ROOTS="$gen/user/icons:$gen/share/icons" \
BRAND_DESKTOP_DIRS="$gen/applications" \
    bash -c '
        source "$1"
        REAL_HOME=/nonexistent
        base=$(brand_base_theme)
        [[ $base == willow-icons-light ]] || { echo "base=$base"; exit 1; }
        [[ $(brand_theme_id "$base") == willow-brand ]] || { echo id-fail; exit 1; }
        build_brand_icon_theme "$base" "$2" || exit 1
    ' _ "$tmp/brand.sh" "$gen/out" || fail 'brand theme generation failed'

for f in 16x16/apps/orca-ide.png scalable/apps/firefox.svg \
         64x64@2/apps/firefox.png 16x16/apps/packed.png \
         16x16/apps/pinned-app.png; do
    [[ -f "$gen/out/$f" ]] || fail "expected brand icon $f"
done
for f in 16x16/apps/gone-app.png 16x16/apps/org.kde.kate.png \
         16x16/apps/kf6-kio.png 16x16/apps/mystery.png; do
    [[ ! -e "$gen/out/$f" ]] || fail "did not expect $f in the brand theme"
done
assert_contains "$gen/out/index.theme" 'Name=Willow Light (brand icons)'
assert_contains "$gen/out/index.theme" 'Inherits=willow-icons-light,hicolor'
assert_contains "$gen/out/index.theme" 'Directories=16x16/apps,64x64@2/apps,scalable/apps'
assert_contains "$gen/out/index.theme" 'Scale=2'
# Declared directories must exist: Willow's own index.theme lists stale ones and
# the derived theme must not copy that mistake.
while IFS= read -r d; do
    [[ -d "$gen/out/$d" ]] || fail "declared icon directory missing: $d"
done < <(sed -n 's/^Directories=//p' "$gen/out/index.theme" | tr ',' '\n')

# A leftover per-user copy would shadow the system theme under XDG precedence,
# so a system install drops it; a user install keeps writing to its own copy.
source "$tmp/brand.sh"
shadow_home="$tmp/shadow/home"
mkdir -p "$shadow_home/.local/share/icons/willow-brand"
: > "$shadow_home/.local/share/icons/willow-brand/index.theme"
drop_shadow_brand_theme /usr/share/icons willow-brand "$shadow_home"
[[ ! -e "$shadow_home/.local/share/icons/willow-brand" ]] ||
    fail 'a system install must remove the shadowing per-user brand theme'
mkdir -p "$shadow_home/.local/share/icons/willow-brand"
: > "$shadow_home/.local/share/icons/willow-brand/index.theme"
drop_shadow_brand_theme "$shadow_home/.local/share/icons" willow-brand "$shadow_home"
[[ -d "$shadow_home/.local/share/icons/willow-brand" ]] ||
    fail 'a user install must keep its own brand theme'
drop_shadow_brand_theme /usr/share/icons willow-brand ""
[[ -d "$shadow_home/.local/share/icons/willow-brand" ]] ||
    fail 'a run without a home directory must not touch anything'

echo 'PASS: KDE appearance section is opt-in, KDE-only and idempotent per key'
