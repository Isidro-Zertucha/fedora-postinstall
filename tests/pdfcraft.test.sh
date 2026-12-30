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

# PdfCraft is an opt-in single-app Productivity section, never a default.
assert_contains "$SCRIPT" 'section_pdfcraft() {'
assert_contains "$SCRIPT" '[pdfcraft]="PdfCraft — single-app open-source PDF workbench (ArtCraft Flatpak; alpha)"'
assert_contains "$SCRIPT" '"discord telegram whatsapp slack quoth foliate pdfcraft newsflash browser localsend freefilesync syncthing alto onlyoffice morrow"'
if grep -Eq '^DEFAULT_SECTIONS=.*pdfcraft' "$SCRIPT"; then
    fail 'pdfcraft must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]pdfcraft([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'pdfcraft must be an optional section'
fi
assert_contains "$README" '| `pdfcraft`'
assert_contains "$README" 'Early alpha'
assert_contains "$README" 'onlyoffice'

section=$(awk -v start="section_pdfcraft() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_pdfcraft'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"

assert_contains "$tmp/section.sh" 'ensure_flatpak'
assert_contains "$tmp/section.sh" 'ensure_artcraft_flatpak_remote'
assert_contains "$tmp/section.sh" 'artcraft-oci ai.storyteller.pdfcraft'
assert_contains "$tmp/section.sh" 'early alpha'
assert_contains "$tmp/section.sh" 'ONLYOFFICE'
# It must install only PdfCraft, not the 18-app suite, and leave defaults alone.
for app in anicraft cadcraft deckcraft designcraft effectcraft figcraft filmcraft gridcraft lightcraft materialcraft photocraft soundcraft stencilcraft texturecraft vectorcraft wordcraft; do
    assert_not_contains "$tmp/section.sh" "$app"
done
for forbidden in 'xdg-mime' 'gio mime' 'update-alternatives'; do
    assert_not_contains "$tmp/section.sh" "$forbidden"
done

: > "$tmp/actions.log"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u' "export ACTION_LOG=$tmp/actions.log"
    cat <<'STUBS'
header() { printf 'HEADER %s\n' "$*" >> "$ACTION_LOG"; }
log()    { printf 'LOG %s\n' "$*" >> "$ACTION_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$ACTION_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$ACTION_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$ACTION_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
ensure_flatpak() { printf 'ENSURE_FLATPAK\n' >> "$ACTION_LOG"; }
ensure_artcraft_flatpak_remote() { printf 'ENSURE_ARTCRAFT_REMOTE\n' >> "$ACTION_LOG"; }
flatpak() { printf 'FLATPAK %s\n' "$*" >> "$ACTION_LOG"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_pdfcraft'
} > "$tmp/harness.sh"
bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_pdfcraft failed under stubs'

grep -Fq 'ENSURE_FLATPAK' "$tmp/actions.log" || fail 'pdfcraft must ensure Flatpak/Flathub'
grep -Fq 'ENSURE_ARTCRAFT_REMOTE' "$tmp/actions.log" || fail 'pdfcraft must add the verified ArtCraft remote'
grep -Fq 'FLATPAK install -y --noninteractive artcraft-oci ai.storyteller.pdfcraft' "$tmp/actions.log" ||
    fail 'pdfcraft must install the standalone PdfCraft app'
grep -Fq 'WARN ' "$tmp/actions.log" || fail 'pdfcraft must warn about alpha status'
grep -Fq 'ONLYOFFICE' "$tmp/actions.log" || fail 'pdfcraft should point to ONLYOFFICE for heavy editing'

echo 'PASS: pdfcraft is an opt-in single-app signed-Flatpak section'
