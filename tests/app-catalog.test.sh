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

# Apps confirmed in scope must be installed and documented in their sections.
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub io.ente.photos'
assert_contains "$SCRIPT" 'Heronite'
assert_contains "$SCRIPT" 'section_heronite() {'
steam_body=$(awk -v start="section_steam() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
if grep -Fq 'Heronite' <<<"$steam_body"; then
    fail 'Heronite must be its own section, not bundled with Steam'
fi
heronite_body=$(awk -v start="section_heronite() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'install_latest_heronite_rpm' <<<"$heronite_body" ||
    fail 'section_heronite must call the readable installer helper'
if grep -Fq 'bash -c' <<<"$heronite_body"; then
    fail 'section_heronite must not use the old bash -c one-liner'
fi
assert_contains "$SCRIPT" 'install_latest_heronite_rpm() {'
heronite_helper=$(awk -v start="install_latest_heronite_rpm() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
for pin in 'RafaelGoulartB/Heronite/releases/latest' '\.x86_64\.rpm' 'SHA256SUMS' 'sha256sum -c -' 'dnf -y install "$rpm"'; do
    grep -Fq -- "$pin" <<<"$heronite_helper" ||
        fail "Heronite helper is missing: $pin"
done
if ! grep -Eq '^OPTIONAL_SECTIONS=.*heronite' "$SCRIPT"; then
    fail 'heronite must be an optional section'
fi
if grep -Eq '\[gaming\]=|section_gaming\(\)' "$SCRIPT"; then
    fail 'the old bundled gaming section must be split into individual sections'
fi
if grep -Fq 'com.usebottles.bottles' "$SCRIPT"; then
    fail 'Bottles must be replaced by Faugus'
fi
# Faugus and Lutris are intentionally not shipped.
for gone in faugus lutris; do
    if grep -Eq "^section_${gone}\(\) \{|\[${gone}\]=" "$SCRIPT"; then
        fail "$gone section must be removed"
    fi
done
assert_contains "$SCRIPT" '[steam]="Steam + steam-devices (RPM Fusion Steam repo)"'
steam_body=$(awk -v start="section_steam() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
if grep -Eq 'faugus|lutris' <<<"$steam_body"; then
    fail 'steam section must not install removed launchers'
fi
assert_contains "$SCRIPT" '"steam gametweaks heroic aurora heronite fastclient fullsteam nexus anvildroid"'
assert_contains "$SCRIPT" '"steam gametweaks heroic aurora heronite fastclient fullsteam nexus anvildroid"'
assert_contains "$README" '| `heronite`'
for bad in Heronite Bottles Faugus; do
    if sed -n '/^| `steam`/p' "$README" | grep -Fq "$bad"; then
        fail "README steam row must not mention $bad"
    fi
done
for gone in faugus lutris; do
    if grep -Fq "| \`$gone\`" "$README"; then
        fail "README must not list removed $gone"
    fi
done
assert_contains "$SCRIPT" 'Aura'

# Console Wine and the standalone yt-dlp CLI are intentionally not shipped:
# launcher UIs manage their own Wine/Proton runtimes and yt-dlp downloads.
if grep -Eq '^section_(wine|ytdlp)\(\) \{|\[(wine|ytdlp)\]=' "$SCRIPT"; then
    fail 'console wine and standalone yt-dlp sections must be removed'
fi
if grep -Fq 'Wine + winetricks **CLI**' "$README" || grep -Fq '| `ytdlp`' "$README"; then
    fail 'README must not document removed console wine or yt-dlp CLI sections'
fi
assert_contains "$SCRIPT" 'section_photos() {'
assert_contains "$SCRIPT" '"vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft resolve drift audacity blender drawio upscayl photos"'
assert_contains "$SCRIPT" '"flatpak flatseal warehouse gearlever extension-manager appearance mycomputer mousam gsconnect aura disk-usage gnome-tweaks archives fonts fastfetch tldr wl-clipboard mission-center"'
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

# Aurora is a BETA opt-in: the user accepts latest-release risk, but the API
# digest still verifies the downloaded RPM.
assert_contains "$SCRIPT" '"steam gametweaks heroic aurora heronite fastclient fullsteam nexus anvildroid"'
assert_contains "$SCRIPT" 'section_aurora() {'
assert_contains "$SCRIPT" '[aurora]="Aurora game launcher — BETA (latest release), not for daily use"'
assert_contains "$SCRIPT" 'install_latest_github_rpm "mollie2999/Aurora" "-1.x86_64.rpm" "aurora.rpm"'
assert_contains "$README" '| `aurora`'
assert_contains "$README" 'BETA — release candidate, not for daily use'
assert_contains "$README" 'latest GitHub release with SHA-256 verification'
if grep -Eq '^DEFAULT_SECTIONS=.*aurora' "$SCRIPT"; then
    fail 'aurora is a beta and must not be a default section'
fi

if grep -Fq 'Safe Disk Cleaner' "$SCRIPT" "$README"; then
    fail 'Safe Disk Cleaner is still out of scope'
fi

# Reading: PDF + EPUB in Foliate, RSS in NewsFlash, natural narration with an
# offline fallback.
assert_contains "$SCRIPT" '[foliate]="Foliate PDF/e-book reader + natural narration (native)"'
assert_contains "$SCRIPT" '[newsflash]="NewsFlash — RSS feed reader (Flathub)"'
assert_contains "$SCRIPT" 'dnf -y install foliate speech-dispatcher speech-dispatcher-espeak-ng mpv python3'
assert_contains "$SCRIPT" 'step "Online neural voice for Foliate (edge-tts)" install_edge_tts'
assert_contains "$SCRIPT" 'AddVoice "es" "FEMALE1" "es-MX-DaliaNeural"'
assert_contains "$SCRIPT" 'BeginClient "*foliate*"'
assert_contains "$SCRIPT" 'systemctl --user enable --now speech-dispatcher.socket'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub io.gitlab.news_flash.NewsFlash'
assert_contains "$README" 'NewsFlash'
assert_contains "$README" 'PDF/EPUB'

# Mousam: verified Flathub weather app.
assert_contains "$SCRIPT" 'section_mousam() {'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub io.github.amit9838.mousam'
assert_contains "$README" 'io.github.amit9838.mousam'

# GSConnect: opt-in GNOME phone integration from Fedora's own signed repos.
assert_contains "$SCRIPT" 'section_gsconnect() {'
assert_contains "$SCRIPT" 'dnf -y install gnome-shell-extension-gsconnect nautilus-gsconnect'
assert_contains "$SCRIPT" 'gsconnect@andyholmes.github.io'
if grep -Eq '^DEFAULT_SECTIONS=.*gsconnect' "$SCRIPT"; then
    fail 'gsconnect must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*gsconnect' "$SCRIPT"; then
    fail 'gsconnect must be an optional section'
fi
assert_contains "$README" '| `gsconnect`'
assert_contains "$README" 'GSConnect'

# Morrow replaces Obsidian as the notes/PKM app; self-updating AppImage with
# SHA-256. It is opt-in: it inherits Obsidian's role, not its old default slot.
assert_contains "$SCRIPT" 'DEFAULT_SECTIONS=(base codecs nvidia flatpak snapper virt)'
if grep -Eq '^DEFAULT_SECTIONS=.*morrow' "$SCRIPT"; then
    fail 'morrow must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*morrow' "$SCRIPT"; then
    fail 'morrow must be an optional section'
fi
assert_contains "$SCRIPT" 'section_morrow() {'
# Its Tauri updater renames <name>.AppImage.update over the running file, so a
# root-owned /opt copy would fail to update itself.
assert_contains "$SCRIPT" 'install_latest_github_appimage_user "Aarav2709/Morrow" "_amd64.AppImage"'
assert_contains "$SCRIPT" '"$REAL_HOME/AppImages/Morrow.AppImage"'
assert_contains "$SCRIPT" '"$REAL_HOME/.local/bin/morrow"'
assert_not_contains "$SCRIPT" '/opt/morrow'
assert_contains "$SCRIPT" 'Morrow updates itself from its AppImage'
assert_contains "$SCRIPT" 'local-first notes/PKM workspace'
if awk '/^### Default sections/{p=1} /^### Optional sections/{p=0} p && /\| `morrow`/ {found=1} END {exit !found}' "$README"; then
    fail 'README must not list morrow among the default sections'
fi
if ! awk '/^### Optional sections/{p=1} p && /\| `morrow`/ {found=1} END {exit !found}' "$README"; then
    fail 'README must list morrow among the optional sections'
fi
if grep -Eq 'md\.obsidian\.Obsidian|\[obsidian\]|\| `obsidian`' "$SCRIPT" "$README"; then
    fail 'Obsidian must be replaced, not installed alongside Morrow'
fi

# limusic: self-updating AppImage installed into the user's writable app folder.
assert_contains "$SCRIPT" 'section_limusic() {'
assert_contains "$SCRIPT" 'install_latest_github_appimage_user "SimoHypers/limusic" "_amd64.AppImage"'
assert_contains "$SCRIPT" '"$REAL_HOME/AppImages/limusic.AppImage"'
assert_contains "$SCRIPT" 'limusic updates itself from its AppImage; update-all does not refresh it.'
limusic_body=$(awk -v start="section_limusic() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'dnf -y install fuse fuse-libs' <<<"$limusic_body" ||
    fail 'limusic section must install FUSE 2 for AppImages'
grep -Fq -- '--appimage-extract' <<<"$limusic_body" ||
    fail 'limusic section must take desktop assets from the verified AppImage'
if grep -Eq 'install_latest_github_rpm|rpmfusion-free-release|^[[:space:]]*step .*mpv-libs' <<<"$limusic_body"; then
    fail 'limusic AppImage must not install the RPM or enable RPM Fusion'
fi
assert_contains "$README" 'self-updating AppImage'
assert_contains "$README" 'limusic.AppImage'

# Spotify is gone; limusic is the catalog's music app.
assert_not_contains "$SCRIPT" 'section_music() {'
assert_not_contains "$SCRIPT" 'com.spotify.Client'
assert_not_contains "$SCRIPT" '[music]="Spotify"'
assert_not_contains "$SCRIPT" 'communication music reading'
assert_not_contains "$README" 'Spotify'
assert_not_contains "$README" '| `music`'
assert_contains "$SCRIPT" '[limusic]="limusic — music player (latest self-updating AppImage)"'
assert_contains "$README" '| `limusic`'

# FastClient: the RPM build cannot self-update, so install the user-owned
# AppImage from the official latest-release path instead. Warn about an old
# RPM, but do not remove it automatically.
assert_contains "$SCRIPT" 'section_fastclient() {'
assert_contains "$SCRIPT" 'install_fastclient_appimage_user "$target"'
assert_contains "$SCRIPT" 'https://files.fastclient.net/releases/latest/linux-x86_64/FastClient.AppImage'
assert_contains "$SCRIPT" 'cannot self-update. Remove it to avoid duplicates: dnf remove fast-client'
assert_not_contains "$SCRIPT" 'dnf -y remove fast-client'
assert_contains "$SCRIPT" 'updates itself from its AppImage'
assert_not_contains "$SCRIPT" 'linux-x86_64/FastClient.rpm'
assert_contains "$README" 'FastClient'

# Full Steam Ahead: verified Flathub launcher, opt-in Gaming section.
assert_contains "$SCRIPT" 'section_fullsteam() {'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub dev.creeperkatze.full-steam-ahead'
assert_contains "$README" 'dev.creeperkatze.full-steam-ahead'

# Open Video Downloader (youtube-dl-gui): latest official RPM with API digest.
assert_contains "$SCRIPT" '"vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft resolve drift audacity blender drawio upscayl photos"'
assert_contains "$SCRIPT" 'section_ytdlgui() {'
assert_contains "$SCRIPT" 'install_latest_github_rpm "jely2002/youtube-dl-gui" "-1.x86_64.rpm" "open-video-downloader.rpm"'
assert_contains "$README" 'Open Video Downloader'
assert_contains "$README" 'ytdlgui'

# FilmCraft replaces Kdenlive as the MCP-capable video editor (latest RPM).
assert_contains "$SCRIPT" 'section_filmcraft() {'
assert_contains "$SCRIPT" 'install_latest_github_rpm "storytold/filmcraft" "-linux-x86_64.rpm" "filmcraft.rpm"'
assert_contains "$README" '| `filmcraft`'
if grep -Fq 'kdenlive' "$SCRIPT" "$README"; then
    fail 'Kdenlive must be fully replaced by FilmCraft'
fi

# DaVinci Resolve is an opt-in section that installs the user's official
# Linux archive (Blackmagic gates the free download behind an account).
assert_contains "$SCRIPT" 'section_resolve() {'
assert_contains "$SCRIPT" '[resolve]="DaVinci Resolve — pro video editor (official Linux zip in ~/Downloads)"'
assert_contains "$SCRIPT" 'find_resolve_installer() {'
assert_contains "$SCRIPT" 'SKIP_PACKAGE_CHECK=1'
assert_contains "$SCRIPT" 'libxcrypt-compat apr apr-util mesa-libGLU'
assert_contains "$README" '| `resolve`'
assert_contains "$README" 'RESOLVE_INSTALLER=/path/to/file.zip'

# Nexus Launcher: Microsoft Store / Xbox games as a latest-release AppImage.
# It is opt-in, lives in the user's own folder so it can update itself, and
# takes its menu entry and icon from the same verified archive.
assert_contains "$SCRIPT" 'section_nexus() {'
assert_contains "$SCRIPT" 'install_latest_github_appimage_user "domsvoboda/nexus-launcher" "-x86_64.AppImage"'
assert_contains "$SCRIPT" '"$REAL_HOME/.local/opt/xodus-nexus/Nexus-Launcher.AppImage"'
assert_contains "$SCRIPT" '[nexus]="Nexus Launcher — Microsoft Store / Xbox games (latest AppImage)"'
if grep -Eq '^DEFAULT_SECTIONS=.*nexus' "$SCRIPT"; then
    fail 'nexus must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*nexus' "$SCRIPT"; then
    fail 'nexus must be an optional section'
fi
assert_contains "$README" 'Microsoft Store'
assert_contains "$README" 'Nexus Launcher'
assert_contains "$README" '| `nexus`'
nexus_body=$(awk -v start="section_nexus() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'dnf -y install fuse fuse-libs webkit2gtk4.1 gtk3 nss libXtst alsa-lib desktop-file-utils' <<<"$nexus_body" ||
    fail 'nexus section must install the AppImage and Electron runtime prerequisites'
grep -Fq 'Nexus updates itself from Settings; update-all does not refresh it.' <<<"$nexus_body" ||
    fail 'nexus section must state how it gets updates'

# OpenMouse Desktop: native configurator for Logitech/Razer/ODM mice. It is
# opt-in and does not depend on Chromium/WebHID or the OpenMouse Bridge.
assert_contains "$SCRIPT" 'section_openmouse() {'
assert_contains "$SCRIPT" 'install_latest_github_tarball_user "OpenMouse-Project/Desktop"'
assert_contains "$SCRIPT" '"openmouse-desktop-linux-x86_64.tar.gz"'
assert_contains "$SCRIPT" '[openmouse]="OpenMouse Desktop — native DPI/polling/buttons/LEDs for 100+ mice"'
if grep -Eq '^DEFAULT_SECTIONS=.*openmouse' "$SCRIPT"; then
    fail 'openmouse must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*openmouse' "$SCRIPT"; then
    fail 'openmouse must be an optional section'
fi
assert_contains "$README" '| `openmouse`'
assert_contains "$README" 'OpenMouse Desktop'

# Quoth: offline private voice dictation from the signed upstream Flatpak ref.
if grep -Eq '^DEFAULT_SECTIONS=.*quoth' "$SCRIPT"; then
    fail 'quoth must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*quoth' "$SCRIPT"; then
    fail 'quoth must be an optional section'
fi
assert_contains "$SCRIPT" 'section_quoth() {'
assert_contains "$SCRIPT" '[quoth]="Quoth — offline private voice dictation (signed Flatpak, Wayland x86_64)"'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive https://packages.quoth.dev/quoth.flatpakref'
assert_contains "$README" '| `quoth`'
assert_contains "$README" 'X11 is not supported'
if ! awk '/^### Optional sections/{p=1} p && /\| `quoth`/ && /Wayland/ {found=1} END {exit !found}' "$README"; then
    fail 'README quoth row must state the Wayland requirement'
fi
quoth_body=$(awk -v start="section_quoth() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'ensure_flatpak' <<<"$quoth_body" ||
    fail 'quoth section must reuse ensure_flatpak'
if grep -Fq 'update-all does not refresh this app' <<<"$quoth_body"; then
    fail 'quoth is a Flatpak and must update through update-all, not the GitHub notice'
fi

# Brave Origin uses Brave's official Fedora RPM repository for auto-updates.
assert_contains "$SCRIPT" 'section_browser() {'
assert_contains "$SCRIPT" '[browser]="Brave Origin — minimalist privacy browser (official Brave RPM repo)"'
assert_contains "$SCRIPT" 'step "Brave repo tooling (dnf-plugins-core)" dnf -y install dnf-plugins-core'
assert_contains "$SCRIPT" '--from-repofile=https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo'
assert_contains "$SCRIPT" 'step "Brave Origin (official RPM repo)" dnf -y install brave-origin'
assert_contains "$README" 'Brave Origin'
assert_not_contains "$SCRIPT" 'com.brave.Browser'

# One resolver serves install and refresh: latest asset URL plus API digest.
assert_contains "$SCRIPT" 'latest_github_asset() {'
assert_contains "$SCRIPT" 'https://api.github.com/repos/${repo}/releases/latest'
assert_contains "$SCRIPT" '"browser_download_url"'
assert_contains "$SCRIPT" '"digest":[[:space:]]*"sha256:'
if grep -Eq 'limusic-1\.4\.1|Open\.Video\.Downloader-3\.2\.1|Morrow_2\.3\.0|aurora-1\.0\.0-rc4|cc57850b|55659218|4bbbe5d5|1ea6d770' "$SCRIPT" "$README"; then
    fail 'GitHub-backed assets must follow latest, not a hardcoded version or digest'
fi

# Communication apps are independent sections (no bundled "communication" pack).
assert_contains "$SCRIPT" 'section_discord() {'
assert_contains "$SCRIPT" 'section_telegram() {'
assert_contains "$SCRIPT" 'section_whatsapp() {'
assert_contains "$SCRIPT" 'section_slack() {'
assert_not_contains "$SCRIPT" 'section_communication() {'
assert_not_contains "$SCRIPT" '[communication]='

# Discord: official RPM bootstrapper (self-updating); Vesktop is gone.
assert_contains "$SCRIPT" 'https://discord.com/api/download?platform=linux&format=rpm'
assert_contains "$SCRIPT" '[discord]="Discord (official RPM, self-updating)"'
assert_contains "$README" '| `discord`'
assert_contains "$README" 'Discord updates itself'
if grep -Eqi 'vesktop|vencord|com\.rtosta\.zapzap' "$SCRIPT" "$README"; then
    fail 'Vesktop/ZapZap must be fully removed from the installer and README'
fi

# Telegram: Flathub, standalone section.
assert_contains "$SCRIPT" '[telegram]="Telegram (Flathub)"'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub org.telegram.desktop'
assert_contains "$README" '| `telegram`'

# WhatsApp (ZapFast): signed Plenty repo, standalone section.
assert_contains "$SCRIPT" 'ensure_plenty_repo() {'
assert_contains "$SCRIPT" 'https://pkgs.plenty.is/rpm/plenty.asc'
assert_contains "$SCRIPT" 'B0B95BF2B3E883399AD408210F7B5D50F63E25E8'
assert_contains "$SCRIPT" 'dnf -y install zapfast'
assert_contains "$SCRIPT" '[whatsapp]="ZapFast — native WhatsApp companion client (signed repo)"'
assert_contains "$README" '| `whatsapp`'

# Slack: Flathub (official build, no vendor RPM repo), standalone section.
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub com.slack.Slack'
assert_contains "$SCRIPT" '[slack]="Slack — team chat (Flathub)"'
assert_contains "$README" '| `slack`'

# The help table must not have a blank row for upscayl.
assert_contains "$SCRIPT" '[upscayl]="Upscayl'

# The header overview must describe the same latest-release behavior as the code.
header=$(sed -n '1,70p' "$SCRIPT")
if grep -Eqi 'pinned v?[0-9]' <<<"$header"; then
    fail 'header overview must not advertise pinned GitHub asset versions'
fi
assert_contains "$SCRIPT" '#            existing Obsidian Markdown vaults; self-updating AppImage in the'
assert_contains "$SCRIPT" '#   aurora      Aurora game launcher — BETA, latest release Fedora RPM.'
assert_contains "$SCRIPT" '#   limusic     limusic audio player — self-updating latest-release AppImage.'
assert_contains "$SCRIPT" '#   ytdlgui     Open Video Downloader (youtube-dl-gui) — GUI for yt-dlp, latest'

# Every GitHub-backed section states how it gets updates. update-all deliberately
# does not refresh these assets, so the notice points to the project release page.
assert_contains "$SCRIPT" 'UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."'
assert_contains "$SCRIPT" '# A file-based RPM install does not leave dnf managing future updates.'
for name in ytdlgui aurora anvildroid heronite; do
    body=$(awk -v start="section_${name}() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
    [[ -n "$body" ]] || fail "could not extract section_${name}"
    grep -Fq 'ok "$UPDATE_NOTICE"' <<<"$body" ||
        fail "section_${name} must print the update notice"
done

# Codec/creative/overlay additions in the same catalog pass.
assert_contains "$SCRIPT" 'dnf -y install pipewire-codec-aptx'
assert_contains "$SCRIPT" 'rpmfusion-free-release-${FEDORA_VER}.noarch.rpm'
assert_contains "$SCRIPT" 'section_vlc() {'
assert_contains "$SCRIPT" 'step "VLC media player" dnf -y install vlc'
assert_contains "$SCRIPT" '[vlc]="VLC — media player (RPM Fusion)"' 
assert_contains "$SCRIPT" '[ytdlgui]="Open Video Downloader — GUI for yt-dlp (latest official RPM)"' 
assert_contains "$SCRIPT" '[aptx]="aptX Bluetooth codec (PipeWire, RPM Fusion)"'
assert_contains "$README" 'aptX'
assert_contains "$SCRIPT" 'mangohud.i686'
assert_contains "$SCRIPT" 'flatpak install -y --noninteractive flathub org.kde.krita'
assert_contains "$SCRIPT" '[gimp]="GIMP — raster image editor (Flathub)"'
assert_contains "$SCRIPT" '[krita]="Krita — digital painting/animation (Flathub)"'
assert_contains "$README" '**Krita**'

# Morrow is a self-updating AppImage: it must not send the user back to the
# release page, and it must be installed where that update can write.
morrow_body=$(awk -v start="section_morrow() {" '$0 == start { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
grep -Fq 'Morrow updates itself from its AppImage' <<<"$morrow_body" ||
    fail 'morrow must say that it updates itself'
if grep -Fq 'UPDATE_NOTICE' <<<"$morrow_body"; then
    fail 'morrow must not print the manual-reinstall notice'
fi

echo 'PASS: requested applications are represented in installer and catalog'
