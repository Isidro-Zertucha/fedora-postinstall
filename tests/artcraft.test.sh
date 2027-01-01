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

# ArtCraft Launcher is opt-in Media & creativity. It is not on Flathub; use
# ArtCraft's official signed OCI Flatpak remote and verify the pinned key
# fingerprint before writing the remote. Only the Launcher is installed — not
# the 18-app suite.
assert_contains "$SCRIPT" 'section_artcraft() {'
assert_contains "$SCRIPT" 'ensure_artcraft_flatpak_remote() {'
assert_contains "$SCRIPT" 'expected="2B76741B414AAD6CD33E631213A005C0B9D7C3ED"'
assert_contains "$SCRIPT" 'https://getartcraft.com/artcraft-oci.flatpakrepo'
assert_contains "$SCRIPT" 'gpg --show-keys --with-colons'
assert_contains "$SCRIPT" 'base64 -d'
assert_contains "$SCRIPT" 'flatpak remote-add --if-not-exists artcraft-oci'
assert_contains "$SCRIPT" '[artcraft]="ArtCraft Launcher — install/update Craft App Suite apps on demand (signed Flatpak remote)"'
assert_contains "$SCRIPT" '"vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft hyperframes drift audacity blender drawio upscayl photos opencodesign artcraft neutron"'
if ! grep -Eq '^OPTIONAL_SECTIONS=.*[[:space:]]artcraft([[:space:]]|\)|$)' "$SCRIPT"; then
    fail 'artcraft must be an optional section'
fi
if grep -Eq '^DEFAULT_SECTIONS=.*artcraft' "$SCRIPT"; then
    fail 'artcraft must not be a default section'
fi
assert_contains "$SCRIPT" '[artcraft]="installs only the ArtCraft Launcher'
assert_contains "$README" '| `artcraft`'
assert_contains "$README" 'ArtCraft Launcher'
assert_contains "$README" 'not the 18-app Craft App Suite'
assert_contains "$README" 'artcraft-oci.flatpakrepo'

section=$(awk -v start="section_artcraft() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$section" ]] || fail 'could not extract section_artcraft'
assert_contains <(printf '%s\n' "$section") 'flatpak install -y --noninteractive artcraft-oci ai.storyteller.artcraft-launcher'
for app in anicraft cadcraft craft-anything deckcraft designcraft effectcraft \
           figcraft filmcraft gridcraft lightcraft materialcraft pdfcraft \
           photocraft soundcraft stencilcraft texturecraft vectorcraft wordcraft; do
    assert_not_contains <(printf '%s\n' "$section") "ai.storyteller.$app"
done
assert_not_contains <(printf '%s\n' "$section") 'flathub artcraft-oci'
# It must not auto-remove anything, and FilmCraft overlap handling stays manual.
assert_not_contains <(printf '%s\n' "$section") 'flatpak uninstall'
assert_not_contains <(printf '%s\n' "$section") 'sudo dnf remove'

# FilmCraft already has its own native RPM section. Both paths keep whichever
# channel is present and warn with the manual removal command instead of
# deleting the other copy automatically.
filmcraft_section=$(awk -v start="section_filmcraft() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$filmcraft_section" ]] || fail 'could not extract section_filmcraft'
assert_contains <(printf '%s\n' "$filmcraft_section") 'flatpak uninstall ai.storyteller.filmcraft'
if grep -Eq '^[[:space:]]*(sudo[[:space:]]+)?flatpak[[:space:]]+uninstall' <<<"$filmcraft_section"; then
    fail 'section_filmcraft must not uninstall the Flatpak automatically'
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^ensure_artcraft_flatpak_remote\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' \
    "$SCRIPT" > "$tmp/remote.sh"
printf '%s\n' "$section" > "$tmp/section.sh"
printf '%s\n' "$filmcraft_section" > "$tmp/filmcraft.sh"
for f in remote section filmcraft; do
    [[ -s "$tmp/$f.sh" ]] || fail "could not extract $f"
done

export ACTION_LOG="$tmp/actions.log"
export OUT_LOG="$tmp/out.log"
: > "$ACTION_LOG"
: > "$OUT_LOG"
{
    printf '%s\n' '#!/usr/bin/env bash' 'set -u'
    cat <<'STUBS'
err()  { printf 'ERR %s\n' "$*" >> "$OUT_LOG"; }
warn() { printf 'WARN %s\n' "$*" >> "$OUT_LOG"; }
ok()   { printf 'OK %s\n' "$*" >> "$OUT_LOG"; }
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
header() { printf 'HEADER %s\n' "$*" >> "$OUT_LOG"; }
step() {
    local desc="$1"; shift
    printf 'STEP %s\n' "$desc" >> "$ACTION_LOG"
    "$@" >> "$ACTION_LOG" 2>&1
}
curl() {
    local out=''
    while (( $# )); do
        case "$1" in
            -o) out="$2"; shift 2 ;;
            *) shift ;;
        esac
    done
    [[ -n "$out" ]] || return 1
    [[ "${CURL_FAIL:-0}" == 1 ]] && return 1
    printf '[Flatpak Repo]\nUrl=oci+https://getartcraft.com\n' > "$out"
    [[ "${NO_KEY:-0}" == 1 ]] || printf 'GPGKey=ZmFrZQ==\n' >> "$out"
}
base64() { cat >/dev/null; }
gpg() { printf 'fpr:::::::::%s:\n' "${FAKE_FPR:-2B76741B414AAD6CD33E631213A005C0B9D7C3ED}"; }
flatpak() {
    printf 'FLATPAK %s\n' "$*" >> "$ACTION_LOG"
    if [[ "${1:-}" == remotes && -n "${FAKE_EXISTING_URL:-}" ]]; then
        printf 'artcraft-oci\t%s\n' "$FAKE_EXISTING_URL"
    fi
    return 0
}
ensure_flatpak() { printf 'ENSURE_FLATPAK\n' >> "$ACTION_LOG"; }
ensure_artcraft_flatpak_remote() { printf 'ENSURE_ARTCRAFT_REMOTE\n' >> "$ACTION_LOG"; }
install_latest_github_rpm() { printf 'RPM %s\n' "$*" >> "$ACTION_LOG"; }
rpm() { [[ "${FAKE_NATIVE_FILMCRAFT:-0}" == 1 ]]; }
STUBS
    cat "$tmp/remote.sh" "$tmp/section.sh" "$tmp/filmcraft.sh"
} > "$tmp/functions.sh"

# The remote helper accepts the pinned key and writes the remote.
: > "$ACTION_LOG"; : > "$OUT_LOG"
(
    source "$tmp/functions.sh"
    ensure_artcraft_flatpak_remote
) || fail 'ensure_artcraft_flatpak_remote rejected the pinned key'
grep -Fq 'FLATPAK remote-add --if-not-exists artcraft-oci' "$ACTION_LOG" ||
    fail 'remote helper did not add artcraft-oci'
if grep -Fq 'ERR ' "$OUT_LOG"; then
    fail "remote helper reported an error: $(cat "$OUT_LOG")"
fi

# A different signing key must stop before remote-add.
: > "$ACTION_LOG"; : > "$OUT_LOG"
if ( source "$tmp/functions.sh"; FAKE_FPR=0000000000000000000000000000000000000000 ensure_artcraft_flatpak_remote ) >/dev/null 2>&1; then
    fail 'remote helper accepted a mismatched signing key'
fi
grep -Fq 'fingerprint mismatch' "$OUT_LOG" || fail 'missing fingerprint mismatch error'
if grep -Fq 'FLATPAK remote-add' "$ACTION_LOG"; then
    fail 'remote helper wrote a remote after a key mismatch'
fi

# Missing key or descriptor, and an existing remote with a different URL, fail.
: > "$ACTION_LOG"; : > "$OUT_LOG"
if ( source "$tmp/functions.sh"; NO_KEY=1 ensure_artcraft_flatpak_remote ) >/dev/null 2>&1; then
    fail 'remote helper accepted a descriptor without GPGKey'
fi
if ( source "$tmp/functions.sh"; CURL_FAIL=1 ensure_artcraft_flatpak_remote ) >/dev/null 2>&1; then
    fail 'remote helper ignored a failed descriptor download'
fi
: > "$ACTION_LOG"; : > "$OUT_LOG"
if ( source "$tmp/functions.sh"; FAKE_EXISTING_URL=oci+https://evil.example ensure_artcraft_flatpak_remote ) >/dev/null 2>&1; then
    fail 'remote helper accepted a remote with a different URL'
fi
if grep -Fq 'FLATPAK remote-add' "$ACTION_LOG"; then
    fail 'remote helper wrote a remote with a conflicting URL'
fi

# Section body: fresh machine installs only the Launcher from artcraft-oci.
run_section() {
    : > "$ACTION_LOG"; : > "$OUT_LOG"
    FAKE_NATIVE_FILMCRAFT="${1:-0}" bash -c '
        source "$1"
        ensure_artcraft_flatpak_remote() {
            printf "ENSURE_ARTCRAFT_REMOTE\n" >> "$ACTION_LOG"
        }
        section_artcraft
    ' _ "$tmp/functions.sh" >/dev/null 2>&1 ||
        fail "section_artcraft failed (native=$1)"
}
run_section 0
assert_contains "$ACTION_LOG" 'ENSURE_FLATPAK'
assert_contains "$ACTION_LOG" 'ENSURE_ARTCRAFT_REMOTE'
assert_contains "$OUT_LOG" 'WARN ArtCraft Launcher is not on Flathub'
install_line=$(grep '^FLATPAK install ' "$ACTION_LOG" | head -n1)
[[ -n "$install_line" ]] || fail 'section_artcraft did not invoke flatpak install'
grep -Fq 'FLATPAK install -y --noninteractive artcraft-oci ai.storyteller.artcraft-launcher' <<<"$install_line" ||
    fail 'section_artcraft must install only the Launcher from artcraft-oci'
if grep -Eq 'ai\.storyteller\.(anicraft|cadcraft|craft-anything|deckcraft|designcraft|effectcraft|figcraft|filmcraft|gridcraft|lightcraft|materialcraft|pdfcraft|photocraft|soundcraft|stencilcraft|texturecraft|vectorcraft|wordcraft)' <<<"$install_line"; then
    fail 'section_artcraft must not install the 18-app suite'
fi
if grep -Fq 'ERR ' "$OUT_LOG"; then
    fail "section_artcraft reported an error: $(cat "$OUT_LOG")"
fi

# With a native FilmCraft RPM present, the Launcher section still installs
# only the Launcher (it never touches FilmCraft).
run_section 1
install_line=$(grep '^FLATPAK install ' "$ACTION_LOG" | head -n1)
grep -Fq 'artcraft-oci ai.storyteller.artcraft-launcher' <<<"$install_line" ||
    fail 'section_artcraft must install only the Launcher even with native FilmCraft'
if grep -Fq 'ai.storyteller.filmcraft' <<<"$install_line"; then
    fail 'section_artcraft must not install FilmCraft'
fi

# FilmCraft section keeps the existing Flatpak instead of adding the RPM.
: > "$ACTION_LOG"; : > "$OUT_LOG"
if FAKE_FLATPAK_HAS_FILMCRAFT=1 bash -c '
    source "$1"
    flatpak() {
        printf "FLATPAK %s\n" "$*" >> "$ACTION_LOG"
        [[ "${1:-}" == list && "${FAKE_FLATPAK_HAS_FILMCRAFT:-0}" == 1 ]] && printf "ai.storyteller.filmcraft\n"
        return 0
    }
    section_filmcraft
' _ "$tmp/functions.sh" >/dev/null 2>&1; then
    :
else
    fail 'section_filmcraft failed when the Flatpak is present'
fi
grep -Fq 'WARN FilmCraft is already installed from ArtCraft' "$OUT_LOG" ||
    fail 'section_filmcraft did not warn about the existing Flatpak'
assert_contains "$OUT_LOG" 'flatpak uninstall ai.storyteller.filmcraft'
if grep -Fq 'RPM ' "$ACTION_LOG"; then
    fail 'section_filmcraft must not install the RPM over an existing Flatpak'
fi

# Without the Flatpak, FilmCraft still installs its latest verified RPM.
: > "$ACTION_LOG"; : > "$OUT_LOG"
FAKE_FLATPAK_HAS_FILMCRAFT=0 bash -c '
    source "$1"
    flatpak() {
        printf "FLATPAK %s\n" "$*" >> "$ACTION_LOG"
        return 0
    }
    section_filmcraft
' _ "$tmp/functions.sh" >/dev/null 2>&1 || fail 'section_filmcraft failed without the Flatpak'
assert_contains "$ACTION_LOG" 'RPM storytold/filmcraft -linux-x86_64.rpm filmcraft.rpm'

# FilmCraft duplicate and launcher update details are documented for users.
assert_contains "$README" 'FilmCraft also has its own native `filmcraft` section'
assert_contains "$README" 'flatpak update`/`update-all` keep the Launcher current'

echo 'PASS: ArtCraft installs only the Launcher from its verified official Flatpak remote'
