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

# The PDF toolkit is an opt-in Productivity section, never a default.
assert_contains "$SCRIPT" 'section_pdf() {'
assert_contains "$SCRIPT" '[pdf]="PDF toolkit — Okular reader/annotator, PDF Arranger, Xournal++ and OCRmyPDF"'
assert_contains "$SCRIPT" '"discord telegram whatsapp slack quoth foliate pdf newsflash browser localsend freefilesync syncthing alto onlyoffice morrow"'
if grep -Eq '^DEFAULT_SECTIONS=.*pdf' "$SCRIPT"; then
    fail 'pdf must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]pdf([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'pdf must be an optional section'
fi
assert_contains "$README" '| `pdf`'
assert_contains "$README" 'PDFgear is not included because it has no Linux desktop app'
assert_contains "$README" 'Flathub'\''s Adobe Reader is the obsolete 9.5.5 build'

# The section installs the native Fedora packages and leaves the default PDF
# handler alone. PDFgear and Adobe Reader are deliberately not installed.
section=$(awk -v start="section_pdf() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_pdf'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
printf '%s\n' "$section" > "$tmp/section.sh"

for pkg in okular pdfarranger xournalpp ocrmypdf tesseract-langpack-spa poppler-utils qpdf; do
    assert_contains "$tmp/section.sh" "$pkg"
done
for forbidden in 'pdfgear' 'com.adobe.Reader' 'xdg-mime' 'gio mime' 'update-alternatives' 'flatpak install'; do
    assert_not_contains "$tmp/section.sh" "$forbidden"
done

# Behaviour: run the real section body with stubs and check the dnf call.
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
dnf() { printf 'DNF %s\n' "$*" >> "$ACTION_LOG"; }
STUBS
    cat "$tmp/section.sh"
    printf '%s\n' 'section_pdf'
} > "$tmp/harness.sh"
bash "$tmp/harness.sh" >/dev/null 2>&1 || fail 'section_pdf failed under stubs'

grep -Fq 'DNF -y install okular pdfarranger xournalpp ocrmypdf tesseract-langpack-spa poppler-utils qpdf' "$tmp/actions.log" ||
    fail 'section_pdf must install the native Fedora PDF packages'
grep -Fq 'OK ' "$tmp/actions.log" ||
    fail 'section_pdf should report what each tool covers'
grep -Fq 'ONLYOFFICE' "$tmp/actions.log" ||
    fail 'section_pdf should point to ONLYOFFICE for PDF editing'

echo 'PASS: pdf is an opt-in native Fedora PDF toolkit and leaves defaults alone'
