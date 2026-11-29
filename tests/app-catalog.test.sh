#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# Apps confirmed in scope must be installed and documented in their sections.
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub io.ente.photos'
assert_contains "$SCRIPT" 'Heronite'
assert_contains "$SCRIPT" 'Aura'
assert_contains "$SCRIPT" 'section_photos() {'
assert_contains "$SCRIPT" 'photos onlyoffice mycomputer upscayl aurora mousam fastclient fullsteam limusic'
assert_contains "$README" 'Heronite'
assert_contains "$README" 'Aura'
assert_contains "$README" 'Ente Photos'

# Collabora is out of scope; ONLYOFFICE is the single extra office suite.
if grep -Eqi 'collabora office|com\.collaboraoffice' "$SCRIPT" "$README"; then
    fail 'Collabora Office must be fully removed'
fi
assert_contains "$SCRIPT" '[onlyoffice]="ONLYOFFICE — OOXML-native suite (Flathub)"'
assert_contains "$README" 'ONLYOFFICE'

# Upscayl is its own opt-in section, installed from Flathub.
assert_contains "$SCRIPT" 'section_upscayl() {'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub org.upscayl.Upscayl'
assert_contains "$README" 'Upscayl'

# Aurora is a pinned BETA opt-in: it must not appear in the default set, and
# its Fedora RPM is installed only after verifying the release asset digest.
assert_contains "$SCRIPT" 'mycomputer upscayl aurora'
assert_contains "$SCRIPT" 'section_aurora() {'
assert_contains "$SCRIPT" '[aurora]="Aurora game launcher — BETA (pinned 1.0.0-rc4), not for daily use"'
assert_contains "$SCRIPT" 'aurora-1.0.0-rc4-1.x86_64.rpm'
assert_contains "$SCRIPT" '1ea6d770947935ce1dcf74480144561bdcaba10fa036a8b89cfe5917e8a75890'
assert_contains "$README" '| `aurora`'
assert_contains "$README" 'BETA — release candidate, not for daily use'
if grep -Eq '^DEFAULT_SECTIONS=.*aurora' "$SCRIPT"; then
    fail 'aurora is a beta and must not be a default section'
fi

if grep -Fq 'Safe Disk Cleaner' "$SCRIPT" "$README"; then
    fail 'Safe Disk Cleaner is still out of scope'
fi

# Mousam: verified Flathub weather app.
assert_contains "$SCRIPT" 'section_mousam() {'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub io.github.amit9838.mousam'
assert_contains "$README" 'io.github.amit9838.mousam'

# Morrow replaces Obsidian as the notes/PKM app; pinned AppImage with SHA-256.
assert_contains "$SCRIPT" 'DEFAULT_SECTIONS=(base codecs nvidia flatpak snapper media virt qol morrow)'
assert_contains "$SCRIPT" 'section_morrow() {'
assert_contains "$SCRIPT" 'Morrow_2.3.0_amd64.AppImage'
assert_contains "$SCRIPT" '4bbbe5d5eb2835ee377f8d92547a22538f5aa564e5424488387b49f1cec14468'
assert_contains "$SCRIPT" '/usr/local/bin/morrow'
assert_contains "$SCRIPT" 'local-first notes/PKM workspace'
assert_contains "$README" 'Morrow'
if grep -Eq 'md\.obsidian\.Obsidian|\[obsidian\]|\| `obsidian`' "$SCRIPT" "$README"; then
    fail 'Obsidian must be replaced, not installed alongside Morrow'
fi

# limusic: pinned official RPM with SHA-256 verification.
assert_contains "$SCRIPT" 'section_limusic() {'
assert_contains "$SCRIPT" 'limusic-1.4.1-1.x86_64.rpm'
assert_contains "$SCRIPT" 'cc57850bea256b00a06b7845b28f706d897a47fd0ed3f96c2ac585ff8923a8f4'
assert_contains "$README" 'limusic'

# FastClient: official Linux RPM; upstream publishes no digest.
assert_contains "$SCRIPT" 'section_fastclient() {'
assert_contains "$SCRIPT" 'linux-x86_64/FastClient.rpm'
assert_contains "$SCRIPT" 'upstream publishes no checksum'
assert_contains "$README" 'FastClient'

# Full Steam Ahead: verified Flathub launcher, opt-in Gaming section.
assert_contains "$SCRIPT" 'section_fullsteam() {'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub dev.creeperkatze.full-steam-ahead'
assert_contains "$README" 'dev.creeperkatze.full-steam-ahead'

# Open Video Downloader (youtube-dl-gui): pinned official Fedora RPM, SHA-256 verified.
assert_contains "$SCRIPT" 'mousam fastclient fullsteam limusic ytdlgui'
assert_contains "$SCRIPT" 'section_ytdlgui() {'
assert_contains "$SCRIPT" 'Open.Video.Downloader-3.2.1-1.x86_64.rpm'
assert_contains "$SCRIPT" '556592184c6b6ed03869c3296be06b7dfbe025311aea56afd7e159a1e0a759d2'
assert_contains "$README" 'Open Video Downloader'
assert_contains "$README" 'ytdlgui'

# Communication uses the official Discord RPM bootstrapper; Vesktop is gone.
assert_contains "$SCRIPT" 'https://discord.com/api/download?platform=linux&format=rpm'
assert_contains "$SCRIPT" '[communication]="Discord (official RPM), Telegram, ZapZap (WhatsApp)"'
assert_contains "$README" '| `communication` | **Discord**'
assert_contains "$README" 'Discord updates itself'
if grep -Eqi 'vesktop|vencord' "$SCRIPT" "$README"; then
    fail 'Vesktop must be fully removed from the installer and README'
fi

# The help table must not have a blank row for upscayl.
assert_contains "$SCRIPT" '[upscayl]="Upscayl'

echo 'PASS: requested applications are represented in installer and catalog'
