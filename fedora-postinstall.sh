#!/usr/bin/env bash
#
# fedora-postinstall.sh (v3) — Opinionated Fedora Workstation post-install
#
# Default sections (run in order):
#   base     dnf tuning, update, RPM Fusion, firmware (LVFS), boot tweak, update-all
#   codecs   full ffmpeg, GStreamer, per-GPU hardware video acceleration
#   nvidia   proprietary driver + CUDA/NVENC + Secure Boot signing (auto-detected)
#   flatpak  Flathub repository (unfiltered)
#   snapper  Btrfs snapshots per dnf transaction + GRUB rollback submenu + GUI
#   virt     KVM/QEMU + virt-manager
#
# Optional sections (only with --with, or pick them in the interactive picker):
#   The catalog is intentionally granular: applications and tools are individual
#   checkboxes; only drivers, tweaks and coherent packages stay grouped.
#   System: base, codecs, snapper, virt, tailscale, protonvpn, privacy, net-merge, kudu
#   Hardware: nvidia, automount, battery, legion, asus, solaar, piper, openrgb,
#           input-remapper, openmouse, printing
#   Desktop & info: flatpak, flatseal, warehouse, gearlever, extension-manager,
#           appearance, mycomputer, mousam, gsconnect, aura, disk-usage,
#           gnome-tweaks, archives, fonts, fastfetch, tldr, wl-clipboard,
#           mission-center, openxplorer
#   Development: cli-tools, podman, distrobox, nvm, uv, go, rust, fvm, javm,
#           vscode, dbeaver, orca, opencode, claude, codex, cli-anything,
#           agent-skills, agent-pipeline, agent-guardrails, engram, context7,
#           android-sdk, kotlin, deskdive, godot
#   Gaming: steam, gametweaks (gamescope/MangoHud/overlays/proton tools/kernel
#           tweaks), heroic, aurora, heronite, fastclient, fullsteam, nexus,
#           anvildroid, gamypad
#   Media & creativity: vlc, easyeffects, aptx, streaming, ytdlgui, limusic,
#           gimp, inkscape, krita, filmcraft, hyperframes, drift, audacity, blender, drawio,
#           upscayl, photos, opencodesign, artcraft, neutron
#   Productivity: discord, telegram, whatsapp, slack, quoth, foliate, newsflash,
#           browser, localsend, freefilesync, syncthing, alto, onlyoffice, morrow
#   alto        Alto (Celeste successor) — desktop two-way folder sync for
#            Google Drive, OneDrive, Dropbox, Proton Drive, Nextcloud, ownCloud
#            and WebDAV; latest GitHub release RPM, SHA-256 verified
#   morrow      Morrow — local-first notes/PKM workspace replacing Obsidian. Reads
#            existing Obsidian Markdown vaults; self-updating AppImage in the
#            user's app folder, SHA-256 verified
#   aurora      Aurora game launcher — BETA, latest release Fedora RPM.
#               Release candidate, NOT for daily use. Opt-in only.
#   limusic     limusic audio player — self-updating latest-release AppImage.
#   ytdlgui     Open Video Downloader (youtube-dl-gui) — GUI for yt-dlp, latest
#               release official Fedora RPM, SHA-256 verified
#   opencodesign Open CoDesign — local-first AI design workbench; latest GitHub
#               release x86_64 RPM, SHA-256 verified
#   hyperframes HyperFrames — HTML-to-MP4 motion graphics CLI + agent skills
#               (Node.js 22.19+, npm global, full ffmpeg)
#   net-merge   net-merge — load-balance Wi-Fi/Ethernet/tethering at once
#               (signed dnf repo from pkg.net-merge.org)
#   neutron     Neutron/Collider (BETA) — run your licensed Adobe CC apps on Linux
#               (Wayland + GPU; own Adobe subscription)
#   kudu        Kudu — all-in-one system cleaner, disk analyzer and privacy tools
#               (MIT AppImage, self-updating; optional paid Cloud not configured)
#   artcraft    ArtCraft Launcher — install/update Craft App Suite apps on
#               demand from ArtCraft's official signed Flatpak OCI remote
#   godot       Godot Engine — Fedora package, updated with dnf/update-all
#
# Runtime toggles (after gametweaks is installed):
#   sudo ./fedora-postinstall.sh --scx on|off|status|boot-on|boot-off
#   (or the installed shortcut:  scx-toggle on|off|status|boot-on|boot-off)
#   on/off    = this session only (game session vs compile session)
#   boot-on/off = persist across reboots
#   AUTO: games launched with 'gamemoderun %command%' flip scx_lavd on/off themselves.
#
# Runtime toggles (after battery is installed):
#   sudo ./fedora-postinstall.sh --battery 80|full|status
#   (or the installed shortcut:  battery-limit 80|full|status)
#   80    = stop charging at 80% — the setting that actually extends cell life
#   full  = charge to 100% before travelling
#   Persists across reboot AND resume; re-run 'full' every few months to let
#   the gauge recalibrate.
#
# Desktop-aware: GNOME, KDE Plasma and COSMIC — GNOME gets Extension
# Manager/Tweaks/file-roller, KDE gets ark/filelight, COSMIC gets
# file-roller/baobab (cosmic-settings covers the rest); shared bits unchanged.
#
# Package-based Fedora only: image-based variants (Silverblue, Kinoite, COSMIC
# Atomic, Bazzite) are refused up front — they layer with rpm-ostree, not dnf.
#
# Usage:
#   sudo ./fedora-postinstall.sh                      # TTY: interactive picker; no TTY: all defaults
#   sudo ./fedora-postinstall.sh --menu               # force the interactive section picker
#   sudo ./fedora-postinstall.sh --no-nvidia          # skip NVIDIA even if present
#   sudo ./fedora-postinstall.sh --with legion,gametweaks
#   sudo ./fedora-postinstall.sh --parallel 1               # bad network: serial downloads
#   sudo ./fedora-postinstall.sh --parallel 10              # force max parallelism
#   sudo ./fedora-postinstall.sh --only codecs,steam
#   sudo ./fedora-postinstall.sh --skip virt,vlc
#   sudo ./fedora-postinstall.sh --list
#
# Safe to re-run: every step is idempotent.

set -uo pipefail

# ---------------------------------------------------------------------------
# Globals & helpers
# ---------------------------------------------------------------------------
LOG_FILE="/var/log/fedora-postinstall.log"
REPO_RAW="https://raw.githubusercontent.com/Isidro-Zertucha/fedora-postinstall/main/fedora-postinstall.sh"
UPDATE_NOTICE="update-all does not refresh this app; install the latest release from the project GitHub releases page."
DEFAULT_SECTIONS=(base codecs nvidia flatpak snapper virt)
OPTIONAL_SECTIONS=(privacy automount tailscale protonvpn net-merge battery legion asus solaar piper openrgb input-remapper openmouse printing flatseal warehouse gearlever extension-manager appearance mycomputer mousam gsconnect aura disk-usage gnome-tweaks archives fonts fastfetch tldr wl-clipboard mission-center openxplorer cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot steam gametweaks heroic aurora heronite fastclient fullsteam nexus anvildroid gamypad vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft hyperframes drift audacity blender drawio upscayl photos opencodesign artcraft discord telegram whatsapp slack quoth foliate newsflash browser localsend freefilesync syncthing alto onlyoffice morrow neutron kudu)

# Encrypted DNS providers for the optional `privacy` section. Each value is the
# systemd-resolved DNS= list; the #hostname suffix is what lets resolved verify
# the DoT certificate. Addresses come from the providers' own service pages:
# Quad9's malware-blocking tier (IPv4 + IPv6) and Cloudflare's unfiltered pair.
declare -A DNS_PROVIDERS=(
    [quad9]="9.9.9.9#dns.quad9.net 149.112.112.112#dns.quad9.net 2620:fe::fe#dns.quad9.net 2620:fe::9#dns.quad9.net"
    [cloudflare]="1.1.1.1#one.one.one.one 1.0.0.1#one.one.one.one 2606:4700:4700::1111#one.one.one.one 2606:4700:4700::1001#one.one.one.one"
)
FORCE_NVIDIA=""          # "", "yes", "no"
ONLY_SECTIONS=""
SKIP_SECTIONS=""
WITH_SECTIONS=""
FAILED_STEPS=()
REBOOT_BLOCKED=""        # set ONLY by failures that make rebooting unsafe (NVIDIA module/signing)
NVM_VERSION="v0.40.3"    # bump when nvm releases; check github.com/nvm-sh/nvm
JAVA_LTS_VERSION="25"    # current OpenJDK LTS; bump when the next LTS ships
JAVM_LTS_HOME=""         # set by ensure_javm_lts_jdk for JVM tool sections
# Android SDK command-line tools (no Android Studio). Pinned release + digest
# are deliberate: bump both when Google publishes a new cmdline-tools build.
# The platform/build-tools match what Flutter's current Android template uses.
ANDROID_CMDLINE_TOOLS_VERSION="17093898"   # cmdline-tools 24.0
ANDROID_CMDLINE_TOOLS_SHA256="c71a5ad028f8cd0ed744b0876beb0007f93d082a7ba3e215685bb2b6420da9d3"
ANDROID_SDK_PLATFORM="android-36"
ANDROID_BUILD_TOOLS="36.0.0"
# Agent-section pins. Update deliberately, then re-run the section: these are
# not "latest" lookups, so a release cannot change what an install receives.
POCOCK_SKILLS_VERSION="v1.3.2"
POCOCK_SKILLS_COMMIT="d1478fcb140db0b93c0c8df17bcfd311844749d0"
# Profile installed by `agent-skills`: core (the default), extras (core plus the
# six opt-in extras) or full (extras plus the three safe optional skills). The
# independent agent-pipeline section installs the `pipeline` profile instead.
AGENT_SKILLS_PROFILE="core"
ENGRAM_VERSION="v3.7.2"
ENGRAM_SHA256_AMD64="8db9d5db1c1574b8b830aac4ffbe86c024014aed6b9a3f0406ac3361a152cdf0"
ENGRAM_SHA256_ARM64="cdbbcb68d3e842d3e52e27edccef55e6fe98ce3cdbc90cd79894323b029efb50"
CONTEXT7_MCP_URL="https://mcp.context7.com/mcp"  # Upstash Context7 hosted Streamable HTTP MCP server
PARALLEL_DL=""           # "" = auto-detect from network probe; or forced via --parallel N
DNS_PROVIDER="quad9"     # --dns: quad9 (default) | cloudflare; used by the privacy section
DNS_PROVIDER_SET=""      # "yes" when --dns was passed, to warn if privacy is not enabled
PRIVACY_STATE_DIR="/var/lib/fedora-postinstall"   # revert script written by the privacy section
PRIVACY_DROPIN="/etc/systemd/resolved.conf.d/99-privacy.conf"  # strict DoT config
PRIVACY_DISPATCHER_DIR="/etc/NetworkManager/dispatcher.d"  # Proton tunnel DNS hook written by privacy
PRIVACY_NM_CONF_DIR="/etc/NetworkManager/conf.d"  # persistent per-link Proton DoT exception
MENU_MODE=""             # "yes" = force the interactive section picker; opens by default on a TTY with no flags

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'
BLUE='\033[0;34m'; BOLD='\033[1m'; NC='\033[0m'

# tee's stderr is dropped on purpose: argument errors and the "run with sudo"
# hint are printed before the log file exists, and a permission-denied warning
# on every line is not what someone who just forgot sudo needs to read. Once
# main() touches the log as root the file is writable, so nothing is lost.
log()    { echo -e "${BLUE}[*]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null; }
ok()     { echo -e "${GREEN}[✓]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null; }
warn()   { echo -e "${YELLOW}[!]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null; }
err()    { echo -e "${RED}[✗]${NC} $*" | tee -a "$LOG_FILE" 2>/dev/null; }
header() { echo -e "\n${BOLD}==> $*${NC}\n" | tee -a "$LOG_FILE" 2>/dev/null; }

# Run a step; record failure but keep going (one bad repo shouldn't kill the run)
step() {
    local desc="$1"; shift
    log "$desc"
    if "$@" >>"$LOG_FILE" 2>&1; then
        ok "$desc"
    else
        err "FAILED: $desc (see $LOG_FILE)"
        FAILED_STEPS+=("$desc")
    fi
}

# Like step, but failure is logged without polluting the failure summary
# (for genuinely optional packages that vary across Fedora releases).
step_soft() {
    local desc="$1"; shift
    log "$desc"
    if "$@" >>"$LOG_FILE" 2>&1; then ok "$desc"; else warn "skipped (optional): $desc"; fi
}

# Resolve a latest GitHub release asset and its API SHA-256. The digest proves
# integrity against what upstream published; unlike a checked-in pin, it does
# not preserve a human-reviewed version checkpoint.
latest_github_asset() {
    local repo="$1" suffix="$2" payload url sha code
    local -a auth=()
    [[ -n "${GITHUB_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer ${GITHUB_TOKEN}")

    # Keep -f off: a rate-limit body is useful and %{http_code} distinguishes
    # 403/429 from a release that simply has no matching asset.
    payload=$(curl -sSL -w $'\n%{http_code}' "${auth[@]}" \
        "https://api.github.com/repos/${repo}/releases/latest") || return 1
    code=${payload##*$'\n'}
    payload=${payload%$'\n'*}
    if [[ "$code" != 200 ]]; then
        if [[ "$code" == 403 || "$code" == 429 ]]; then
            echo "GitHub API rate limit reached (HTTP $code). Retry in an hour." >&2
        else
            echo "Could not read the latest GitHub release for $repo (HTTP $code)." >&2
        fi
        return 1
    fi
    while IFS=$'\t' read -r url sha; do
        if [[ "$suffix" == *'*'* || "$suffix" == *'['* ]]; then
            [[ "${url##*/}" == $suffix ]] || continue
        else
            [[ "$url" == *"$suffix" ]] || continue
        fi
        printf '%s\t%s\n' "$url" "$sha"
        return 0
    done < <(
        printf '%s\n' "$payload" |
        grep -oE '"browser_download_url":[[:space:]]*"[^"]+"|"digest":[[:space:]]*"sha256:[a-f0-9]{64}"' |
        sed -E 's/^"browser_download_url":[[:space:]]*"([^"]+)"$/URL\t\1/; s/^"digest":[[:space:]]*"sha256:([a-f0-9]{64})"$/SHA\t\1/' |
        awk -F '\t' '
            $1 == "URL" {
                if (sha != "") { print $2 "\t" sha; sha = "" } else { url = $2 }
                next
            }
            $1 == "SHA" {
                if (url != "") { print url "\t" $2; url = "" } else { sha = $2 }
                next
            }
        '
    )
    return 1
}

install_latest_github_rpm() (
    set -euo pipefail
    local repo="$1" suffix="$2" filename="$3"
    local url sha tmp rpm

    IFS=$'\t' read -r url sha < <(latest_github_asset "$repo" "$suffix")
    [[ -n "$url" && -n "$sha" ]]
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    rpm="$tmp/$filename"
    curl -fsSL "$url" -o "$rpm"
    printf '%s  %s\n' "$sha" "$rpm" | sha256sum -c -
    dnf -y install "$rpm"
)

install_latest_github_appimage() (
    set -euo pipefail
    local repo="$1" suffix="$2" target="$3" link="$4"
    local url sha tmp app

    IFS=$'\t' read -r url sha < <(latest_github_asset "$repo" "$suffix")
    [[ -n "$url" && -n "$sha" ]]
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    app="$tmp/${url##*/}"
    curl -fsSL "$url" -o "$app"
    printf '%s  %s\n' "$sha" "$app" | sha256sum -c -
    install -D -m 0755 "$app" "$target"
    ln -sfn "$target" "$link"
)

# A self-updating AppImage must live in a user-writable directory: Tauri writes
# a "<name>.update" file next to the running AppImage and renames it over the
# original, so both the file and its directory have to belong to the real user.
# A root-owned /opt copy, or a directory created by `install -D` as root, would
# make the in-app update fail with a permission error.
install_latest_github_appimage_user() (
    set -euo pipefail
    local repo="$1" suffix="$2" target="$3"
    local url sha tmp app group dir

    IFS=$'\t' read -r url sha < <(latest_github_asset "$repo" "$suffix")
    [[ -n "$url" && -n "$sha" ]]
    group=$(id -gn "$REAL_USER")
    dir=$(dirname "$target")
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    app="$tmp/${url##*/}"
    curl -fsSL "$url" -o "$app"
    printf '%s  %s\n' "$sha" "$app" | sha256sum -c -
    install -D -o "$REAL_USER" -g "$group" -m 0755 "$app" "$target"
)

# Latest GitHub release file into a user-owned path (for example the phone APK
# that Gamypad's Linux app pairs with). The release API digest is verified.
install_latest_github_file_user() (
    set -euo pipefail
    local repo="$1" suffix="$2" target="$3"
    local url sha tmp file group dir

    IFS=$'\t' read -r url sha < <(latest_github_asset "$repo" "$suffix")
    [[ -n "$url" && -n "$sha" ]]
    group=$(id -gn "$REAL_USER")
    dir=$(dirname "$target")
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    file="$tmp/${url##*/}"
    curl -fsSL "$url" -o "$file"
    printf '%s  %s\n' "$sha" "$file" | sha256sum -c -
    install -D -o "$REAL_USER" -g "$group" -m 0644 "$file" "$target"
)

# FastClient's release server has no SHA-256 digest, only a minisign signature
# in its update feed (which the launcher itself checks). Install the official
# latest AppImage into a user-owned folder: the RPM build sets the Tauri bundle
# type to "rpm" and its updater refuses to replace a system package, whereas
# the AppImage writes "<name>.new" beside itself and renames it over the
# running copy. This is also the path FastClient's own migration uses.
install_fastclient_appimage_user() (
    set -euo pipefail
    local target="$1" url tmp app group dir

    url="https://files.fastclient.net/releases/latest/linux-x86_64/FastClient.AppImage"
    group=$(id -gn "$REAL_USER")
    dir=$(dirname "$target")
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    app="$tmp/FastClient.AppImage"
    curl -fsSL "$url" -o "$app"
    install -o "$REAL_USER" -g "$group" -m 0755 "$app" "$target"
)

# Latest GitHub release tarball into a directory owned by the desktop user.
# Same reason as the AppImage helper: OpenMouse Desktop replaces its own binary
# in place when it updates, so a root-owned /opt copy would break that update.
install_latest_github_tarball_user() (
    set -euo pipefail
    local repo="$1" suffix="$2" target="$3"
    local url sha tmp archive group

    IFS=$'\t' read -r url sha < <(latest_github_asset "$repo" "$suffix")
    [[ -n "$url" && -n "$sha" ]]
    group=$(id -gn "$REAL_USER")
    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    archive="$tmp/${url##*/}"
    curl -fsSL "$url" -o "$archive"
    printf '%s  %s\n' "$sha" "$archive" | sha256sum -c -
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$target"
    tar -xzf "$archive" -C "$target" --strip-components=1 --no-same-owner
    chown -R "$REAL_USER:$group" "$target"
    [[ -x "$target/openmouse-desktop" ]]
)

# $0 is a usable path only when the script sits on disk. Run the documented
# curl -fsSL $REPO_RAW | sudo bash form and $0 is 'bash' instead, so the hint
# has to name the remote invocation rather than print "sudo --".
require_root() {
    [[ $EUID -eq 0 ]] && return
    if [[ -f "$0" ]]; then
        err "Run with sudo: sudo $0 $*"
    elif [[ -n "$*" ]]; then
        err "Run with sudo — prefix the whole command:"
        err "  curl -fsSL $REPO_RAW | sudo bash -s -- $*"
    else
        err "Run with sudo — prefix the whole command:"
        err "  curl -fsSL $REPO_RAW | sudo bash"
    fi
    exit 1
}

require_fedora() {
    if ! grep -qi "fedora" /etc/os-release; then
        err "This script targets Fedora. Aborting."
        exit 1
    fi
    FEDORA_VER=$(rpm -E %fedora)
    log "Detected Fedora $FEDORA_VER"
}

# Image-based Fedora (Silverblue, Kinoite, COSMIC Atomic, Bazzite) boots an
# ostree deployment: /usr is read-only and packages are layered with rpm-ostree.
# /etc/os-release still says "fedora", so require_fedora waves it through — and
# then every dnf transaction fails while the steps that write /etc, sudoers and
# kernel args still land, leaving the deployment half-configured. Refuse early.
require_mutable_system() {
    if [[ -f /run/ostree-booted ]]; then
        err "Image-based Fedora detected (ostree deployment)."
        err "This script installs with dnf and assumes a writable /usr."
        err "Layer packages with 'rpm-ostree install', or use Flatpak/Distrobox."
        exit 1
    fi
}

# The real (non-root) user, for flatpak/nvm/user-level operations
REAL_USER="${SUDO_USER:-$(logname 2>/dev/null || echo root)}"
REAL_HOME=$(getent passwd "$REAL_USER" | cut -d: -f6)

as_user() { sudo -u "$REAL_USER" bash -c "$1"; }

# Write one key in a user's KDE config. kwriteconfig6 is part of kf6-kconfig,
# which every Plasma desktop pulls in. The absolute path is deliberate: this
# runs as root, so HOME alone would aim the write somewhere else. Creating
# ~/.config only when missing keeps an existing directory's permissions intact.
kde_write() {
    local file="$1" group="$2" key="$3" value="$4" user_group
    [[ -n "$REAL_HOME" && -d "$REAL_HOME" ]] || return 1
    if [[ ! -d "$REAL_HOME/.config" ]]; then
        user_group=$(id -gn "$REAL_USER") || return 1
        install -d -o "$REAL_USER" -g "$user_group" -m 0755 "$REAL_HOME/.config" || return 1
    fi
    runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
        kwriteconfig6 --file "$REAL_HOME/.config/$file" \
        --group "$group" --key "$key" "$value"
}

# Major version of the OpenCode installed for the real user, or nothing when it
# is absent. V1 and V2 both write ~/.opencode/bin/opencode, so presence alone
# cannot tell them apart. Prefer that path over PATH: it is the one the
# installer owns.
opencode_major_version() {
    local bin=""
    if [[ -n "$REAL_HOME" && -x "$REAL_HOME/.opencode/bin/opencode" ]]; then
        bin="$REAL_HOME/.opencode/bin/opencode"
    elif command -v opencode >/dev/null 2>&1; then
        bin=$(command -v opencode)
    fi
    [[ -n "$bin" ]] || return 0
    as_user "$bin --version" 2>/dev/null | grep -oE '[0-9]+' | head -n1 || true
}

# Rootless Podman API socket for the real user. This is what makes Docker-
# protocol clients (devcontainers, Portainer, compose tooling) work over
# DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock with no root daemon
# and no docker group. loginctl lingering keeps it alive after logout; we do
# not hard-fail on it because it can race the first graphical session.
enable_podman_socket() {
    local uid sock
    uid=$(id -u "$REAL_USER")
    sock="/run/user/$uid/podman/podman.sock"
    [[ -S "$sock" ]] && { ok "Rootless Podman socket already active"; return 0; }
    loginctl enable-linger "$REAL_USER" >/dev/null 2>&1 ||
        warn "loginctl enable-linger failed — socket may not persist after logout"
    XDG_RUNTIME_DIR="/run/user/$uid" runuser -u "$REAL_USER" -- \
        systemctl --user enable --now podman.socket
}

# Newest installed kernel, as akmods/modinfo name it (VERSION-RELEASE.ARCH).
# The module has to be checked against THIS kernel, not the running one: after
# the base-section upgrade the next boot is a newer kernel than the current one.
newest_kernel() {
    local k
    k=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core 2>/dev/null | sort -V | tail -n1) || return 1
    [[ -n "$k" ]] || return 1
    printf '%s\n' "$k"
}

# Automatic NVIDIA readiness check before the summary. The module has to exist
# for the newest installed kernel: that is the kernel the next boot runs, and
# booting it without a working nvidia module leaves a black screen. Print the
# observed version instead of a command for the user to retype.
verify_nvidia_module() {
    local kernel="$1" branch="$2" version major
    version=$(modinfo -k "$kernel" -F version nvidia 2>/dev/null | head -n1)
    if [[ -z "$version" ]]; then
        err "No NVIDIA module built for $kernel. Do not reboot."
        REBOOT_BLOCKED=1
        return 1
    fi
    ok "NVIDIA module for $kernel: version $version"
    if [[ -n "$branch" ]]; then
        major="${branch%xx}"
        if [[ "${version%%.*}" != "$major" ]]; then
            err "NVIDIA module $version is not the ${major}.x branch this GPU needs. Do not reboot."
            REBOOT_BLOCKED=1
            return 1
        fi
    fi
    return 0
}

has_nvidia_gpu() { lspci -nn | grep -Ei 'vga|3d' | grep -qi nvidia; }
has_amd_gpu()    { lspci -nn | grep -Ei 'vga|3d' | grep -qEi 'amd|radeon'; }
has_intel_gpu()  { lspci -nn | grep -Ei 'vga|3d' | grep -qi intel; }
has_gnome()      { rpm -q gnome-shell >/dev/null 2>&1; }
has_kde()        { rpm -q plasma-desktop >/dev/null 2>&1 || rpm -q plasma-workspace >/dev/null 2>&1; }
has_cosmic()     { rpm -q cosmic-session >/dev/null 2>&1 || rpm -q cosmic-comp >/dev/null 2>&1; }
has_nautilus()   { rpm -q nautilus >/dev/null 2>&1; }

# Which NVIDIA driver branch this GPU needs — echoes a legacy suffix ("580xx",
# "470xx", "390xx") or nothing for the current branch.
#
# R595 dropped Maxwell, Pascal and Volta, and `akmod-nvidia` always resolves to
# the newest branch. On a GTX 10-series that builds a module which does not
# support the card: it compiles, `modinfo -F version nvidia` prints a version,
# every check in this script goes green, and the machine boots to a black
# screen. The failure has to be caught here or it is not caught at all.
#
# Routing is by chip codename because that is how NVIDIA's own support matrix is
# written. An unrecognised name falls through to the current branch on purpose —
# a chip missing from this machine's pci.ids is newer than the last drop, not
# older.
nvidia_branch() {
    local codename
    codename=$(lspci -nn | grep -Ei 'vga|3d' | grep -i nvidia |
        grep -oE 'NVIDIA Corporation [A-Z]{2}[0-9]+' | awk '{print $3}' | head -n1)

    case "$codename" in
        G[MPV][0-9]*) echo "580xx" ;;   # Maxwell, Pascal, Volta
        GK[0-9]*)     echo "470xx" ;;   # Kepler
        GF[0-9]*)     echo "390xx" ;;   # Fermi
        *)            echo "" ;;        # Turing and newer
    esac
}

# A typo in --only/--skip/--with matches no section at all, and the run then
# reports "All steps completed successfully" having installed precisely nothing.
# Silence is the wrong answer to a misspelled flag.
validate_sections() {
    local flag="$1" list="$2" name s known
    local -a names bad=()
    [[ -z "$list" ]] && return 0

    IFS=',' read -ra names <<< "$list"
    for name in "${names[@]}"; do
        [[ -z "$name" ]] && continue
        known=0
        for s in "${DEFAULT_SECTIONS[@]}" "${OPTIONAL_SECTIONS[@]}"; do
            [[ "$name" == "$s" ]] && { known=1; break; }
        done
        [[ $known -eq 0 ]] && bad+=("$name")
    done

    if [[ ${#bad[@]} -gt 0 ]]; then
        err "$flag: unknown section(s): ${bad[*]}"
        err "Valid sections: ${DEFAULT_SECTIONS[*]} ${OPTIONAL_SECTIONS[*]}"
        exit 1
    fi
}

section_enabled() {
    local s="$1"
    if [[ -n "$ONLY_SECTIONS" ]]; then
        [[ ",$ONLY_SECTIONS," == *",$s,"* ]] && return 0 || return 1
    fi
    for opt in "${OPTIONAL_SECTIONS[@]}"; do
        if [[ "$s" == "$opt" ]]; then
            [[ ",$WITH_SECTIONS," == *",$s,"* ]] && return 0 || return 1
        fi
    done
    [[ ",$SKIP_SECTIONS," == *",$s,"* ]] && return 1
    return 0
}

# Set (replace or append) a key=value in dnf.conf — idempotent, updates stale values
set_dnf_opt() {
    local key="$1" val="$2"
    if grep -q "^${key}=" /etc/dnf/dnf.conf; then
        sed -i "s/^${key}=.*/${key}=${val}/" /etc/dnf/dnf.conf
    else
        echo "${key}=${val}" >> /etc/dnf/dnf.conf
    fi
}

# Compare two RPM version strings: true when $1 >= $2.
#
# sort -V is the whole point. Plain string comparison puts 0.9.7 above 0.10.1,
# which is backwards and is exactly the case that matters in practice — an
# upstream fix lands in x.10.x while a COPR is still serving x.9.x. Using
# coreutils keeps this dependency-free; rpmdev-vercmp would mean pulling in
# rpmdevtools just to answer one question.
version_ge() {
    [[ "$1" == "$2" ]] && return 0
    [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" == "$2" ]]
}

# Enable a COPR only if it actually serves the packages we want on THIS Fedora
# release. When Fedora branches, COPR auto-forks a project's existing binaries
# into the new chroot, so a repo can look alive while shipping packages nobody
# has rebuilt in a year. Worse, an enabled COPR with nothing installable is pure
# liability: it contributes zero packages and still blocks `dnf system-upgrade`
# once it lags a release behind.
#
# Querying the repo by id also catches package-name typos and case mismatches —
# COPR package names are case-sensitive, and asking for the wrong case looks
# exactly like an empty repository.
#
# Each argument is a package name, optionally with a minimum version:
#
#   copr_enable_guarded owner/project pkg-a 'pkg-b>=1.2.3'
#
# Presence alone is not proof a COPR is usable. A repo can carry the right
# package name at a version that predates the fix you need — it builds for the
# current Fedora, passes a name check, and still installs something broken. The
# '>=' form closes that hole; bare names keep the original behaviour.
#
# On success the repo stays enabled with skip_if_unavailable, so a future
# missing chroot degrades to a warning instead of wedging every dnf run. On
# failure the repo is disabled again, leaving the system as we found it.
copr_enable_guarded() {
    local copr="$1"; shift
    local repo="copr:copr.fedorainfracloud.org:${copr%%/*}:${copr##*/}"
    local spec pkg min have

    if ! dnf copr enable -y "$copr" >>"$LOG_FILE" 2>&1; then
        warn "COPR could not be enabled: $copr"
        return 1
    fi

    for spec in "$@"; do
        pkg="${spec%%>=*}"
        min=""
        [[ "$spec" == *">="* ]] && min="${spec#*>=}"

        # Highest version the repo offers: a chroot can carry several builds,
        # and dnf would install the newest, so that is what we must judge.
        have=$(dnf -q repoquery --repo="$repo" --qf '%{VERSION}\n' "$pkg" 2>/dev/null |
               sort -V | tail -n1)

        if [[ -z "$have" ]]; then
            warn "COPR $copr serves no '$pkg' for Fedora $FEDORA_VER — disabling it again"
            dnf copr disable -y "$copr" >>"$LOG_FILE" 2>&1 || true
            return 1
        fi

        if [[ -n "$min" ]] && ! version_ge "$have" "$min"; then
            warn "COPR $copr serves $pkg $have for Fedora $FEDORA_VER, need >= $min — disabling it again"
            dnf copr disable -y "$copr" >>"$LOG_FILE" 2>&1 || true
            return 1
        fi
    done

    dnf config-manager setopt "${repo}.skip_if_unavailable=1" >>"$LOG_FILE" 2>&1 ||
        dnf config-manager --save "--setopt=${repo}.skip_if_unavailable=1" >>"$LOG_FILE" 2>&1 || true
    ok "COPR verified for Fedora $FEDORA_VER: $copr"
    return 0
}

# Every Flatpak-installing section can be run on its own (--only communication,
# --only filesharing, --only creative), so none of them may assume the 'flatpak'
# section went first. Both halves are idempotent and cost nothing when they are
# already satisfied.
ensure_flatpak() {
    command -v flatpak >/dev/null 2>&1 || dnf -y install flatpak || return 1
    flatpak remote-add --if-not-exists flathub \
        https://dl.flathub.org/repo/flathub.flatpakrepo
}

# Probe network quality and pick a parallel-download count.
# Downloads a small byte range from a stable Fedora release artifact so the
# measurement reflects real throughput (not just handshake latency, which makes
# tiny files look slow on good connections). Falls back to the metalink
# endpoint if the ranged fetch is unavailable.
probe_parallel_downloads() {
    local speed size url
    url="https://dl.fedoraproject.org/pub/fedora/linux/releases/${FEDORA_VER}/Everything/x86_64/os/images/pxeboot/vmlinuz"

    # Capture speed and bytes downloaded. A ranged request keeps this bounded
    # (~1 MiB) while giving TCP enough data to leave slow-start.
    local metrics
    metrics=$(curl -sL --max-time 8 --range 0-1048575 -o /dev/null \
        -w '%{speed_download}\t%{size_download}' "$url" 2>/dev/null || true)
    speed=$(printf '%s' "$metrics" | awk -F'\t' '{print $1}' | cut -d. -f1)
    size=$(printf '%s' "$metrics" | awk -F'\t' '{print $2}' | cut -d. -f1)

    # Fallback: metalink endpoint (small response; only used when the ranged
    # fetch produced no usable sample).
    if [[ ! "$size" =~ ^[0-9]+$ ]] || [[ "$size" -lt 262144 ]]; then
        metrics=$(curl -sL --max-time 8 -o /dev/null \
            -w '%{speed_download}\t%{size_download}' \
            "https://mirrors.fedoraproject.org/metalink?repo=fedora-${FEDORA_VER}&arch=x86_64" \
            2>/dev/null || true)
        speed=$(printf '%s' "$metrics" | awk -F'\t' '{print $1}' | cut -d. -f1)
        size=$(printf '%s' "$metrics" | awk -F'\t' '{print $2}' | cut -d. -f1)
    fi

    [[ "$speed" =~ ^[0-9]+$ ]] || speed=0
    [[ "$size"  =~ ^[0-9]+$ ]] || size=0

    # No usable sample (blocked/offline probe): pick a moderate default instead
    # of punishing the user with serial downloads. Only force serial when we
    # actually measured a slow transfer on an adequate sample.
    # (Only force serial when we actually measured a slow transfer on enough data.)
    if [[ "$size" -lt 65536 ]]; then
        echo 4
    elif [[ "$speed" -lt 204800 ]]; then      # < 200 KB/s
        echo 1
    elif [[ "$speed" -lt 1572864 ]]; then     # < 1.5 MB/s
        echo 4
    else
        echo 10
    fi
}

# One-line descriptions for the interactive picker (--menu). Keys must match
# DEFAULT_SECTIONS / OPTIONAL_SECTIONS entries.
declare -A SECTION_DESC=(
    [privacy]="encrypted DNS (DNS-over-TLS) — Quad9 by default"
    [base]="dnf tuning, update, RPM Fusion, firmware, boot tweak"
    [codecs]="full ffmpeg, GStreamer, hardware video acceleration"
    [nvidia]="proprietary driver + CUDA/NVENC (auto-skips if no NVIDIA)"
    [flatpak]="Flatpak + Flathub repository (unfiltered)"
    [snapper]="Btrfs snapshots per dnf transaction + GRUB rollback submenu"
    [virt]="KVM/QEMU + virt-manager"
    [automount]="Labeled internal BTRFS/ext4 drives ready at boot (no fstab edit)"
    [tailscale]="Tailscale mesh VPN from Fedora repos + Trayscale GUI/tray for your user"
    [protonvpn]="Proton VPN GUI + CLI from Proton's official Fedora repo (Stealth capable)"
    [net-merge]="net-merge — combine Wi-Fi, Ethernet and phone tethering (signed dnf repo)"
    [battery]="charge cap at 80% — any vendor, persists reboot/resume"
    [legion]="Lenovo Legion power modes (native kernel check)"
    [asus]="asusctl + supergfxctl + rog-control-center + keyboard backlight (ASUS laptops)"
    [solaar]="Solaar — Logitech HID++ pairing, battery, per-device settings (Fedora repo)"
    [piper]="Piper + ratbagd — gaming mice DPI, buttons and LEDs (Fedora repo)"
    [openrgb]="OpenRGB — RGB lighting control (Fedora repo)"
    [input-remapper]="input-remapper — remap keys/mouse buttons + daemon (Fedora repo)"
    [openmouse]="OpenMouse Desktop — native DPI/polling/buttons/LEDs for 100+ mice"
    [printing]="CUPS printers + AirScan scanners (IPP/eSCL), with a GUI for each"
    [flatseal]="Flatseal — Flatpak permissions manager (Flathub)"
    [warehouse]="Warehouse — Flatpak rollback, runtimes and leftover data (Flathub)"
    [gearlever]="Gear Lever — AppImage integration and updates (Flathub)"
    [extension-manager]="Extension Manager — GNOME Shell extensions (Flathub, GNOME only)"
    [appearance]="KDE polish — Willow Light icons with original app logos, Darkly buttons, translucent Dolphin"
    [mycomputer]="'My Computer' drives panel for GNOME Files (Nautilus)"
    [mousam]="Mousam — weather desktop widget (Flathub)"
    [gsconnect]="GSConnect — KDE Connect for GNOME, phone integration (Fedora package)"
    [aura]="Aura — live wallpapers (upstream installer; GNOME experimental)"
    [disk-usage]="disk usage viewer for KDE (Filelight) or COSMIC (Baobab)"
    [gnome-tweaks]="GNOME Tweaks — shell/theme/font settings (GNOME only)"
    [archives]="archive formats (unzip, 7zip, unrar) + desktop archive GUI"
    [fonts]="fonts — Noto, JetBrains Mono, Fira Code, metric substitutes + Microsoft core fonts"
    [fastfetch]="fastfetch — system information display (terminal)"
    [tldr]="tldr — simplified man pages with community examples"
    [wl-clipboard]="wl-clipboard — Wayland clipboard CLI (wl-copy/wl-paste)"
    [mission-center]="Mission Center — graphical system monitor with GPU/VRAM (Flathub)"
    [openxplorer]="OpenXplorer — Windows 11-style GTK4 file manager (signed Flatpak, x86_64)"
    [cli-tools]="CLI dev tools — git, gh, glab, make/gcc, zsh, tmux, jq, ripgrep, fd-find, fzf, script"
    [podman]="Podman-as-Docker + Podman Desktop — docker alias, Compose v2, rootless socket"
    [distrobox]="containerized dev environments (Podman) + DistroShelf GUI — no containers precreated"
    [nvm]="nvm + Node.js LTS"
    [uv]="uv — Python project/tool manager"
    [go]="Go toolchain (golang)"
    [rust]="Rust via rustup — stable, rustc, cargo, rustfmt, clippy"
    [fvm]="FVM — Flutter Version Management (SDKs downloaded on demand)"
    [javm]="javm — Java/JDK version manager (installs current LTS)"
    [android-sdk]="Android SDK command-line tools + platform/build-tools (no Android Studio)"
    [kotlin]="Kotlin compiler + JDK via javm (kotlinc/kotlin, Gradle wrapper per project)"
    [deskdive]="DeskDive — native AI desktop control for coding agents (MCP, X11/Wayland)"
    [godot]="Godot Engine — 2D/3D game engine and editor (Fedora package)"
    [vscode]="VS Code from Microsoft repo"
    [dbeaver]="DBeaver Community — database IDE (Flathub)"
    [orca]="Orca — Stably's Agent Development Environment + orca-ide CLI (latest RPM)"
    [opencode]="OpenCode 2 — terminal AI coding agent (per-user installer)"
    [claude]="Claude Code CLI — Anthropic's terminal coding agent (official installer)"
    [codex]="Codex CLI — OpenAI's terminal coding agent (official standalone installer)"
    [cli-anything]="CLI-Hub — browse/install agent-native CLIs + OpenCode /cli-anything commands"
    [agent-skills]="curated TDD/debug/review/doc skills — profiles core/extras/full, no plugin"
    [agent-pipeline]="spec → tickets → implement, one ticket at a time in one workspace"
    [agent-guardrails]="proportionality rules + secret deny-list for OpenCode, Codex and Claude"
    [engram]="persistent memory for OpenCode (SQLite + MCP)"
    [context7]="Context7 live library docs MCP for OpenCode, Claude Code and Codex (remote HTTP)"
    [steam]="Steam + steam-devices (RPM Fusion Steam repo)"
    [gametweaks]="Gaming tools/tweaks — gamescope, MangoHud, GOverlay, vkBasalt, GameMode, protontricks, ProtonPlus, scx_lavd, split-lock, vm.max_map_count"
    [heroic]="GOG/Epic/Amazon library launcher (Flathub)"
    [aurora]="Aurora game launcher — BETA (latest release), not for daily use"
    [heronite]="Heronite game library and launcher (latest Fedora RPM, SHA-256 verified)"
    [fastclient]="FastClient — Minecraft launcher (self-updating AppImage)"
    [fullsteam]="Full Steam Ahead — import games into Steam (Flathub)"
    [nexus]="Nexus Launcher — Microsoft Store / Xbox games (latest AppImage)"
    [anvildroid]="AnvilDroid + Waydroid for Android games (COD Mobile) — AMD/Mesa default, NVIDIA opt-in"
    [gamypad]="Gamypad — Android phone as a virtual Xbox 360 controller (AppImage + phone APK)"
    [vlc]="VLC — media player (RPM Fusion)"
    [easyeffects]="EasyEffects — per-device EQ, RNNoise mic noise reduction (Flathub)"
    [aptx]="aptX Bluetooth codec (PipeWire, RPM Fusion)"
    [streaming]="OBS Studio + virtual camera (v4l2loopback) — screen capture/streaming"
    [ytdlgui]="Open Video Downloader — GUI for yt-dlp (latest official RPM)"
    [limusic]="limusic — music player (latest self-updating AppImage)"
    [gimp]="GIMP — raster image editor (Flathub)"
    [inkscape]="Inkscape — vector graphics editor (Flathub)"
    [krita]="Krita — digital painting/animation (Flathub)"
    [filmcraft]="FilmCraft — Premiere-style video editor + MCP (latest RPM)"
    [hyperframes]="HyperFrames — HTML-to-MP4 motion graphics CLI + agent skills (npm)"
    [drift]="Drift — quick-export video editor (Flathub)"
    [audacity]="Audacity — audio editor (Flathub)"
    [blender]="Blender — 3D creation suite (Flathub)"
    [drawio]="draw.io Desktop — diagrams, flowcharts, UML (Flathub)"
    [upscayl]="Upscayl — AI image upscaler (Flathub)"
    [photos]="Ente Photos — end-to-end encrypted photo backup (Flathub)"
    [opencodesign]="Open CoDesign — local-first AI design workbench (latest RPM, SHA-256 verified)"
    [artcraft]="ArtCraft Launcher — install/update Craft App Suite apps on demand (signed Flatpak remote)"
    [neutron]="Neutron/Collider — run your licensed Adobe CC apps on Linux (BETA; Wayland + GPU; own Adobe subscription)"
    [kudu]="Kudu — all-in-one system cleaner, disk analyzer and privacy tools (MIT AppImage)"
    [discord]="Discord (official RPM, self-updating)"
    [telegram]="Telegram (Flathub)"
    [whatsapp]="ZapFast — native WhatsApp companion client (signed repo)"
    [slack]="Slack — team chat (Flathub)"
    [quoth]="Quoth — offline private voice dictation (signed Flatpak, Wayland x86_64)"
    [foliate]="Foliate PDF/e-book reader + natural narration (native)"
    [newsflash]="NewsFlash — RSS feed reader (Flathub)"
    [browser]="Brave Origin — minimalist privacy browser (official Brave RPM repo)"
    [localsend]="LocalSend — AirDrop-style LAN file transfer (Flathub)"
    [freefilesync]="FreeFileSync + RealTimeSync — comparison-first folder sync (Flathub)"
    [syncthing]="Syncthing — continuous private sync + per-user service (Fedora repo)"
    [alto]="Alto — two-way cloud folder sync for Google Drive, OneDrive, Dropbox & more (latest RPM)"
    [onlyoffice]="ONLYOFFICE — OOXML-native suite + all-in-one PDF editor (Flathub)"
    [morrow]="Morrow — local-first notes/PKM workspace replacing Obsidian (self-updating AppImage)"
)

# Risk notices shown on the review screen, before the user confirms. Sections
# that need a decision keep their full warnings in the section itself too.
declare -A SECTION_NOTICE=(
    [anvildroid]="experimental Waydroid/COD Mobile account risk; NVIDIA needs an explicit 's'; controller Guide-button overlay needs Wayland layer-shell (KDE, Hyprland, Sway), not GNOME or X11"
    [gamypad]="adds a /dev/uinput udev rule for the desktop user, downloads the phone APK from GitHub for sideloading, and creates a virtual Xbox 360 pad that anti-cheat systems may detect"
    [openxplorer]="installs from the project's own signed Flatpak remote (not Flathub); leaves your default file manager and other apps' Open/Save dialogs unchanged"
    [artcraft]="installs only the ArtCraft Launcher from the project's own signed Flatpak OCI remote (not Flathub); apps you choose inside the launcher are installed separately"
    [net-merge]="adds a vendor dnf repo (pkg.net-merge.org); does nothing with a VPN app on the same computer, websites may see different public IPs, and phone tethering uses mobile data"
    [neutron]="BETA Wine-based compatibility layer for Adobe CC; needs your own paid Adobe subscription, Wayland + GPU and 32-bit libs; only download from neutronproject.org or github.com/Nico-LaFoucate (a fake copy on GitHub has malware)"
    [kudu]="AppImage self-updates from GitHub; the GUI cannot elevate, so system-wide caches need sudo; optional Kudu Cloud is paid and not configured; this section does not schedule automatic cleanups"
)

# Category order used only by the interactive picker. Execution order stays in
# DEFAULT_SECTIONS/OPTIONAL_SECTIONS; every section must appear exactly once.
MENU_CATEGORY_NAMES=(
    "System"
    "Hardware"
    "Desktop & info"
    "Development"
    "Gaming"
    "Media & creativity"
    "Productivity"
)
MENU_CATEGORY_MEMBERS=(
    "base codecs snapper virt tailscale protonvpn privacy net-merge kudu"
    "nvidia automount battery legion asus solaar piper openrgb input-remapper openmouse printing"
    "flatpak flatseal warehouse gearlever extension-manager appearance mycomputer mousam gsconnect aura disk-usage gnome-tweaks archives fonts fastfetch tldr wl-clipboard mission-center openxplorer"
    "cli-tools podman distrobox nvm uv go rust fvm javm vscode dbeaver orca opencode claude codex cli-anything agent-skills agent-pipeline agent-guardrails engram context7 android-sdk kotlin deskdive godot"
    "steam gametweaks heroic aurora heronite fastclient fullsteam nexus anvildroid gamypad"
    "vlc easyeffects aptx streaming ytdlgui limusic gimp inkscape krita filmcraft hyperframes drift audacity blender drawio upscayl photos opencodesign artcraft neutron"
    "discord telegram whatsapp slack quoth foliate newsflash browser localsend freefilesync syncthing alto onlyoffice morrow"
)

# Help text. Deliberately NOT parsed out of the file's own header: run remotely
# as curl -fsSL $REPO_RAW | sudo bash and $0 is 'bash', not a path — the old
# self-parse read stdin instead and hung on a terminal. The section tables are
# printed from SECTION_DESC so they cannot drift from what actually runs.
usage() {
    local s
    cat <<USAGE
fedora-postinstall.sh (v3) — opinionated, idempotent Fedora post-install.

Usage:
  sudo ./fedora-postinstall.sh [flags]
  curl -fsSL $REPO_RAW | sudo bash
  curl -fsSL $REPO_RAW | sudo bash -s -- [flags]

Flags:
  --menu                 Force the category picker (a TTY with no flags opens it anyway)
  --nvidia               Force NVIDIA setup even if no card is detected
  --no-nvidia            Skip NVIDIA even if a card is present
  --only  a,b,c          Run ONLY these sections
  --skip  a,b,c          Run the defaults EXCEPT these
  --with  a,b,c          Add optional sections to the defaults
  --agent-skills-profile P  Pocock skills: core (default)|extras|full
  --parallel N           Force dnf parallel downloads (1-20); default: auto-probe
  --dns PROVIDER         Encrypted DNS for --with privacy: quad9 (default)|cloudflare
  --scx VERB             Gaming scheduler: on|off|status|boot-on|boot-off
  --battery VERB         Charge cap: <40-100>|full|status|apply
  --list                 Print section names only, and exit
  -h, --help             This text

Default sections (run in order):
USAGE
    for s in "${DEFAULT_SECTIONS[@]}"; do
        printf '  %-11s %s\n' "$s" "${SECTION_DESC[$s]:-}"
    done
    printf '\nOptional sections (only with --with):\n'
    for s in "${OPTIONAL_SECTIONS[@]}"; do
        printf '  %-16s %s\n' "$s" "${SECTION_DESC[$s]:-}"
    done
    cat <<USAGE

Notes:
  With no flags on a terminal, the picker walks categories one step at a time;
  nothing starts checked, so you install exactly what you mark.
  Every step is idempotent — re-running only does what is still missing.
  Package-based Fedora only: image-based variants (Silverblue, Kinoite, COSMIC
  Atomic, Bazzite) are refused, they layer with rpm-ostree instead of dnf.
  Full log: $LOG_FILE
USAGE
}

# Guard the category map against the most likely future regression: adding a
# section to DEFAULT/OPTIONAL but forgetting to place it in a picker step.
validate_menu_categories() {
    local all=("${DEFAULT_SECTIONS[@]}" "${OPTIONAL_SECTIONS[@]}")
    declare -A known mapped
    local s group member count=0
    for s in "${all[@]}"; do known[$s]=1; done

    for group in "${MENU_CATEGORY_MEMBERS[@]}"; do
        for member in $group; do
            [[ -n ${known[$member]:-} ]] || {
                err "Menu category references unknown section: $member"; exit 1; }
            [[ -z ${mapped[$member]:-} ]] || {
                err "Menu category lists $member twice"; exit 1; }
            mapped[$member]=1
            count=$(( count + 1 ))
        done
    done
    for s in "${all[@]}"; do
        [[ -n ${mapped[$s]:-} ]] || {
            err "Menu categories miss section: $s"; exit 1; }
    done
    (( count == ${#all[@]} )) || {
        err "Menu categories cover $count of ${#all[@]} sections"; exit 1; }
}

# Read one key from the menu input fd. ESC sequences are consumed whole so a
# Ctrl+arrow cannot leave its final letter for the next prompt; only plain
# arrows are navigation and every other sequence is discarded. A bare ESC is
# still returned as ESC. Status 1 means EOF; status 2 means "consumed, ignore":
# callers must not treat an ignored sequence as Enter.
MENU_INPUT_FD=0
KEY=""

# Keyboard for the picker. When the script itself arrives on a pipe (curl … |
# bash), fd 0 is the source stream, so read the controlling terminal instead.
# Regular files and /dev/null stay non-interactive; cron and redirected runs
# must never hang waiting for a key.
open_menu_input() {
    MENU_INPUT_FD=0
    [[ -t 0 ]] && return 0
    [[ -p /dev/stdin ]] || return 1

    shopt -s execfail
    if { exec {MENU_INPUT_FD}<>/dev/tty; } 2>/dev/null; then
        shopt -u execfail
        [[ -t "$MENU_INPUT_FD" ]] && return 0
        exec {MENU_INPUT_FD}>&-
    else
        shopt -u execfail
    fi
    MENU_INPUT_FD=0
    return 1
}

read_menu_key() {
    local fd="${MENU_INPUT_FD:-0}" c1 c2 c3 last modified=0
    KEY=""
    IFS= read -r -s -n1 -u "$fd" c1 || return 1
    if [[ "$c1" != $'\e' ]]; then
        KEY="$c1"
        return 0
    fi
    if ! IFS= read -r -s -n1 -t 0.05 -u "$fd" c2; then
        KEY=$'\e'
        return 0
    fi
    [[ "$c2" == '[' || "$c2" == 'O' ]] || return 2
    IFS= read -r -s -n1 -t 0.05 -u "$fd" c3 || return 2
    if [[ "$c3" =~ [0-9] ]]; then
        modified=1
        while IFS= read -r -s -n1 -t 0.05 -u "$fd" last; do
            c3="$last"
            [[ "$c3" =~ [A-Za-z~] ]] && break
        done
    fi
    (( modified == 0 )) || return 2
    case "$c2$c3" in
        '[A'|'OA') KEY=$'\e[A' ;;
        '[B'|'OB') KEY=$'\e[B' ;;
        '[C'|'OC') KEY=$'\e[C' ;;
        '[D'|'OD') KEY=$'\e[D' ;;
        *) return 2 ;;
    esac
    return 0
}

# Interactive, step-by-step category picker. Nothing starts checked; ENTER
# advances a step, then reviews before installing. The result is written into
# ONLY_SECTIONS so exactly the checked set runs.
run_menu() {
    if [[ ! -t "$MENU_INPUT_FD" ]]; then
        err "--menu needs an interactive terminal (stdin is not a TTY)"
        exit 1
    fi
    validate_menu_categories

    local all=("${DEFAULT_SECTIONS[@]}" "${OPTIONAL_SECTIONS[@]}")
    declare -A checked
    local s
    # Nothing starts checked: the picker installs exactly what the user marks,
    # so a stray ENTER through the categories cannot install anything unseen.
    for s in "${all[@]}"; do checked[$s]=0; done

    local cat=0 cur=0 key key_rc reviewing=0 profiling=0
    local profile_choice="${AGENT_SKILLS_PROFILE:-core}"
    local total_categories=${#MENU_CATEGORY_NAMES[@]}
    local vis top i mark selected_here selected_total nw=0 l p pdesc
    local -a members sel=() profiles=(core extras full)
    for s in "${all[@]}"; do l=${#s}; (( l > nw )) && nw=$l; done
    nw=$(( nw + 2 ))

    while true; do
        if (( profiling == 1 )); then
            clear 2>/dev/null || true
            echo -e "${BOLD}==> Agent skills profile${NC}"
            echo -e "    ↑/↓ move · SPACE choose · ENTER next · b back · q quit\n"
            for (( i = 0; i < ${#profiles[@]}; i++ )); do
                p="${profiles[$i]}"
                mark=" "
                [[ "$profile_choice" == "$p" ]] && mark="x"
                case "$p" in
                    core)   pdesc="9 skills — grilling, tdd, code-review and more (default)" ;;
                    extras) pdesc="core + pr, research, prototype, retro, improve-codebase-architecture, wait-what" ;;
                    full)   pdesc="extras + to-questionnaire, wizard, grill-me" ;;
                esac
                if (( i == cur )); then
                    printf "${BOLD}\e[7m  %d) [%s] %-6s %s\e[0m${NC}\n" \
                        "$((i+1))" "$mark" "$p" "$pdesc"
                else
                    printf "  %d) [%s] %-6s %s\n" "$((i+1))" "$mark" "$p" "$pdesc"
                fi
            done
            printf "\n    Profile: %s\n\n" "$profile_choice"

            read_menu_key; key_rc=$?
            (( key_rc == 2 )) && continue
            (( key_rc == 1 )) && { echo; err "Menu input closed."; exit 0; }
            key="$KEY"
            case "$key" in
                $'\e[A') (( cur > 0 )) && cur=$(( cur - 1 )) ;;
                $'\e[B') (( cur < ${#profiles[@]} - 1 )) && cur=$(( cur + 1 )) ;;
                ' ') profile_choice="${profiles[$cur]}" ;;
                ''|$'\n'|$'\r') profiling=0; reviewing=1 ;;
                b|B) profiling=0
                     cat=$(( total_categories - 1 )); cur=0 ;;
                q|Q) echo; err "Cancelled."; exit 0 ;;
            esac
            continue
        fi

        if (( reviewing == 0 )); then
            read -ra members <<<"${MENU_CATEGORY_MEMBERS[$cat]}"

            # Fit the window to the terminal: header, help, footer and paging
            # indicators stay visible; never show more rows than this step has.
            vis=$(tput lines 2>/dev/null || echo 24)
            # Reserve 8 rows: header, help + blank, both paging indicators,
            # selected line and its surrounding blanks.
            vis=$(( vis - 8 ))
            (( vis < 5 )) && vis=5
            (( vis > ${#members[@]} )) && vis=${#members[@]}

            selected_here=0
            selected_total=0
            for s in "${members[@]}"; do
                [[ ${checked[$s]} -eq 1 ]] && selected_here=$(( selected_here + 1 ))
            done
            for s in "${all[@]}"; do
                [[ ${checked[$s]} -eq 1 ]] && selected_total=$(( selected_total + 1 ))
            done

            clear 2>/dev/null || true
            echo -e "${BOLD}==> Select sections — step $((cat+1))/$total_categories: ${MENU_CATEGORY_NAMES[$cat]}${NC}"
            echo -e "    ↑/↓ move · SPACE toggle · ←/→ categories · a/n current category · d defaults · ENTER next · q quit\n"

            if (( ${#members[@]} > vis )); then
                top=$(( cur - vis / 2 ))
                (( top < 0 )) && top=0
                (( top + vis > ${#members[@]} )) && top=$(( ${#members[@]} - vis ))
            else
                top=0
            fi
            if (( top > 0 )); then
                printf "    \e[2m⋮ %d more above⋮\e[0m\n" "$top"
            fi
            for (( i = top; i < top + vis; i++ )); do
                s="${members[$i]}"
                mark=" "
                [[ ${checked[$s]} -eq 1 ]] && mark="x"
                if (( i == cur )); then
                    printf "${BOLD}\e[7m  %2d) [%s] %-${nw}s %s\e[0m${NC}\n" \
                        "$((i+1))" "$mark" "$s" "${SECTION_DESC[$s]:-}"
                else
                    printf "  %2d) [%s] %-${nw}s %s\n" \
                        "$((i+1))" "$mark" "$s" "${SECTION_DESC[$s]:-}"
                fi
            done
            if (( top + vis < ${#members[@]} )); then
                printf "    \e[2m⋮ %d more below⋮\e[0m\n" "$(( ${#members[@]} - top - vis ))"
            fi
            printf "\n    Selected here: %d/%d · total: %d\n\n" \
                "$selected_here" "${#members[@]}" "$selected_total"

            read_menu_key; key_rc=$?
            (( key_rc == 2 )) && continue
            (( key_rc == 1 )) && { echo; err "Menu input closed."; exit 0; }
            key="$KEY"
            case "$key" in
                $'\e[A') (( cur > 0 )) && cur=$(( cur - 1 )) ;;
                $'\e[B') (( cur < ${#members[@]} - 1 )) && cur=$(( cur + 1 )) ;;
                $'\e[C') (( cat < total_categories - 1 )) && { cat=$(( cat + 1 )); cur=0; } ;;
                $'\e[D') (( cat > 0 )) && { cat=$(( cat - 1 )); cur=0; } ;;
                ' ') s="${members[$cur]}"
                     checked["$s"]=$(( 1 - checked["$s"] )) ;;
                ''|$'\n'|$'\r')
                    if (( cat < total_categories - 1 )); then
                        cat=$(( cat + 1 )); cur=0
                    elif [[ ${checked[agent-skills]} -eq 1 ]]; then
                        profiling=1
                        case "$profile_choice" in
                            extras) cur=1 ;;
                            full)   cur=2 ;;
                            *)      cur=0 ;;
                        esac
                    else
                        reviewing=1
                    fi
                    ;;
                a|A) for s in "${members[@]}"; do checked[$s]=1; done ;;
                n|N) for s in "${members[@]}"; do checked[$s]=0; done ;;
                d|D) for s in "${DEFAULT_SECTIONS[@]}";  do checked[$s]=1; done
                     for s in "${OPTIONAL_SECTIONS[@]}"; do checked[$s]=0; done ;;
                q|Q) echo; err "Cancelled."; exit 0 ;;
            esac
            continue
        fi

        sel=()
        for s in "${all[@]}"; do [[ ${checked[$s]} -eq 1 ]] && sel+=("$s"); done
        selected_total=${#sel[@]}
        vis=$(tput lines 2>/dev/null || echo 24)
        vis=$(( vis - 10 ))
        (( vis < 5 )) && vis=5

        clear 2>/dev/null || true
        echo -e "${BOLD}==> Review selection${NC}  (${selected_total} sections)"
        echo -e "    ENTER install · b back · q quit\n"
        for (( i = 0; i < selected_total && i < vis; i++ )); do
            s="${sel[$i]}"
            if [[ "$s" == "agent-skills" ]]; then
                printf "  [x] %s (%s)\n" "$s" "$profile_choice"
            else
                printf "  [x] %s\n" "$s"
            fi
        done
        if (( selected_total > vis )); then
            printf "  ... and %d more\n" "$(( selected_total - vis ))"
        fi
        for s in "${sel[@]}"; do
            [[ -n "${SECTION_NOTICE[$s]:-}" ]] &&
                printf "  ! %s: %s\n" "$s" "${SECTION_NOTICE[$s]}"
        done
        echo

        read_menu_key; key_rc=$?
        (( key_rc == 2 )) && continue
        (( key_rc == 1 )) && { echo; err "Menu input closed."; exit 0; }
        key="$KEY"
        case "$key" in
            ''|$'\n'|$'\r') break ;;
            b|B) reviewing=0 ;;
            q|Q) echo; err "Cancelled."; exit 0 ;;
        esac
    done

    if [[ ${#sel[@]} -eq 0 ]]; then
        err "Nothing selected — aborting."
        exit 0
    fi
    ONLY_SECTIONS=$(IFS=,; echo "${sel[*]}")
    if [[ ${checked[agent-skills]} -eq 1 ]]; then
        AGENT_SKILLS_PROFILE="$profile_choice"
        log "Selected agent-skills profile: $AGENT_SKILLS_PROFILE"
    fi
    log "Selected: $ONLY_SECTIONS"
}

# Several laptops (ASUS TUF/ROG among them) reset both the panel and the
# keyboard backlight to their firmware defaults when the machine sleeps: the
# screen comes back at minimum and the keyboard light at 0 (off). On top of
# that, systemd-backlight only saves at shutdown, and the desktop power daemon
# does not put the screen back on every resume. Record the real values on the
# way down and write them back on the way up, whatever the sleep state was.
install_backlight_restore_hook() {
    local hook=/usr/lib/systemd/system-sleep/50-backlight-restore
    install -d -m 0755 /usr/lib/systemd/system-sleep
    cat > "$hook" <<'BACKLIGHT'
#!/usr/bin/env bash
# Managed by fedora-postinstall.sh.
#
# Some laptops reset the panel and the keyboard backlight to their firmware
# defaults on resume (screen at minimum, keyboard light off). systemd-backlight
# saves only at shutdown, so save both here before sleep and restore them after
# suspend, hibernate, hybrid-sleep or suspend-then-hibernate.
#
# BACKLIGHT_SYSFS_ROOT and BACKLIGHT_STATE_DIR exist for the test suite; the
# sleep hook itself always uses the defaults.
set -uo pipefail

sysfs=${BACKLIGHT_SYSFS_ROOT:-/sys}
state=${BACKLIGHT_STATE_DIR:-/run/fedora-postinstall/backlight}

restore_one() {
    local saved=$1 dev=$2 value i
    [[ -r $saved && -w $dev/brightness ]] || return 0
    value=$(cat "$saved" 2>/dev/null) || return 0
    [[ $value =~ ^[0-9]+$ ]] || return 0
    # The driver can finish re-registering a moment after the resume hook
    # starts; retry briefly instead of silently leaving the firmware default.
    for i in 1 2 3 4 5; do
        printf '%s\n' "$value" >"$dev/brightness" 2>/dev/null && return 0
        sleep 0.2
    done
    return 0
}

case ${1:-} in
    pre)
        rm -rf "$state"
        install -d -m 0755 "$state" || exit 0
        for dev in "$sysfs"/class/backlight/*; do
            [[ -r $dev/brightness ]] || continue
            cat "$dev/brightness" >"$state/backlight-${dev##*/}" 2>/dev/null || true
        done
        for dev in "$sysfs"/class/leds/*kbd_backlight*; do
            [[ -r $dev/brightness ]] || continue
            cat "$dev/brightness" >"$state/led-${dev##*/}" 2>/dev/null || true
        done
        ;;
    post)
        [[ -d $state ]] || exit 0
        for saved in "$state"/backlight-*; do
            [[ -e $saved ]] || continue
            restore_one "$saved" "$sysfs/class/backlight/${saved##*/backlight-}"
        done
        for saved in "$state"/led-*; do
            [[ -e $saved ]] || continue
            restore_one "$saved" "$sysfs/class/leds/${saved##*/led-}"
        done
        rm -rf "$state"
        ;;
esac
exit 0
BACKLIGHT
    chmod 0755 "$hook"
    ok "Screen and keyboard brightness restored after suspend/hibernate"
}

# ---------------------------------------------------------------------------
# Default sections
# ---------------------------------------------------------------------------

section_base() {
    header "BASE — dnf tuning, update, RPM Fusion, firmware, boot tweak"

    # Parallel downloads: forced via --parallel, else probed from the network.
    local pdl
    if [[ -n "$PARALLEL_DL" ]]; then
        pdl="$PARALLEL_DL"
        log "Parallel downloads: $pdl (forced via --parallel)"
    else
        log "Probing network quality..."
        pdl=$(probe_parallel_downloads)
        case "$pdl" in
            1)  warn "Slow network measured → serial downloads (1 at a time)" ;;
            4)  log  "Moderate/unknown network → 4 parallel downloads (use --parallel N to override)" ;;
            10) log  "Fast network → 10 parallel downloads" ;;
        esac
    fi
    set_dnf_opt max_parallel_downloads "$pdl"
    ok "dnf: max_parallel_downloads=$pdl"

    # NOTE: we deliberately do NOT set defaultyes=True. Every dnf call here
    # already passes -y; flipping the global default would silently auto-confirm
    # every future dnf command on this system (a footgun for later 'dnf remove').

    step "Full system update" dnf -y upgrade --refresh

    step "Enable RPM Fusion (free + nonfree)" dnf -y install \
        "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VER}.noarch.rpm" \
        "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${FEDORA_VER}.noarch.rpm"

    step "Enable RPM Fusion tainted (free)" dnf -y install \
        rpmfusion-free-release-tainted

    # Firmware updates via LVFS (BIOS, SSD, touchpad, etc.)
    step "Firmware update tooling (fwupd)" dnf -y install fwupd
    step_soft "Refresh LVFS firmware metadata" fwupdmgr refresh --force
    systemctl enable --now fwupd-refresh.timer 2>/dev/null || true
    ok "Check firmware updates anytime:  fwupdmgr get-updates"

    # Boot time: desktop machines don't need to block boot on network-online
    if systemctl is-enabled NetworkManager-wait-online.service &>/dev/null; then
        step "Disable NetworkManager-wait-online (faster boot)" \
            systemctl disable NetworkManager-wait-online.service
    fi

    # Generic across vendors: the hook simply skips machines where the backlight
    # or the keyboard LED is not exposed, so it costs nothing on a desktop.
    install_backlight_restore_hook

    # Refresh our managed update helper on every installer run so existing
    # systems receive safety fixes instead of keeping the first version forever.
    cat > /usr/local/bin/update-all <<'UPD'
#!/usr/bin/env bash
# Update RPM packages, verify NVIDIA for the newest installed kernel, then
# update Flatpaks and firmware as independent, clearly reported phases.
set -uo pipefail

failed=0

fail_nvidia() {
    echo "NVIDIA readiness check FAILED: $*" >&2
    echo "Do not reboot. The currently running kernel is still active." >&2
    echo "Fix the NVIDIA build/signing issue first; if you already rebooted, choose the previous kernel in GRUB." >&2
    exit 1
}

# fwupdmgr exits 2 for "ran fine, nothing to do" (no firmware updates pending,
# metadata already current). That is success, not a failure: only 0 and 2 pass.
fw_phase() {
    local desc="$1" rc=0
    shift
    sudo fwupdmgr "$@" || rc=$?
    if [[ $rc -ne 0 && $rc -ne 2 ]]; then
        echo "$desc FAILED (exit $rc)" >&2
        failed=1
    fi
}

# Resolve a latest GitHub release asset and its API SHA-256. The digest proves
# integrity against what upstream published, but does not pin a reviewed version.
latest_github_asset() {
    local repo="$1" suffix="$2" payload url sha code
    local -a auth=()
    [[ -n "${GITHUB_TOKEN:-}" ]] && auth=(-H "Authorization: Bearer ${GITHUB_TOKEN}")

    # Keep -f off: a rate-limit body is useful and %{http_code} distinguishes
    # 403/429 from a release that simply has no matching asset.
    payload=$(curl -sSL -w $'\n%{http_code}' "${auth[@]}" \
        "https://api.github.com/repos/${repo}/releases/latest") || return 1
    code=${payload##*$'\n'}
    payload=${payload%$'\n'*}
    if [[ "$code" != 200 ]]; then
        if [[ "$code" == 403 || "$code" == 429 ]]; then
            echo "GitHub API rate limit reached (HTTP $code). Retry in an hour." >&2
        else
            echo "Could not read the latest GitHub release for $repo (HTTP $code)." >&2
        fi
        return 1
    fi
    while IFS=$'\t' read -r url sha; do
        if [[ "$suffix" == *'*'* || "$suffix" == *'['* ]]; then
            [[ "${url##*/}" == $suffix ]] || continue
        else
            [[ "$url" == *"$suffix" ]] || continue
        fi
        printf '%s\t%s\n' "$url" "$sha"
        return 0
    done < <(
        printf '%s\n' "$payload" |
        grep -oE '"browser_download_url":[[:space:]]*"[^"]+"|"digest":[[:space:]]*"sha256:[a-f0-9]{64}"' |
        sed -E 's/^"browser_download_url":[[:space:]]*"([^"]+)"$/URL\t\1/; s/^"digest":[[:space:]]*"sha256:([a-f0-9]{64})"$/SHA\t\1/' |
        awk -F '\t' '
            $1 == "URL" {
                if (sha != "") { print $2 "\t" sha; sha = "" } else { url = $2 }
                next
            }
            $1 == "SHA" {
                if (url != "") { print url "\t" $2; url = "" } else { sha = $2 }
                next
            }
        '
    )
    return 1
}

echo "==> dnf"
sudo dnf upgrade --refresh -y || { echo "dnf upgrade FAILED" >&2; exit 1; }

# `modinfo nvidia` without -k checks the running kernel. After a kernel update
# that can falsely report success while the next kernel has no usable module.
nvidia_packages=$(rpm -qa --qf '%{NAME}\n') || {
    echo "Could not inspect installed RPM packages; stopping before reboot." >&2
    exit 1
}
if grep -Eq '^akmod-nvidia(-|$)' <<< "$nvidia_packages"; then
    echo "==> NVIDIA module for newest installed kernel"
    target_kernel=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core 2>/dev/null | sort -V | tail -n1)
    [[ -n "$target_kernel" ]] || fail_nvidia "could not identify an installed kernel"

    # --force retries failed builds without forcing a full rebuild of modules
    # that akmods already considers current; --rebuild is the costly override.
    if ! sudo akmods --force --kernels "$target_kernel"; then
        fail_nvidia "akmods could not build the module for $target_kernel"
    fi
    module_version=$(modinfo -k "$target_kernel" -F version nvidia 2>/dev/null) ||
        fail_nvidia "no NVIDIA module found for $target_kernel"
    [[ -n "$module_version" ]] || fail_nvidia "no NVIDIA module found for $target_kernel"

    # Secure Boot only exists on UEFI. On a legacy-BIOS install mokutil has
    # nothing to report and may exit non-zero, which must not read as a failure.
    if [[ -d /sys/firmware/efi ]]; then
        secure_boot_state=$(mokutil --sb-state 2>&1) ||
            fail_nvidia "could not determine Secure Boot state"
        if grep -qi 'SecureBoot enabled' <<< "$secure_boot_state"; then
            module_signer=$(modinfo -k "$target_kernel" -F signer nvidia 2>/dev/null) ||
                fail_nvidia "could not read the NVIDIA module signature"
            [[ -n "$module_signer" ]] || fail_nvidia "the NVIDIA module for $target_kernel is unsigned"
            signing_key=/etc/pki/akmods/certs/public_key.der
            if ! sudo mokutil --test-key "$signing_key" >/dev/null 2>&1; then
                # Initial driver installation intentionally queues the key for the
                # next boot. Permit that one safe path only when MokManager will
                # enroll this exact certificate; otherwise a signed module would
                # still be rejected by Secure Boot after reboot.
                key_fingerprint=$(sudo openssl x509 -inform DER -in "$signing_key" -noout -fingerprint -sha1 2>/dev/null |
                    sed -E 's/.*=//' | tr -d ':[:space:]' | tr '[:lower:]' '[:upper:]')
                pending_fingerprints=$(sudo mokutil --list-new 2>/dev/null |
                    sed -nE 's/.*SHA1 Fingerprint:[[:space:]]*//p' | tr -d ':[:space:]' | tr '[:lower:]' '[:upper:]')
                if [[ -n "$key_fingerprint" && "$pending_fingerprints" == *"$key_fingerprint"* ]]; then
                    echo "Secure Boot: matching akmods key is pending MOK enrollment."
                    echo "On reboot, choose Enroll MOK and complete the enrollment before boot continues."
                else
                    fail_nvidia "the akmods signing key is neither enrolled nor pending MOK enrollment"
                fi
            fi
        fi
    fi
    echo "NVIDIA module ready for $target_kernel (version $module_version)."
fi

echo "==> flatpak"
flatpak update -y || { echo "flatpak update FAILED" >&2; failed=1; }

echo "==> firmware"
fw_phase "firmware metadata refresh" refresh --force
fw_phase "firmware update" update
if [[ $failed -ne 0 ]]; then
    echo "Update finished with one or more phase failures; review the messages above." >&2
    exit 1
fi
echo "All update phases completed successfully."
UPD
    chmod +x /usr/local/bin/update-all
    ok "Installed/updated 'update-all' → RPM + NVIDIA readiness + Flatpak + firmware"
}

section_codecs() {
    header "CODECS — full ffmpeg, GStreamer plugins, hardware acceleration"

    if rpm -q ffmpeg-free >/dev/null 2>&1; then
        step "Swap ffmpeg-free → ffmpeg (full)" \
            dnf -y swap ffmpeg-free ffmpeg --allowerasing
    else
        step "Install full ffmpeg" dnf -y install ffmpeg --allowerasing
    fi

    step "Multimedia group (GStreamer bad/ugly, etc.)" \
        dnf -y group install multimedia --setopt=install_weak_deps=False \
        --exclude=PackageKit-gstreamer-plugin

    step "Extra codec bits" dnf -y install \
        libavcodec-freeworld gstreamer1-plugins-{bad-free,good,base} \
        gstreamer1-plugin-openh264 mozilla-openh264 lame\*

    if has_amd_gpu; then
        step "AMD: VA-API/VDPAU freeworld drivers" bash -c '
            dnf -y swap mesa-va-drivers mesa-va-drivers-freeworld;
            dnf -y swap mesa-vdpau-drivers mesa-vdpau-drivers-freeworld || true'
    fi
    if has_intel_gpu; then
        step "Intel: media driver" dnf -y install intel-media-driver
    fi
    if has_nvidia_gpu; then
        step_soft "NVIDIA: VA-API bridge" dnf -y install nvidia-vaapi-driver
    fi
}

section_nvidia() {
    local do_nvidia="no"
    case "$FORCE_NVIDIA" in
        yes) do_nvidia="yes" ;;
        no)  do_nvidia="no" ;;
        *)   has_nvidia_gpu && do_nvidia="yes" ;;
    esac

    if [[ "$do_nvidia" != "yes" ]]; then
        header "NVIDIA — skipped (no NVIDIA GPU detected or --no-nvidia)"
        return
    fi

    header "NVIDIA — proprietary driver (akmod), CUDA/NVENC, Secure Boot signing"

    # Any failed step from here on (signing tooling, key, driver, kmod build)
    # leaves a machine that may not boot to a working display, so count them
    # all from the very first one, not only the build.
    local failed_before=${#FAILED_STEPS[@]}

    # Every package of a legacy branch must carry the same suffix. A mixed set
    # (akmod-nvidia-580xx with a current xorg-x11-drv-nvidia) installs cleanly
    # and then fails to load, which looks identical to a build failure.
    local branch suffix=""
    branch=$(nvidia_branch)
    if [[ -n "$branch" ]]; then
        suffix="-$branch"
        warn "This GPU predates the current driver branch — using legacy $branch"
        warn "Open kernel modules need Turing or newer, so they stay off here."
    fi

    # Secure Boot: generate & enroll a MOK so signed kernel modules load.
    # Critical on dual-boot machines where Secure Boot stays ON for Windows 11.
    # mokutil has to be INSTALLED before it can be trusted to answer. It is not
    # present on every Fedora variant, and "command not found" is swallowed by
    # 2>/dev/null, so a missing binary reads exactly like "Secure Boot is off".
    # Get that backwards and MOK enrollment is skipped silently — the driver
    # installs, the unsigned module is refused at boot, and the machine comes up
    # to a black screen. Install first, ask afterwards.
    step "Module signing tooling" dnf -y install kmodtool akmods mokutil openssl

    if mokutil --sb-state 2>/dev/null | grep -qi "enabled"; then
        warn "Secure Boot is ENABLED — setting up module signing key"
        if [[ ! -f /etc/pki/akmods/certs/public_key.der ]]; then
            step "Generate signing key (kmodgenca)" kmodgenca -a
            if [[ ! -f /etc/pki/akmods/certs/public_key.der ]]; then
                err "Signing key generation failed — the kmod will not match Secure Boot"
                err "and would leave the machine on a black screen. Aborting NVIDIA section."
                FAILED_STEPS+=("NVIDIA signing key (kmodgenca) failed — driver left unsigned")
                REBOOT_BLOCKED=1
                return
            fi
            warn "Enrolling MOK key — you will be asked to CREATE A PASSWORD."
            warn "On next reboot, a blue 'MOK Manager' screen appears:"
            warn "  Enroll MOK → Continue → Yes → enter that password → reboot."
            mokutil --import /etc/pki/akmods/certs/public_key.der || {
                FAILED_STEPS+=("MOK import — run manually: mokutil --import /etc/pki/akmods/certs/public_key.der")
                REBOOT_BLOCKED=1
            }
        else
            ok "Signing key already exists (enrolled previously or pending)"
        fi
    fi

    step "Install NVIDIA driver (akmod) + CUDA/NVENC support" dnf -y install \
        "akmod-nvidia${suffix}" "xorg-x11-drv-nvidia${suffix}-cuda"

    # The settings GUI ships as a dependency today, but it is branch-suffixed
    # too — naming it keeps a legacy install from pulling the current-branch one.
    step_soft "NVIDIA settings GUI" dnf -y install "nvidia-settings${suffix}"

    # RPM Fusion builds open modules by default since the R595 move, so this is
    # a no-op on an up-to-date box and a fallback on an older one. Current
    # branch only: open modules do not support Maxwell/Pascal/Volta.
    if [[ -z "$branch" ]] &&
       ! grep -q "kmod_nvidia_open" /etc/rpm/macros.nvidia-kmod 2>/dev/null; then
        echo '%_with_kmod_nvidia_open 1' > /etc/rpm/macros.nvidia-kmod
        ok "Open kernel modules pinned on (required for RTX 50-series)"
    fi

    local target_kernel
    if ! target_kernel=$(newest_kernel); then
        err "Cannot identify the newest installed kernel; refusing to prepare NVIDIA for reboot."
        FAILED_STEPS+=("NVIDIA target kernel detection")
        REBOOT_BLOCKED=1
        return
    fi
    log "Building kernel module for $target_kernel now (this takes a few minutes)..."
    # --force retries previously failed builds; --rebuild would force a costly
    # rebuild even when the module is already current.
    step "Build NVIDIA kmod ($target_kernel)" akmods --force --kernels "$target_kernel"
    if (( ${#FAILED_STEPS[@]} > failed_before )); then
        REBOOT_BLOCKED=1
        return
    fi

    warn "Do NOT reboot until the module is built. Verify with:"
    warn "    modinfo -k $target_kernel -F version nvidia"
    warn "If it prints a version number, you are safe to reboot."
}

section_flatpak() {
    header "FLATPAK — Flathub (unfiltered)"

    step "Flatpak + Flathub (system-wide)" ensure_flatpak
    flatpak remote-modify flathub --no-filter --enable 2>/dev/null || true
    ok "Flathub enabled and unfiltered"
}

section_flatseal() {
    header "FLATSEAL — Flatpak permission manager"

    step "Flatpak + Flathub" ensure_flatpak
    step "Flatseal (Flatpak permission manager)" \
        flatpak install -y --noninteractive flathub com.github.tchx84.Flatseal
}

section_warehouse() {
    header "WAREHOUSE — Flatpak lifecycle manager"

    step "Flatpak + Flathub" ensure_flatpak
    step "Warehouse (Flatpak lifecycle: rollback, runtimes, user data)" \
        flatpak install -y --noninteractive flathub io.github.flattool.Warehouse
}

section_gearlever() {
    header "GEAR LEVER — AppImage integration and updates"

    step "Flatpak + Flathub" ensure_flatpak
    step "Gear Lever (AppImage integration & updates)" \
        flatpak install -y --noninteractive flathub it.mijorus.gearlever
}

section_extension-manager() {
    header "EXTENSION MANAGER — GNOME Shell extensions"

    if ! has_gnome; then
        ok "GNOME-only — skipped on this desktop"
        return
    fi
    step "Flatpak + Flathub" ensure_flatpak
    step "Extension Manager (GNOME extensions)" \
        flatpak install -y --noninteractive flathub com.mattjakeman.ExtensionManager
}

section_automount() {
    header "AUTOMOUNT — labeled internal drives ready at boot"

    # Bazzite solves this with ublue-os-media-automount. On package-based Fedora
    # there is no immutable image to protect, but editing /etc/fstab is still a
    # shared contract: one bad line can block boot. Keep Bazzite's safety filters
    # and mount through a oneshot unit with nofail instead, so a missing disk is
    # harmless and the drives are visible before the desktop starts.
    cat > /usr/local/bin/fedora-automount <<'FEDORA_AUTOMOUNT'
#!/usr/bin/env bash
# Mount labeled internal BTRFS/ext4 partitions that are neither already mounted
# nor declared in /etc/fstab. Adapted from Bazzite's ublue-os-media-automount.
set -u

fs_opts() {
    case "$1" in
        ext4)  printf '%s' 'defaults,noatime,errors=remount-ro,nofail,rw,users,exec,x-gvfs-show' ;;
        btrfs) printf '%s' 'defaults,noatime,lazytime,commit=120,discard=async,compress-force=zstd:1,space_cache=v2,nofail,rw,users,exec,x-gvfs-show' ;;
        *)     return 1 ;;
    esac
}

# findmnt -s reads fstab entries without requiring them to be mounted. Bazzite
# uses PARTUUIDs as the identity because device names can move between boots.
declare -A declared=()
while IFS= read -r partuuid; do
    [[ -n "$partuuid" ]] && declared["$partuuid"]=1
done < <(findmnt -s -n -o PARTUUID 2>/dev/null || true)

# lsblk -P emits KEY="value" pairs; pull one field without eval'ing device data.
field() {
    [[ $1 =~ (^|[[:space:]])$2=\"([^\"]*)\" ]] || return 1
    printf '%s' "${BASH_REMATCH[2]}"
}

while IFS= read -r line; do
    name=$(field "$line" NAME || true)
    fstype=$(field "$line" FSTYPE || true)
    type=$(field "$line" TYPE || true)
    hotplug=$(field "$line" HOTPLUG || true)
    mountpoints=$(field "$line" MOUNTPOINTS || true)
    label=$(field "$line" LABEL || true)
    partlabel=$(field "$line" PARTLABEL || true)
    partuuid=$(field "$line" PARTUUID || true)

    [[ "$type" == "part" ]] || continue
    base=${name##*/}
    [[ "$base" =~ ^(sd[a-z][0-9]+|nvme[0-9]+n[0-9]+p[0-9]+)$ ]] || continue
    opts=$(fs_opts "$fstype") || continue
    [[ -z "${declared[$partuuid]:-}" ]] || continue
    [[ -z "$mountpoints" ]] || continue
    [[ "$hotplug" != "1" ]] || continue
    [[ -n "$label" || -n "$partlabel" ]] || continue

    if ! systemd-mount --collect --no-block --options="$opts" "$name"; then
        echo "fedora-automount: failed to mount $name" >&2
    fi
done < <(lsblk -P -p -o NAME,FSTYPE,TYPE,HOTPLUG,MOUNTPOINTS,LABEL,PARTLABEL,PARTUUID 2>/dev/null || true)
FEDORA_AUTOMOUNT
    chmod +x /usr/local/bin/fedora-automount

    cat > /etc/systemd/system/fedora-automount.service <<'FEDORA_AUTOMOUNT_SVC'
[Unit]
Description=Mount labeled internal BTRFS/ext4 partitions
Documentation=man:systemd-mount(1)
After=local-fs.target
Wants=local-fs.target
ConditionPathExists=/usr/local/bin/fedora-automount

[Service]
Type=oneshot
ExecStart=/usr/local/bin/fedora-automount
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
FEDORA_AUTOMOUNT_SVC

    step "Enable automount at boot" bash -c \
        'systemctl daemon-reload && systemctl enable --now fedora-automount.service'

    ok "Labeled internal drives mount under /run/media/system/<LABEL> at boot"
}

section_gsconnect() {
    header "GSCONNECT — KDE Connect phone integration for GNOME"

    if ! has_gnome; then
        # Plasma already ships KDE Connect. The GNOME extension and the Plasma
        # daemon compete for the same ports, so installing both is a conflict.
        ok "No GNOME Shell detected — Plasma already provides KDE Connect; skipping"
        return 0
    fi

    # Fedora's package tracks gnome-shell releases and carries the SELinux
    # context; nautilus-gsconnect adds the "share with phone" action to Files.
    # The standalone kdeconnect daemon must NOT be installed alongside it.
    step "GSConnect extension + Nautilus integration" \
        dnf -y install gnome-shell-extension-gsconnect nautilus-gsconnect

    # A system extension is discovered by the Shell at login, and gsettings
    # needs the user's session bus. Failure is soft: Extension Manager can do
    # this by hand after the next login.
    local uid
    uid=$(id -u "$REAL_USER")
    if [[ -S "/run/user/$uid/bus" ]]; then
        step_soft "Enable GSConnect for $REAL_USER" \
            env XDG_RUNTIME_DIR="/run/user/$uid" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
            runuser -u "$REAL_USER" -- \
            gnome-extensions enable gsconnect@andyholmes.github.io
    else
        warn "No user session bus yet — log in again and enable GSConnect in Extension Manager"
    fi

    # Deliberately not changing firewall rules here: the safe zone depends on
    # the user's network. Give the exact command instead of opening a service
    # on a zone the script cannot identify reliably.
    warn "Pairing needs KDE Connect ports: sudo firewall-cmd --permanent --zone=home --add-service=kdeconnect && sudo firewall-cmd --reload (use your Wi-Fi zone)"
}

section_steam() {
    header "STEAM — Steam + steam-devices"

    step "Enable RPM Fusion Steam repo" bash -c \
        'dnf config-manager setopt rpmfusion-nonfree-steam.enabled=1 2>/dev/null ||
         dnf config-manager --set-enabled rpmfusion-nonfree-steam 2>/dev/null || true'

    step "Install Steam" dnf -y install steam steam-devices
}


# Upstream publishes a Fedora RPM on each GitHub release. Install that file
# from a private temporary directory, checking it against the SHA256SUMS of
# the same release before handing it to dnf.
install_latest_heronite_rpm() {
    local release url tmp rpm rc

    release=$(curl -fsSL "https://api.github.com/repos/RafaelGoulartB/Heronite/releases/latest") || return 1
    url=$(printf '%s' "$release" | grep -oE 'https://[^"]+\.x86_64\.rpm' | head -n1)
    [[ -n "$url" ]] || {
        err "no x86_64 Fedora RPM in the latest Heronite release"
        return 1
    }

    tmp=$(mktemp -d)
    rpm="$tmp/${url##*/}"
    if ! curl -fsSL "$url" -o "$rpm" ||
       ! curl -fsSL "${url%/*}/SHA256SUMS" -o "$tmp/SHA256SUMS" ||
       ! (cd "$tmp" && grep -E "  ${rpm##*/}$" SHA256SUMS | sha256sum -c -); then
        rm -rf "$tmp"
        return 1
    fi

    dnf -y install "$rpm"
    rc=$?
    rm -rf "$tmp"
    return "$rc"
}

section_heronite() {
    header "HERONITE — unified game library and launcher"

    # A file-based RPM install does not leave dnf managing future updates.
    step "Heronite (unified game library and launcher)" install_latest_heronite_rpm
    ok "$UPDATE_NOTICE"
}

section_snapper() {
    header "SNAPPER — Btrfs snapshots (rollback insurance)"

    if ! findmnt -n -o FSTYPE / | grep -q btrfs; then
        warn "Root filesystem is not Btrfs — skipping snapper"
        return
    fi

    # libdnf5-plugin-actions, not python3-dnf-plugin-snapper. The Python plugin
    # is a dnf4 hook: on Fedora 43+ it installs cleanly, dnf5 never loads it, and
    # every transaction then runs with no snapshot at all. An `||` fallback is
    # useless here because the install *succeeds* — the failure is silent, and a
    # silent failure is the one thing a rollback plan cannot have.
    step "Install snapper + dnf5 actions plugin" \
        dnf -y install snapper libdnf5-plugin-actions
    step_soft "Btrfs Assistant (GUI for snapshots/rollback)" \
        dnf -y install btrfs-assistant

    # The hooks are inert without the plugin that reads them.
    if rpm -q libdnf5-plugin-actions >/dev/null 2>&1; then
        ok "dnf5 actions plugin present — hooks fire on every transaction"
    else
        err "libdnf5-plugin-actions missing — no snapshots on dnf transactions"
        FAILED_STEPS+=("snapper: dnf5 actions plugin missing")
    fi

    if ! snapper list-configs 2>/dev/null | grep -q "^root"; then
        step "Create snapper config for /" snapper -c root create-config /
    fi
    if findmnt /home >/dev/null 2>&1 && findmnt -n -o FSTYPE /home | grep -q btrfs; then
        if ! snapper list-configs 2>/dev/null | grep -q "^home"; then
            step "Create snapper config for /home" snapper -c home create-config /home
        fi
    fi

    # Fedora ships the timeline timer enabled and the cleanup timer disabled.
    # Enabling only the first leaves hourly snapshots accumulating with nothing
    # to prune them, until they pin every block that ever changed.
    step "Enable snapshot timers" systemctl enable --now \
        snapper-timeline.timer snapper-cleanup.timer

    # ---- Snapshots on every dnf5 transaction ------------------------------
    # The actions plugin runs these at transaction hooks. The pre and post hooks
    # are separate processes with no shared state, so the pre snapshot number
    # travels through a marker file in /run (cleared on boot, which is correct:
    # a stale number would attach a post snapshot to the wrong pre).
    local pre=/usr/local/bin/dnf-snapper-pre
    local post=/usr/local/bin/dnf-snapper-post

    cat > "$pre" <<'SNPRE'
#!/bin/bash
# Managed by fedora-postinstall.sh — pre-transaction snapshot marker.
# Never block the package transaction: a broken hook must not stop a security
# update, so the status is swallowed and the post hook no-ops on an empty file.
desc="${SNAPPER_DESC:-dnf transaction}"
snapper -c root create -t pre -c number -p -d "$desc" \
    > /run/snapper-dnf-pre 2>/dev/null || true
SNPRE

    cat > "$post" <<'SNPOST'
#!/bin/bash
# Managed by fedora-postinstall.sh — post snapshot, linked to its pre.
[[ -s /run/snapper-dnf-pre ]] || exit 0
desc="${SNAPPER_DESC:-dnf transaction}"
snapper -c root create -t post -c number \
    --pre-number "$(cat /run/snapper-dnf-pre)" -d "$desc" >/dev/null 2>&1 || true
rm -f /run/snapper-dnf-pre
SNPOST
    chmod 0755 "$pre" "$post"

    # Field layout is callback:package_filter:direction:options:command. The
    # middle three stay empty so the hook fires on every transaction.
    install -d -m 0755 /etc/dnf/libdnf5-plugins/actions.d
    cat > /etc/dnf/libdnf5-plugins/actions.d/snapper.actions <<'SNACT'
# Managed by fedora-postinstall.sh — snapshot every dnf5 transaction.
pre_transaction::::/usr/local/bin/dnf-snapper-pre
post_transaction::::/usr/local/bin/dnf-snapper-post
SNACT
    ok "dnf5 pre/post snapshot hooks: /etc/dnf/libdnf5-plugins/actions.d/snapper.actions"

    # ---- Boot into a snapshot from GRUB -----------------------------------
    # Without a GRUB entry a snapshot is only reachable from a live USB, which
    # is exactly the situation that a broken update creates. grub-btrfs is not
    # in Fedora's repos; the COPR build is a noarch package, so the age of its
    # build number says nothing about whether it works here.
    if copr_enable_guarded kylegospo/grub-btrfs grub-btrfs &&
        dnf -y install grub-btrfs >>"$LOG_FILE" 2>&1; then
        ok "grub-btrfs installed"

        # The packaged grub-btrfs.path carries BindsTo=\x2esnapshots.mount, which
        # never exists on Fedora: snapper creates /.snapshots as a nested btrfs
        # subvolume, not a mount. The unit fails, and BindsTo cannot be reset
        # from a drop-in, so replace it with a plain path unit.
        systemctl disable --now grub-btrfs.path >>"$LOG_FILE" 2>&1 || true
        cat > /etc/systemd/system/grub-btrfs-watch.path <<'GRUBPATH'
[Unit]
Description=Watch /.snapshots and refresh the GRUB snapshot menu

[Path]
PathModified=/.snapshots
Unit=grub-btrfs.service

[Install]
WantedBy=multi-user.target
GRUBPATH
        step "Enable snapshot menu watcher" bash -c \
            'systemctl daemon-reload && systemctl enable --now grub-btrfs-watch.path'

        # Populate the submenu now instead of waiting for the next snapshot,
        # then fold it into grub.cfg. Fedora boots via BLS, so this file is not
        # rewritten by kernel updates and the submenu survives them.
        systemctl start grub-btrfs.service >>"$LOG_FILE" 2>&1 || true
        step "Regenerate GRUB with snapshot submenu" \
            grub2-mkconfig -o /boot/grub2/grub.cfg

        # Fedora hides the menu after a successful boot, so the submenu would be
        # invisible precisely when it is needed.
        grub2-editenv - unset menu_auto_hide >>"$LOG_FILE" 2>&1 || true

        if grep -qi 'snapshot' /boot/grub2/grub.cfg 2>/dev/null; then
            ok "GRUB snapshot submenu present at the boot menu"
        else
            err "GRUB snapshot submenu not found in /boot/grub2/grub.cfg"
            FAILED_STEPS+=("snapper: GRUB submenu not generated")
        fi
    else
        warn "grub-btrfs unavailable — snapshots will not appear in the GRUB menu"
        FAILED_STEPS+=("snapper: no GRUB entry — recovery needs a live USB")
    fi

    # ---- Prove the hook fires ---------------------------------------------
    # A snapshot that was never taken looks identical to one that was, until the
    # day it is needed. Run the hook pair once and require a linked result.
    local before after
    before=$(snapper -c root list 2>/dev/null | wc -l)
    SNAPPER_DESC="fedora-postinstall hook test" "$pre" >/dev/null 2>&1 || true
    SNAPPER_DESC="fedora-postinstall hook test" "$post" >/dev/null 2>&1 || true
    after=$(snapper -c root list 2>/dev/null | wc -l)
    if [[ "$after" -ge $((before + 2)) ]]; then
        ok "snapshot hook verified: pre/post pair created and linked"
    else
        err "snapshot hook produced no pre/post pair"
        FAILED_STEPS+=("snapper: dnf5 hook did not create snapshots")
    fi

    ok "Snapshots active. GUI: btrfs-assistant | CLI: snapper list"
    ok "Recovery: boot a snapshot from GRUB, then swap the 'root' subvolume"
    ok "Caveats: 'snapper rollback' is a no-op on Fedora; /boot (kernel) is not snapshotted"
}

section_vlc() {
    header "VLC — media player"

    # VLC lives in RPM Fusion free, so the section can run alone and enable it.
    if ! rpm -q rpmfusion-free-release >/dev/null 2>&1; then
        step "Enable RPM Fusion (free)" dnf -y install \
            "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VER}.noarch.rpm"
    fi
    step "VLC media player" dnf -y install vlc
}


section_aptx() {
    header "APT-X — aptX Bluetooth codec (PipeWire)"

    # Fedora cannot ship aptX: the codec is patent-encumbered, so the PipeWire
    # plugin lives in RPM Fusion. This section can run alone, so enable the
    # free repo here instead of assuming `base` ran first.
    if ! rpm -q rpmfusion-free-release >/dev/null 2>&1; then
        step "Enable RPM Fusion (free)" dnf -y install \
            "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${FEDORA_VER}.noarch.rpm"
    fi
    step "aptX Bluetooth codec (PipeWire)" dnf -y install pipewire-codec-aptx
}

section_easyeffects() {
    header "EASYEFFECTS — audio EQ + mic noise reduction"

    step "Flatpak + Flathub" ensure_flatpak
    step "EasyEffects (audio EQ + mic noise reduction via RNNoise)" \
        flatpak install -y --noninteractive flathub com.github.wwmm.easyeffects
}

section_streaming() {
    header "STREAMING — OBS Studio + virtual camera"

    # OBS stays NATIVE on purpose, even though upstream also ships a Flatpak.
    # The virtual camera below is a host kernel module, and third-party OBS
    # plugins expect the system plugin path — inside the sandbox both turn into
    # extension plumbing. This is the one place where "newer upstream build"
    # loses to integration; the creative section goes the other way.
    step "OBS Studio" dnf -y install obs-studio

    # Virtual camera for OBS (RPM Fusion akmod — auto-rebuilds per kernel)
    step "v4l2loopback (OBS virtual camera)" bash -c \
        'dnf -y install akmod-v4l2loopback v4l2loopback-utils ||
         dnf -y install akmod-v4l2loopback'

    ok "Virtual camera appears in OBS after next reboot (module builds like NVIDIA's)"
}

# Install Rust for the invoking user with rustup: the official installer drops
# rustc, cargo, rustfmt and clippy into ~/.cargo/bin (stable profile) and adds
# ~/.cargo/env to the shell rc. Keep it user-owned like nvm/OpenCode, and use
# the rustup proxy as the idempotency marker.
install_rust_user() {
    local bin

    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping Rust/rustup"
        FAILED_STEPS+=("rustup (no home directory for $REAL_USER)")
        return 0
    fi
    bin="$REAL_HOME/.cargo/bin"
    if [[ -x "$bin/rustup" ]]; then
        ok "Rust (rustup) already present"
        return 0
    fi

    step "Install Rust via rustup ($REAL_USER)" as_user \
        "curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | sh -s -- -y"
    if [[ ! -x "$bin/rustc" || ! -x "$bin/cargo" ]]; then
        err "rustup did not install rustc/cargo in $bin"
        FAILED_STEPS+=("Rust/rustup (rustc or cargo missing)")
        return 1
    fi
    ok "Rust $(as_user "'$bin/rustc' --version" 2>/dev/null) — cargo/rustfmt/clippy available"
}

# FVM v2 ships a standalone binary. Install it from the GitHub release with
# the API-published SHA-256 digest and link it into ~/.local/bin so it is on
# PATH like the other dev tools. Do not run upstream's installer here: it
# deletes legacy ~/.fvm_flutter installs. FVM does not include Flutter;
# `fvm install`/`fvm use` download the requested SDKs into ~/fvm on demand.
install_fvm_user() {
    local base bin link group arch suffix url sha tmp archive found version

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping FVM/Flutter"
        FAILED_STEPS+=("fvm (no home directory for $REAL_USER)")
        return 0
    fi
    base="$REAL_HOME/fvm"
    bin="$base/bin/fvm"
    link="$REAL_HOME/.local/bin/fvm"
    group=$(id -gn "$REAL_USER") || return 1

    if [[ -x "$bin" ]]; then
        install -d -o "$REAL_USER" -g "$group" -m 0755 "$REAL_HOME/.local/bin" || return 1
        ln -sfn "$bin" "$link" || return 1
        chown -h "$REAL_USER:$group" "$link" || return 1
        version=$(as_user "'$bin' --version" 2>/dev/null | head -n1 || true)
        if [[ -n "$version" ]]; then
            ok "FVM $version already present"
        else
            ok "FVM already present"
        fi
        return 0
    fi

    if [[ -e "$REAL_HOME/.fvm_flutter" ]]; then
        warn "Old FVM v1 directory found at $REAL_HOME/.fvm_flutter — left untouched; remove manually if unused: rm -rf '$REAL_HOME/.fvm_flutter'"
    fi

    case "$(uname -m)" in
        x86_64|amd64) arch=x64 ;;
        aarch64|arm64) arch=arm64 ;;
        riscv64) arch=riscv64 ;;
        *)  err "FVM: unsupported architecture $(uname -m)"
            FAILED_STEPS+=("FVM (unsupported architecture)")
            return 1 ;;
    esac
    suffix="-linux-${arch}.tar.gz"

    IFS=$'\t' read -r url sha < <(latest_github_asset "btwld/fvm" "$suffix") || true
    if [[ -z "$url" || -z "$sha" ]]; then
        err "Could not resolve the latest FVM release with SHA-256 for $suffix"
        FAILED_STEPS+=("FVM (release lookup failed)")
        return 1
    fi

    tmp=$(mktemp -d) || return 1
    archive="$tmp/fvm.tar.gz"
    if ! curl -fsSL "$url" -o "$archive" 2>/dev/null; then
        rm -rf "$tmp"
        err "Could not download FVM ($url)"
        FAILED_STEPS+=("FVM (download failed)")
        return 1
    fi
    if ! printf '%s  %s\n' "$sha" "$archive" | sha256sum -c - >/dev/null 2>&1; then
        rm -rf "$tmp"
        err "FVM download failed SHA-256 verification"
        FAILED_STEPS+=("FVM (checksum mismatch)")
        return 1
    fi
    if ! tar -xzf "$archive" -C "$tmp"; then
        rm -rf "$tmp"
        err "Could not extract the FVM archive"
        FAILED_STEPS+=("FVM (extract failed)")
        return 1
    fi
    found=$(find "$tmp" -type f -name fvm -print -quit 2>/dev/null || true)
    if [[ -z "$found" ]]; then
        rm -rf "$tmp"
        err "FVM archive did not contain the fvm binary"
        FAILED_STEPS+=("FVM (binary missing in archive)")
        return 1
    fi

    if ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$base/bin" "$REAL_HOME/.local/bin" ||
       ! install -o "$REAL_USER" -g "$group" -m 0755 "$found" "$bin" ||
       ! ln -sfn "$bin" "$link" ||
       ! chown -h "$REAL_USER:$group" "$link"; then
        rm -rf "$tmp"
        err "Could not install FVM into $bin"
        FAILED_STEPS+=("FVM (install failed)")
        return 1
    fi
    if [[ -f "$tmp/fvm/src/LICENSE" ]]; then
        install -o "$REAL_USER" -g "$group" -m 0644 \
            "$tmp/fvm/src/LICENSE" "$base/LICENSE" || true
    fi
    rm -rf "$tmp"

    version=$(as_user "'$bin' --version" 2>/dev/null | head -n1 || true)
    if [[ -z "$version" ]]; then
        err "FVM was installed to $bin but did not run"
        FAILED_STEPS+=("FVM (binary did not execute)")
        return 1
    fi
    ok "FVM $version — Flutter SDKs are downloaded on demand (fvm install <version>)"
}

# javm is a single static Java version-manager binary that installs JDKs from
# Temurin/Zulu/Corretto/etc. per project (.java-version), without touching the
# system Java. Install the latest GitHub release with its API-published
# SHA-256 digest into ~/.local/bin and wire the optional shell integration for
# the invoking user's shell.
install_javm_user() {
    local bin group arch suffix url sha tmp archive found version license

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping javm/Java"
        FAILED_STEPS+=("javm (no home directory for $REAL_USER)")
        return 0
    fi
    bin="$REAL_HOME/.local/bin/javm"
    group=$(id -gn "$REAL_USER") || return 1

    if [[ -x "$bin" ]]; then
        version=$(as_user "'$bin' --version" 2>/dev/null | head -n1 || true)
        if [[ -n "$version" ]]; then
            ok "javm $version already present"
        else
            ok "javm already present"
        fi
        return 0
    fi

    case "$(uname -m)" in
        x86_64|amd64) arch=x86_64 ;;
        aarch64|arm64) arch=arm64 ;;
        *)  err "javm: unsupported architecture $(uname -m)"
            FAILED_STEPS+=("javm (unsupported architecture)")
            return 1 ;;
    esac
    suffix="-linux-${arch}.tar.gz"

    IFS=$'\t' read -r url sha < <(latest_github_asset "felipebz/javm" "$suffix") || true
    if [[ -z "$url" || -z "$sha" ]]; then
        err "Could not resolve the latest javm release with SHA-256 for $suffix"
        FAILED_STEPS+=("javm (release lookup failed)")
        return 1
    fi

    tmp=$(mktemp -d) || return 1
    archive="$tmp/javm.tar.gz"
    if ! curl -fsSL "$url" -o "$archive" 2>/dev/null; then
        rm -rf "$tmp"
        err "Could not download javm ($url)"
        FAILED_STEPS+=("javm (download failed)")
        return 1
    fi
    if ! printf '%s  %s\n' "$sha" "$archive" | sha256sum -c - >/dev/null 2>&1; then
        rm -rf "$tmp"
        err "javm download failed SHA-256 verification"
        FAILED_STEPS+=("javm (checksum mismatch)")
        return 1
    fi
    if ! tar -xzf "$archive" -C "$tmp"; then
        rm -rf "$tmp"
        err "Could not extract the javm archive"
        FAILED_STEPS+=("javm (extract failed)")
        return 1
    fi
    found=$(find "$tmp" -type f -name javm -print -quit 2>/dev/null || true)
    if [[ -z "$found" ]]; then
        rm -rf "$tmp"
        err "javm archive did not contain the javm binary"
        FAILED_STEPS+=("javm (binary missing in archive)")
        return 1
    fi

    if ! install -d -o "$REAL_USER" -g "$group" -m 0755 \
           "$REAL_HOME/.local/bin" "$REAL_HOME/.local/share/doc/javm" ||
       ! install -o "$REAL_USER" -g "$group" -m 0755 "$found" "$bin"; then
        rm -rf "$tmp"
        err "Could not install javm into $bin"
        FAILED_STEPS+=("javm (install failed)")
        return 1
    fi
    license=$(find "$tmp" -maxdepth 2 -type f -iname 'LICENSE*' -print -quit 2>/dev/null || true)
    if [[ -n "$license" ]]; then
        install -o "$REAL_USER" -g "$group" -m 0644 \
            "$license" "$REAL_HOME/.local/share/doc/javm/" || true
    fi
    rm -rf "$tmp"

    version=$(as_user "'$bin' --version" 2>/dev/null | head -n1 || true)
    if [[ -z "$version" ]]; then
        err "javm was installed to $bin but did not run"
        FAILED_STEPS+=("javm (binary did not execute)")
        return 1
    fi
    ok "javm $version — install JDKs with: javm install 25 (or pin .java-version)"
}

configure_javm_shell() {
    local shell="${1:-}" rc dir line group

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        return 0
    fi
    if [[ -z "$shell" ]]; then
        shell=$(getent passwd "$REAL_USER" | cut -d: -f7)
    fi
    case "${shell##*/}" in
        bash) rc="$REAL_HOME/.bashrc"; line='eval "$(javm init bash)"' ;;
        zsh)  rc="$REAL_HOME/.zshrc";  line='eval "$(javm init zsh)"' ;;
        fish) rc="$REAL_HOME/.config/fish/config.fish"; line='javm init fish | source' ;;
        *)  warn "javm: shell ${shell:-unknown} not recognised — add 'javm init <shell>' to its config manually"
            return 0 ;;
    esac
    if [[ -f "$rc" ]] && grep -Fq 'javm init' "$rc"; then
        ok "javm shell integration already in $rc"
        return 0
    fi

    group=$(id -gn "$REAL_USER") || return 1
    dir=$(dirname "$rc")
    if [[ ! -d "$dir" ]] &&
       ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"; then
        err "Could not create $dir for javm shell integration"
        FAILED_STEPS+=("javm (shell integration failed)")
        return 1
    fi
    if [[ ! -e "$rc" ]] &&
       ! install -o "$REAL_USER" -g "$group" -m 0644 /dev/null "$rc"; then
        err "Could not create $rc for javm shell integration"
        FAILED_STEPS+=("javm (shell integration failed)")
        return 1
    fi
    if ! printf '\n# Java version manager (fedora-postinstall)\n%s\n' "$line" >> "$rc"; then
        err "Could not append javm shell integration to $rc"
        FAILED_STEPS+=("javm (shell integration failed)")
        return 1
    fi
    ok "javm shell integration added to $rc (open a new shell or reload it)"
}

section_cli-tools() {
    header "CLI TOOLS — git, gh, glab, build tools, shell utilities and fuzzy search"

    step "Core CLI dev tools" dnf -y install \
        git gh glab make gcc gcc-c++ zsh tmux jq ripgrep fd-find fzf

    # `script` (util-linux-script) records terminal sessions and is useful in
    # dev/debug workflows and PTY-based tests.
    step_soft "Terminal session recorder (script/util-linux-script)" \
        dnf -y install util-linux-script
}

section_podman() {
    header "PODMAN — rootless containers as Docker + Podman Desktop"

    # Desktop spins already ship Podman; this layer restores Docker parity for
    # tools that assume it: the docker CLI, Compose and the Docker API socket.
    if ! command -v podman >/dev/null 2>&1; then
        step "Install Podman" dnf -y install podman
    else
        ok "Podman already present"
    fi

    # podman-docker symlinks /usr/bin/docker → podman, so Dockerfiles, CI
    # scripts and IDEs that shell out to the docker CLI run unchanged.
    if ! command -v docker >/dev/null 2>&1; then
        step "Install podman-docker (docker → podman)" dnf -y install podman-docker
    else
        ok "docker command already available (podman-docker)"
    fi

    if [[ "$REAL_USER" != "root" ]]; then
        local uid
        uid=$(id -u "$REAL_USER")
        step "Enable rootless Podman socket (Docker API)" enable_podman_socket

        # Direct docker-compose invocations default to /var/run/docker.sock;
        # point them at the rootless Podman socket instead.
        if ! grep -q '^DOCKER_HOST=' /etc/environment; then
            step "Point DOCKER_HOST at the rootless Podman socket" \
                bash -c "echo 'DOCKER_HOST=unix:///run/user/$uid/podman/podman.sock' >> /etc/environment"
        else
            ok "DOCKER_HOST already set"
        fi
    fi

    # Docker Compose v2 — the reference Compose implementation — talks to the
    # Podman socket, so compose files get the full spec behaviour (gated
    # depends_on, --wait, profiles, deploy resources) against a Podman engine.
    # Image BUILD is the one gap in Podman's Docker-API: build with
    # `podman build` (or `docker build`) and use `up --no-build`.
    if [[ ! -x /usr/local/bin/docker-compose ]] || ! docker-compose version >/dev/null 2>&1; then
        step "Install docker-compose v2 (official static binary)" bash -c \
            'curl -fsSL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 -o /usr/local/bin/docker-compose && chmod +x /usr/local/bin/docker-compose'
    else
        ok "docker-compose v2 already in place"
    fi

    # Podman Desktop is the container GUI over the same rootless socket.
    step "Flatpak + Flathub" ensure_flatpak
    step "Podman Desktop (container GUI)" \
        flatpak install -y --noninteractive flathub io.podman_desktop.PodmanDesktop
}

section_nvm() {
    header "NVM — Node.js version manager + LTS"

    # Without a usable home, "$REAL_HOME/.nvm" collapses to "/.nvm" and nvm gets
    # installed into the filesystem root. Skip rather than make that mess.
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping nvm/Node"
        FAILED_STEPS+=("nvm (no home directory for $REAL_USER)")
    elif [[ ! -d "$REAL_HOME/.nvm" ]]; then
        step "Install nvm ($NVM_VERSION) for $REAL_USER" as_user \
            "curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/${NVM_VERSION}/install.sh | bash"
        step "Install latest LTS Node via nvm" as_user \
            "export NVM_DIR=\"$REAL_HOME/.nvm\"; . \"\$NVM_DIR/nvm.sh\"; nvm install --lts"
    else
        ok "nvm already installed for $REAL_USER"
    fi
}

section_uv() {
    header "UV — Python project/tool manager"
    step "uv (Python project/tool manager)" dnf -y install uv
}

section_go() {
    header "GO — Go toolchain"
    step "Go toolchain" dnf -y install golang
}

section_rust() {
    header "RUST — rustup (stable, rustfmt, clippy)"
    install_rust_user
}

# Append a marked snippet to the invoking user's shell config exactly once.
# Parent directories and a missing rc file are created user-owned so the user
# can keep editing them later.
append_shell_block() {
    local purpose="$1" marker="$2" rc="$3" snippet="$4" group dir

    if [[ -f "$rc" ]] && grep -Fq -- "$marker" "$rc"; then
        ok "$purpose shell setup already in $rc"
        return 0
    fi
    group=$(id -gn "$REAL_USER") || return 1
    dir=$(dirname "$rc")
    if [[ ! -d "$dir" ]] &&
       ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir"; then
        err "Could not create $dir for $purpose shell setup"
        FAILED_STEPS+=("$purpose (shell setup failed)")
        return 1
    fi
    if [[ ! -e "$rc" ]] &&
       ! install -o "$REAL_USER" -g "$group" -m 0644 /dev/null "$rc"; then
        err "Could not create $rc for $purpose shell setup"
        FAILED_STEPS+=("$purpose (shell setup failed)")
        return 1
    fi
    if ! printf '\n%s\n%s\n' "$marker" "$snippet" >> "$rc"; then
        err "Could not append $purpose shell setup to $rc"
        FAILED_STEPS+=("$purpose (shell setup failed)")
        return 1
    fi
    ok "$purpose shell setup added to $rc"
}

# FVM's `global` command links the default SDK at ~/fvm/default. Put its bin
# directory first on PATH so `flutter`/`dart` resolve through FVM instead of a
# stray second install; ~/.local/bin stays reachable for fvm/javm and friends.
configure_fvm_shell() {
    local shell="${1:-}" rc snippet

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        return 0
    fi
    if [[ -z "$shell" ]]; then
        shell=$(getent passwd "$REAL_USER" | cut -d: -f7)
    fi
    case "${shell##*/}" in
        bash) rc="$REAL_HOME/.bashrc"
              snippet='export PATH="$HOME/fvm/default/bin:$HOME/.local/bin:$PATH"' ;;
        zsh)  rc="$REAL_HOME/.zshrc"
              snippet='export PATH="$HOME/fvm/default/bin:$HOME/.local/bin:$PATH"' ;;
        fish) rc="$REAL_HOME/.config/fish/config.fish"
              snippet='set -gx PATH "$HOME/fvm/default/bin" "$HOME/.local/bin" $PATH' ;;
        *)    warn "FVM: shell ${shell:-unknown} not recognised — add '~/fvm/default/bin' and '~/.local/bin' to PATH manually"
              return 0 ;;
    esac
    append_shell_block "FVM" "# fvm shell setup (fedora-postinstall)" "$rc" "$snippet"
}

section_fvm() {
    header "FVM — Flutter Version Management"
    if install_fvm_user && [[ -n "${REAL_HOME:-}" && -d "$REAL_HOME" ]]; then
        configure_fvm_shell
        ok "Flutter SDK: run 'fvm install stable && fvm global stable' once, then 'fvm use <version>' per project (.fvmrc)"
        warn "Do not also install Flutter from snap/dnf or the VS Code installer — FVM is the single Flutter SDK manager"
    fi
}

install_javm_lts() {
    local bin selector

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        return 0
    fi
    bin="$REAL_HOME/.local/bin/javm"
    selector="temurin@${JAVA_LTS_VERSION}"
    if [[ ! -x "$bin" ]]; then
        err "javm is missing at $bin — cannot install Java LTS"
        FAILED_STEPS+=("javm LTS (javm missing)")
        return 1
    fi

    if as_user "'$bin' which '$selector'" >/dev/null 2>&1; then
        ok "Java LTS ($selector) already installed"
    else
        step "Install Java LTS ($selector) via javm" \
            as_user "'$bin' install '$selector'"
    fi
    if ! as_user "'$bin' which '$selector'" >/dev/null 2>&1; then
        err "Java LTS ($selector) is not installed after javm install"
        FAILED_STEPS+=("javm LTS ($selector) install failed")
        return 1
    fi

    step "Set Java LTS ($selector) as javm default" \
        as_user "'$bin' default '$selector'"
    ok "Java LTS ($selector) ready — new shells use it via javm default"
}

section_javm() {
    header "JAVM — Java/JDK version manager (current LTS)"
    if install_javm_user; then
        configure_javm_shell
        install_javm_lts
    fi
}

# Resolve a JDK for JVM tool sections (Android SDK, Kotlin): reuse javm's
# current LTS and install javm/JDK when the selected section runs on its own.
# Result is left in JAVM_LTS_HOME so log lines on stdout cannot contaminate it.
ensure_javm_lts_jdk() {
    local javm="$REAL_HOME/.local/bin/javm" jdk_home

    JAVM_LTS_HOME=""
    if [[ ! -x "$javm" ]]; then
        install_javm_user || return 1
    fi
    configure_javm_shell
    if ! as_user "'$javm' which 'temurin@${JAVA_LTS_VERSION}'" >/dev/null 2>&1; then
        install_javm_lts || return 1
    fi
    jdk_home=$(as_user "'$javm' which --home 'temurin@${JAVA_LTS_VERSION}'" 2>/dev/null | head -n1 || true)
    if [[ -z "$jdk_home" || ! -d "$jdk_home" ]]; then
        err "Could not resolve the javm LTS JDK (temurin@${JAVA_LTS_VERSION})"
        FAILED_STEPS+=("javm (JDK not found)")
        return 1
    fi
    JAVM_LTS_HOME="$jdk_home"
}

# Android SDK environment for bash/zsh/fish. Kept separate from javm so the
# shell rc order is explicit: JAVA_HOME comes from javm init, ANDROID_HOME here.
configure_android_shell() {
    local shell="${1:-}" rc snippet

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        return 0
    fi
    if [[ -z "$shell" ]]; then
        shell=$(getent passwd "$REAL_USER" | cut -d: -f7)
    fi
    case "${shell##*/}" in
        bash|zsh)
            if [[ "${shell##*/}" == bash ]]; then
                rc="$REAL_HOME/.bashrc"
            else
                rc="$REAL_HOME/.zshrc"
            fi
            snippet='export ANDROID_HOME="$HOME/Android/Sdk"; export PATH="$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"' ;;
        fish)
            rc="$REAL_HOME/.config/fish/config.fish"
            snippet='set -gx ANDROID_HOME "$HOME/Android/Sdk"; set -gx PATH "$ANDROID_HOME/cmdline-tools/latest/bin" "$ANDROID_HOME/platform-tools" $PATH' ;;
        *)
            warn "Android SDK: shell ${shell:-unknown} not recognised — set ANDROID_HOME=~/Android/Sdk and add its cmdline-tools/platform-tools bins to PATH manually"
            return 0 ;;
    esac
    append_shell_block "Android SDK" "# Android SDK environment (fedora-postinstall)" "$rc" "$snippet"
}

# Download the SDK command-line tools directly from Google (no Android Studio,
# no IDE). The release is pinned and SHA-256 verified, extracted into the
# user's own ~/Android/Sdk/cmdline-tools/latest and left unmodified.
install_android_cmdline_tools() {
    local base target url tmp archive found group

    base="$REAL_HOME/Android/Sdk"
    target="$base/cmdline-tools/latest"

    if [[ -x "$target/bin/sdkmanager" ]]; then
        ok "Android command-line tools already present at $target"
        return 0
    fi
    if [[ -e "$target" ]]; then
        err "Android command-line tools directory exists without bin/sdkmanager: $target — remove it manually and re-run"
        FAILED_STEPS+=("android-sdk (incomplete cmdline-tools)")
        return 1
    fi

    case "$(uname -m)" in
        x86_64|amd64) ;;
        *)  err "android-sdk: unsupported architecture $(uname -m) (Google's Linux command-line tools are x86_64 only)"
            FAILED_STEPS+=("android-sdk (unsupported architecture)")
            return 1 ;;
    esac

    url="https://dl.google.com/android/repository/commandlinetools-linux-${ANDROID_CMDLINE_TOOLS_VERSION}_latest.zip"
    tmp=$(mktemp -d) || return 1
    archive="$tmp/commandlinetools.zip"
    if ! curl -fsSL "$url" -o "$archive" 2>/dev/null; then
        rm -rf "$tmp"
        err "Could not download Android command-line tools ($url)"
        FAILED_STEPS+=("android-sdk (cmdline-tools download failed)")
        return 1
    fi
    if ! printf '%s  %s\n' "$ANDROID_CMDLINE_TOOLS_SHA256" "$archive" |
         sha256sum -c - >/dev/null 2>&1; then
        rm -rf "$tmp"
        err "Android command-line tools download failed SHA-256 verification"
        FAILED_STEPS+=("android-sdk (cmdline-tools checksum mismatch)")
        return 1
    fi
    if ! unzip -q "$archive" -d "$tmp/extract"; then
        rm -rf "$tmp"
        err "Could not extract Android command-line tools"
        FAILED_STEPS+=("android-sdk (cmdline-tools extract failed)")
        return 1
    fi
    found="$tmp/extract/cmdline-tools"
    if [[ ! -x "$found/bin/sdkmanager" ]]; then
        rm -rf "$tmp"
        err "Android command-line tools archive did not contain cmdline-tools/bin/sdkmanager"
        FAILED_STEPS+=("android-sdk (sdkmanager missing in archive)")
        return 1
    fi

    if ! group=$(id -gn "$REAL_USER") ||
       ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$base/cmdline-tools" "$target" ||
       ! cp -a "$found/." "$target/" ||
       ! chown -R "$REAL_USER:$group" "$target"; then
        rm -rf "$tmp"
        err "Could not install Android command-line tools into $target"
        FAILED_STEPS+=("android-sdk (cmdline-tools install failed)")
        return 1
    fi
    rm -rf "$tmp"
    ok "Android command-line tools $ANDROID_CMDLINE_TOOLS_VERSION installed at $target"
}

android_sdkmanager_accept() {
    local base="$1" jdk_home="$2" qbin qhome qbase qjdk

    printf -v qbin '%q' "$base/cmdline-tools/latest/bin/sdkmanager"
    printf -v qhome '%q' "$REAL_HOME"
    printf -v qbase '%q' "$base"
    printf -v qjdk '%q' "$jdk_home"
    as_user "export HOME=$qhome ANDROID_HOME=$qbase ANDROID_SDK_ROOT=$qbase JAVA_HOME=$qjdk; yes | $qbin --licenses >/dev/null"
}

android_sdkmanager_install() {
    local base="$1" jdk_home="$2" qbin qhome qbase qjdk args='' arg
    shift 2

    for arg in "$@"; do
        printf -v arg '%q' "$arg"
        args+=" $arg"
    done
    printf -v qbin '%q' "$base/cmdline-tools/latest/bin/sdkmanager"
    printf -v qhome '%q' "$REAL_HOME"
    printf -v qbase '%q' "$base"
    printf -v qjdk '%q' "$jdk_home"
    as_user "export HOME=$qhome ANDROID_HOME=$qbase ANDROID_SDK_ROOT=$qbase JAVA_HOME=$qjdk; $qbin --install$args >/dev/null"
}

# Install the minimal Android SDK Flutter needs for APK builds. No Android
# Studio: the command-line tools plus platform-tools, one platform and
# build-tools are all Flutter's Android toolchain requires. JDK uses javm (the
# current LTS), so the system Java stays untouched.
install_android_sdk_user() {
    local base jdk_home

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping Android SDK"
        FAILED_STEPS+=("android-sdk (no home directory for $REAL_USER)")
        return 0
    fi
    base="$REAL_HOME/Android/Sdk"

    install_android_cmdline_tools || return 1
    ensure_javm_lts_jdk || return 1
    jdk_home="$JAVM_LTS_HOME"

    step "Accept Android SDK licenses" \
        android_sdkmanager_accept "$base" "$jdk_home"
    step "Install Android SDK platform-tools, platforms;$ANDROID_SDK_PLATFORM and build-tools;$ANDROID_BUILD_TOOLS" \
        android_sdkmanager_install "$base" "$jdk_home" \
            "platform-tools" "platforms;$ANDROID_SDK_PLATFORM" "build-tools;$ANDROID_BUILD_TOOLS"
    if [[ ! -x "$base/platform-tools/adb" ]]; then
        err "Android SDK platform-tools (adb) missing after sdkmanager"
        FAILED_STEPS+=("android-sdk (platform-tools install failed)")
        return 1
    fi
    ok "Android SDK ready at $base — no Android Studio required"
}

section_android-sdk() {
    header "ANDROID SDK — command-line tools + platform/build-tools (no Android Studio)"
    step_soft "unzip (extract Android command-line tools)" dnf -y install unzip
    if install_android_sdk_user; then
        configure_android_shell
        ok "Flutter finds this SDK through ANDROID_HOME; run 'fvm flutter doctor' after 'fvm install stable'"
    else
        warn "Android SDK setup was incomplete — see failed steps above"
    fi
}

# Add ~/.local/bin to PATH only if the shell rc does not already reference it.
# FVM's setup adds it together with ~/fvm/default/bin, so this avoids putting a
# second .local/bin ahead of the FVM SDK path when both sections are selected.
configure_local_bin_shell() {
    local label="$1" marker_name="$2" shell="${3:-}" rc snippet

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        return 0
    fi
    if [[ -z "$shell" ]]; then
        shell=$(getent passwd "$REAL_USER" | cut -d: -f7)
    fi
    case "${shell##*/}" in
        bash) rc="$REAL_HOME/.bashrc"
              snippet='export PATH="$HOME/.local/bin:$PATH"' ;;
        zsh)  rc="$REAL_HOME/.zshrc"
              snippet='export PATH="$HOME/.local/bin:$PATH"' ;;
        fish) rc="$REAL_HOME/.config/fish/config.fish"
              snippet='set -gx PATH "$HOME/.local/bin" $PATH' ;;
        *)    warn "$label: shell ${shell:-unknown} not recognised — add '~/.local/bin' to PATH manually"
              return 0 ;;
    esac
    if [[ -f "$rc" ]] && grep -Fq -- '$HOME/.local/bin' "$rc"; then
        ok "$label ~/.local/bin already on PATH in $rc"
        return 0
    fi
    append_shell_block "$label" "# $marker_name shell setup (fedora-postinstall)" "$rc" "$snippet"
}

configure_kotlin_shell() {
    configure_local_bin_shell "Kotlin" kotlin "${1:-}"
}

configure_deskdive_shell() {
    configure_local_bin_shell "DeskDive" deskdive "${1:-}"
}

# Install the official Kotlin command-line compiler (kotlinc/kotlin) from
# JetBrains' latest GitHub release with the API-published SHA-256. The JDK is
# javm's current LTS; Gradle projects use their own wrapper, so no global
# Gradle is installed. A pre-existing RPM/SDKMAN Kotlin is only warned about.
install_kotlin_user() {
    local bin_dir="$REAL_HOME/.local/bin" opt_root="$REAL_HOME/.local/opt" opt
    local url sha tmp archive found group staging jdk_home version qjdk qkotlinc

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping Kotlin"
        FAILED_STEPS+=("kotlin (no home directory for $REAL_USER)")
        return 0
    fi
    opt="$opt_root/kotlinc"

    if rpm -q kotlin >/dev/null 2>&1; then
        warn "Old Kotlin RPM found — left untouched; remove manually if unused: sudo dnf remove kotlin"
    fi
    if [[ -d "$REAL_HOME/.sdkman/candidates/kotlin" ]]; then
        warn "Old SDKMAN Kotlin directory found at $REAL_HOME/.sdkman/candidates/kotlin — left untouched; remove manually if unused: rm -rf '$REAL_HOME/.sdkman/candidates/kotlin'"
    fi

    ensure_javm_lts_jdk || return 1
    jdk_home="$JAVM_LTS_HOME"

    IFS=$'\t' read -r url sha < <(latest_github_asset "JetBrains/kotlin" "kotlin-compiler-[0-9]*.zip" || true)
    if [[ -z "$url" || -z "$sha" ]]; then
        err "Could not resolve the latest Kotlin compiler release with SHA-256"
        FAILED_STEPS+=("kotlin (release lookup failed)")
        return 1
    fi

    tmp=$(mktemp -d) || return 1
    archive="$tmp/${url##*/}"
    if ! curl -fsSL "$url" -o "$archive" 2>/dev/null; then
        rm -rf "$tmp"
        err "Could not download Kotlin compiler ($url)"
        FAILED_STEPS+=("kotlin (download failed)")
        return 1
    fi
    if ! printf '%s  %s\n' "$sha" "$archive" | sha256sum -c - >/dev/null 2>&1; then
        rm -rf "$tmp"
        err "Kotlin compiler download failed SHA-256 verification"
        FAILED_STEPS+=("kotlin (checksum mismatch)")
        return 1
    fi
    if ! unzip -q "$archive" -d "$tmp/extract"; then
        rm -rf "$tmp"
        err "Could not extract the Kotlin compiler"
        FAILED_STEPS+=("kotlin (extract failed)")
        return 1
    fi
    found="$tmp/extract/kotlinc"
    if [[ ! -x "$found/bin/kotlinc" || ! -x "$found/bin/kotlin" ]]; then
        rm -rf "$tmp"
        err "Kotlin compiler archive did not contain kotlinc/bin/kotlinc and kotlinc/bin/kotlin"
        FAILED_STEPS+=("kotlin (compiler binary missing in archive)")
        return 1
    fi

    group=$(id -gn "$REAL_USER") || { rm -rf "$tmp"; return 1; }
    staging="$opt_root/.kotlinc.new.$$"
    if ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$opt_root" "$bin_dir" ||
       ! rm -rf "$staging" ||
       ! cp -a "$found" "$staging" ||
       ! chown -R "$REAL_USER:$group" "$staging" ||
       ! rm -rf "$opt" ||
       ! mv "$staging" "$opt" ||
       ! ln -sfn "$opt/bin/kotlinc" "$bin_dir/kotlinc" ||
       ! ln -sfn "$opt/bin/kotlin" "$bin_dir/kotlin" ||
       ! chown -h "$REAL_USER:$group" "$bin_dir/kotlinc" "$bin_dir/kotlin"; then
        rm -rf "$tmp" "$staging"
        err "Could not install the Kotlin compiler into $opt"
        FAILED_STEPS+=("kotlin (install failed)")
        return 1
    fi
    rm -rf "$tmp"

    printf -v qjdk '%q' "$jdk_home"
    printf -v qkotlinc '%q' "$bin_dir/kotlinc"
    version=$(as_user "export JAVA_HOME=$qjdk; export PATH=\"\$JAVA_HOME/bin:\$PATH\"; $qkotlinc -version 2>&1" 2>/dev/null | head -n1 || true)
    if [[ -z "$version" ]]; then
        err "Kotlin compiler installed to $opt but did not run"
        FAILED_STEPS+=("kotlin (compiler did not execute)")
        return 1
    fi
    ok "Kotlin $version — kotlinc/kotlin linked in $bin_dir"
    ok "Use the Kotlin by JetBrains extension in VS Code or IntelliJ IDEA; Gradle projects use their own ./gradlew"
    ok "Kotlin compiler update: re-run the kotlin section (update-all does not replace it)"
}

section_kotlin() {
    header "KOTLIN — JDK via javm + command-line compiler (kotlinc/kotlin)"
    step_soft "unzip (extract Kotlin compiler)" dnf -y install unzip
    if install_kotlin_user; then
        configure_kotlin_shell
        ok "Try: kotlinc -version; Gradle projects run ./gradlew without a system Gradle"
    else
        warn "Kotlin setup was incomplete — see failed steps above"
    fi
}

# DeskDive: native Rust AI desktop control with local safety gates and MCP.
# Upstream publishes per-arch Linux tarballs with SHA-256 digests on GitHub.
# Install the single binary user-owned (and keep its licenses); do not write
# model provider config, API keys or coding-agent MCP entries automatically.
install_deskdive_user() {
    local arch suffix url sha tmp archive bin doc group version

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping DeskDive"
        FAILED_STEPS+=("deskdive (no home directory for $REAL_USER)")
        return 0
    fi
    case "$(uname -m)" in
        x86_64|amd64) arch=x86_64 ;;
        aarch64|arm64) arch=aarch64 ;;
        *)  err "deskdive: unsupported architecture $(uname -m)"
            FAILED_STEPS+=("deskdive (unsupported architecture)")
            return 1 ;;
    esac
    suffix="deskdive-${arch}-unknown-linux-gnu.tar.gz"

    IFS=$'\t' read -r url sha < <(latest_github_asset "lymvista/DeskDive" "$suffix" || true)
    if [[ -z "$url" || -z "$sha" ]]; then
        err "Could not resolve the latest DeskDive release with SHA-256 for $suffix"
        FAILED_STEPS+=("deskdive (release lookup failed)")
        return 1
    fi

    tmp=$(mktemp -d) || return 1
    archive="$tmp/$suffix"
    if ! curl -fsSL "$url" -o "$archive" 2>/dev/null; then
        rm -rf "$tmp"
        err "Could not download DeskDive ($url)"
        FAILED_STEPS+=("deskdive (download failed)")
        return 1
    fi
    if ! printf '%s  %s\n' "$sha" "$archive" | sha256sum -c - >/dev/null 2>&1; then
        rm -rf "$tmp"
        err "DeskDive download failed SHA-256 verification"
        FAILED_STEPS+=("deskdive (checksum mismatch)")
        return 1
    fi
    if ! mkdir -p "$tmp/extract" || ! tar -xzf "$archive" -C "$tmp/extract" 2>/dev/null; then
        rm -rf "$tmp"
        err "Could not extract the DeskDive archive"
        FAILED_STEPS+=("deskdive (extract failed)")
        return 1
    fi
    if [[ ! -x "$tmp/extract/deskdive" ]]; then
        rm -rf "$tmp"
        err "DeskDive archive did not contain a deskdive executable"
        FAILED_STEPS+=("deskdive (binary missing in archive)")
        return 1
    fi

    bin="$REAL_HOME/.local/bin"
    doc="$REAL_HOME/.local/share/doc/deskdive"
    if ! group=$(id -gn "$REAL_USER") ||
       ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$bin" "$doc" ||
       ! install -o "$REAL_USER" -g "$group" -m 0755 "$tmp/extract/deskdive" "$bin/deskdive"; then
        rm -rf "$tmp"
        err "Could not install DeskDive into $bin"
        FAILED_STEPS+=("deskdive (install failed)")
        return 1
    fi

    local license
    for license in LICENSE-MIT LICENSE-APACHE NOTICE; do
        if [[ -f "$tmp/extract/$license" ]]; then
            install -o "$REAL_USER" -g "$group" -m 0644 \
                "$tmp/extract/$license" "$doc/$license" || true
        fi
    done
    rm -rf "$tmp"

    version=$(as_user "'$bin/deskdive' --version" 2>/dev/null | head -n1 || true)
    if [[ -z "$version" ]]; then
        err "DeskDive was installed to $bin/deskdive but did not run"
        FAILED_STEPS+=("deskdive (binary did not execute)")
        return 1
    fi
    ok "DeskDive $version — installed at $bin/deskdive"
    ok "Run 'deskdive doctor' to check capture, display server and optional audio/ffmpeg tools"
    ok "Agent registration is explicit: 'deskdive connect opencode' (also claude-code, codex, cursor); existing config is preserved"
    ok "DeskDive updates: re-run the deskdive section (update-all does not replace it)"
}

section_deskdive() {
    header "DESKDIVE — native AI desktop control (MCP, X11/Wayland, local safety gates)"
    if install_deskdive_user; then
        configure_deskdive_shell
        if [[ -x "$REAL_HOME/.local/bin/deskdive" ]] && has_kde; then
            step "Register DeskDive KDE KWin desktop entry" \
                as_user "HOME='$REAL_HOME' XDG_DATA_HOME='$REAL_HOME/.local/share' '$REAL_HOME/.local/bin/deskdive' register --overwrite"
        fi
        warn "DeskDive can observe the screen and control mouse/keyboard for an AI model; keep its physical takeover, Stop and local Confirm gates enabled"
    else
        warn "DeskDive setup was incomplete — see failed steps above"
    fi
}

section_vscode() {
    header "VS CODE — Visual Studio Code"

    if ! command -v code >/dev/null 2>&1; then
        step "Import Microsoft GPG key" \
            rpm --import https://packages.microsoft.com/keys/microsoft.asc
        if [[ ! -f /etc/yum.repos.d/vscode.repo ]]; then
            cat > /etc/yum.repos.d/vscode.repo <<'REPO'
[code]
name=Visual Studio Code
baseurl=https://packages.microsoft.com/yumrepos/vscode
enabled=1
gpgcheck=1
gpgkey=https://packages.microsoft.com/keys/microsoft.asc
REPO
            ok "VS Code repo added"
        fi
        step "Install VS Code" dnf -y install code
    else
        ok "VS Code already present"
    fi
}

section_dbeaver() {
    header "DBEAVER — database IDE"
    step "Flatpak + Flathub" ensure_flatpak
    step "DBeaver Community (database IDE)" \
        flatpak install -y --noninteractive flathub io.dbeaver.DBeaverCommunity
}

section_orca() {
    header "ORCA — Agent Development Environment"

    # Desktop ADE from stablyai for running coding agents (Claude Code, Codex,
    # Gemini, ...) in parallel worktrees. Linux ships the CLI as 'orca-ide' — a
    # name chosen upstream so it cannot collide with the GNOME screen reader at
    # /usr/bin/orca. Installed from a static .rpm pulled from GitHub Releases:
    # no vendor repository, so nothing breaks the next dnf system-upgrade.
    if ! command -v orca-ide >/dev/null 2>&1; then
        step "Download Orca .rpm (latest release)" bash -c \
            'url=$(curl -fsSL "https://api.github.com/repos/stablyai/orca/releases/latest" | grep -o "https://[^\"]*\.x86_64\.rpm" | head -n1); [[ -n "$url" ]] || { echo "no x86_64 .rpm asset in the latest Orca release"; exit 1; }; curl -fsSL "$url" -o /tmp/orca-ide.rpm'
        step "Install Orca (ADE + orca-ide CLI)" dnf -y install /tmp/orca-ide.rpm
    else
        ok "Orca already present"
    fi
}

section_opencode() {
    header "OPENCODE 2 — terminal AI coding agent"

    # The V2 installer from opencode.ai drops a static binary in ~/.opencode/bin
    # and wires it into the shell rc of the real user — config and API keys
    # belong in their home. V1 and V2 share that path, so the upgrade decision
    # reads the installed major version instead of testing for the binary. Like
    # nvm, skip quietly when there is no usable home.
    local opencode_major=""
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping OpenCode"
        FAILED_STEPS+=("opencode (no home directory for $REAL_USER)")
    else
        opencode_major=$(opencode_major_version)
        if [[ -n "$opencode_major" ]] && (( opencode_major >= 2 )); then
            ok "OpenCode $opencode_major already present"
        else
            step "Install OpenCode 2 ($REAL_USER)" as_user \
                "curl -fsSL https://opencode.ai/v2/install | bash"
            opencode_major=$(opencode_major_version)
            if [[ -n "$opencode_major" ]] && (( opencode_major < 2 )); then
                err "OpenCode $opencode_major is still V1 — the V2 installer did not take effect"
                FAILED_STEPS+=("OpenCode 2 (installer produced $opencode_major)")
            fi
        fi
    fi
}

section_claude() {
    header "CLAUDE — Claude Code CLI"

    local bin="$REAL_HOME/.local/bin/claude"
    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping Claude Code"
        FAILED_STEPS+=("claude (no home directory for $REAL_USER)")
        return
    fi
    if [[ -x "$bin" ]]; then
        ok "Claude Code already present: $(as_user "'$bin' --version" 2>/dev/null | head -n1)"
        return
    fi
    step "Install Claude Code ($REAL_USER)" as_user \
        "curl -fsSL https://claude.ai/install.sh | bash"
    if [[ -x "$bin" ]]; then
        ok "Claude Code: $(as_user "'$bin' --version" 2>/dev/null | head -n1)"
    else
        err "Claude Code did not install its launcher at $bin"
        FAILED_STEPS+=("Claude Code (launcher missing)")
    fi
}

section_codex() {
    header "CODEX — OpenAI Codex CLI"

    local bin="$REAL_HOME/.local/bin/codex"
    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping Codex CLI"
        FAILED_STEPS+=("codex (no home directory for $REAL_USER)")
        return
    fi
    # Codex's Linux sandbox uses bubblewrap.
    step "Codex sandbox prerequisite (bubblewrap)" dnf -y install bubblewrap
    if [[ -x "$bin" ]]; then
        ok "Codex CLI already present: $(as_user "'$bin' --version" 2>/dev/null | head -n1)"
        return
    fi
    step "Install Codex CLI ($REAL_USER)" as_user \
        "curl -fsSL https://chatgpt.com/codex/install.sh | CODEX_NON_INTERACTIVE=1 sh"
    if [[ -x "$bin" ]]; then
        ok "Codex CLI: $(as_user "'$bin' --version" 2>/dev/null | head -n1)"
    else
        err "Codex CLI did not install its launcher at $bin"
        FAILED_STEPS+=("Codex CLI (launcher missing)")
    fi
}

# CLI-Anything publishes OpenCode slash commands as Markdown files, with
# HARNESS.md as the shared methodology they all reference. Follow the project's
# own install layout instead of cloning the whole monorepo: OpenCode 2 reads
# commands/, while older builds used command/. Install them owned by the real
# user so the files stay editable without sudo.
install_cli_anything_opencode_commands() {
    local base="https://raw.githubusercontent.com/HKUDS/CLI-Anything/main"
    local dir="$REAL_HOME/.config/opencode/commands"
    local group tmp f
    group=$(id -gn "$REAL_USER") || return 1

    if [[ -d "$REAL_HOME/.config/opencode/command" && ! -d "$dir" ]]; then
        dir="$REAL_HOME/.config/opencode/command"
    fi

    tmp=$(mktemp -d) || return 1
    for f in cli-anything.md cli-anything-refine.md cli-anything-test.md \
             cli-anything-validate.md cli-anything-list.md; do
        if ! curl -fsSL "$base/opencode-commands/$f" -o "$tmp/$f"; then
            rm -rf "$tmp"
            return 1
        fi
    done
    if ! curl -fsSL "$base/cli-anything-plugin/HARNESS.md" -o "$tmp/HARNESS.md"; then
        rm -rf "$tmp"
        return 1
    fi

    if ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir" ||
       ! install -o "$REAL_USER" -g "$group" -m 0644 "$tmp"/*.md "$dir"/; then
        rm -rf "$tmp"
        return 1
    fi
    rm -rf "$tmp"
}

section_cli-anything() {
    header "CLI-ANYTHING — agent-native CLIs for GUI apps (+ OpenCode commands)"

    # CLI-Hub is a Python package installed per-user with uv, so it never needs
    # root after this section and never touches the system Python. The section
    # can run alone (--only cli-anything), so fetch uv when dev did not.
    if ! command -v uv >/dev/null 2>&1; then
        step "uv (Python tool manager)" dnf -y install uv
        if ! command -v uv >/dev/null 2>&1; then
            warn "uv is still unavailable — skipping CLI-Hub"
            FAILED_STEPS+=("cli-anything (uv missing)")
            return
        fi
    fi

    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping CLI-Hub and OpenCode commands"
        FAILED_STEPS+=("cli-anything (no home directory for $REAL_USER)")
        return
    fi

    step "CLI-Hub (cli-hub package manager)" as_user "uv tool install cli-anything-hub"
    step_soft "Add ~/.local/bin to $REAL_USER's PATH" as_user "uv tool update-shell"

    local cli_hub="$REAL_HOME/.local/bin/cli-hub"
    if [[ -x "$cli_hub" ]]; then
        ok "CLI-Hub: $cli_hub"
    else
        err "cli-hub is missing from ~/.local/bin — check 'uv tool list'"
        FAILED_STEPS+=("cli-anything (cli-hub did not install)")
    fi

    # The CLI-Hub registry is useful on its own; the slash commands only make
    # sense when OpenCode is installed, so do not pretend to wire an absent one.
    if [[ -n "$(opencode_major_version)" ]]; then
        step "OpenCode /cli-anything commands" install_cli_anything_opencode_commands
        ok "OpenCode commands: /cli-anything, /cli-anything-refine, /cli-anything-test,"
        ok "                   /cli-anything-validate, /cli-anything-list"
    else
        warn "OpenCode not found — skipped its /cli-anything commands (use --with dev)"
    fi

    ok "Browse: cli-hub list | search: cli-hub search <query> | install: cli-hub install <name>"
    ok "Each CLI wraps a real app, so install that app too (GIMP, Blender, LibreOffice…)."
    ok "Update the hub with: uv tool upgrade cli-anything-hub"
}

# --- agent-skills helpers -------------------------------------------------
# One owner per capability: Pocock covers TDD, debugging, review, domain
# modelling and handoff. superpowers is documented as an alternative, never
# installed alongside these, so two skills cannot fight over the same trigger.
# Selection is cumulative so every profile is self-contained: extras already
# contains core, full contains extras, and pipeline contains core. The pipeline
# list is deliberately separate from the public profiles. `implement-spec` is
# excluded from it: it requires one worktree per implementer subagent, and
# OpenCode 2 creates child sessions at the parent's location (the session
# `location` is ignored when `parentID` is set, and the subagent tool has no
# worktree input). `implement` and the spec/ticket skills work in one checkout.
AGENT_SKILLS_CORE=(grilling grill-with-docs domain-modeling codebase-design tdd \
                   diagnosing-bugs code-review handoff writing-for-agents)
AGENT_SKILLS_EXTRAS=(pr research prototype retro improve-codebase-architecture \
                     wait-what)
AGENT_SKILLS_OPTIONAL=(to-questionnaire wizard grill-me)
AGENT_SKILLS_PIPELINE=(to-spec to-tickets implement setup-matt-pocock-skills)
declare -A AGENT_SKILL_PATHS=(
    [grilling]="skills/productivity/grilling"
    [grill-with-docs]="skills/engineering/grill-with-docs"
    [domain-modeling]="skills/engineering/domain-modeling"
    [codebase-design]="skills/engineering/codebase-design"
    [tdd]="skills/engineering/tdd"
    [diagnosing-bugs]="skills/engineering/diagnosing-bugs"
    [code-review]="skills/engineering/code-review"
    [handoff]="skills/productivity/handoff"
    [writing-for-agents]="skills/productivity/writing-for-agents"
    [pr]="skills/engineering/pr"
    [research]="skills/engineering/research"
    [prototype]="skills/engineering/prototype"
    [retro]="skills/engineering/retro"
    [improve-codebase-architecture]="skills/engineering/improve-codebase-architecture"
    [wait-what]="skills/productivity/wait-what"
    [to-questionnaire]="skills/productivity/to-questionnaire"
    [wizard]="skills/engineering/wizard"
    [grill-me]="skills/productivity/grill-me"
    [to-spec]="skills/engineering/to-spec"
    [to-tickets]="skills/engineering/to-tickets"
    [implement]="skills/engineering/implement"
    [setup-matt-pocock-skills]="skills/engineering/setup-matt-pocock-skills"
)

agent_skills_profile_list() {
    case "$1" in
        core)     printf '%s\n' "${AGENT_SKILLS_CORE[@]}" ;;
        extras)   printf '%s\n' "${AGENT_SKILLS_CORE[@]}" "${AGENT_SKILLS_EXTRAS[@]}" ;;
        full)     printf '%s\n' "${AGENT_SKILLS_CORE[@]}" "${AGENT_SKILLS_EXTRAS[@]}" \
                                  "${AGENT_SKILLS_OPTIONAL[@]}" ;;
        pipeline) printf '%s\n' "${AGENT_SKILLS_CORE[@]}" "${AGENT_SKILLS_PIPELINE[@]}" ;;
        *) return 1 ;;
    esac
}

# Resolve the real user's config directory. XDG_CONFIG_HOME cannot be read from
# the script's own environment: this runs under sudo and sudo resets it, so ask
# the user's shell instead and only then fall back to ~/.config.
agent_config_home() {
    local home="$REAL_HOME" xdg=""
    [[ -n "$home" && -d "$home" ]] || return 1
    xdg=$(as_user 'printf %s "${XDG_CONFIG_HOME:-}"' 2>/dev/null || true)
    [[ "$xdg" == /* ]] || xdg=""
    printf '%s\n' "${xdg:-$home/.config}"
}

agent_skills_dir() {
    local cfg
    cfg=$(agent_config_home) || return 1
    printf '%s\n' "$cfg/opencode/skills"
}

agent_skills_state_dir() {
    local cfg
    cfg=$(agent_config_home) || return 1
    printf '%s\n' "$cfg/opencode/agent-skills"
}

claude_cli_bin() {
    if [[ -n "${REAL_HOME:-}" && -x "$REAL_HOME/.local/bin/claude" ]]; then
        printf '%s\n' "$REAL_HOME/.local/bin/claude"
    elif command -v claude >/dev/null 2>&1; then
        command -v claude
    fi
}

codex_cli_bin() {
    if [[ -n "${REAL_HOME:-}" && -x "$REAL_HOME/.local/bin/codex" ]]; then
        printf '%s\n' "$REAL_HOME/.local/bin/codex"
    elif command -v codex >/dev/null 2>&1; then
        command -v codex
    fi
}

claude_cli_present() {
    [[ -n "$(claude_cli_bin)" ]]
}

codex_cli_present() {
    [[ -n "$(codex_cli_bin)" ]]
}

agent_any_present() {
    local major
    major=$(opencode_major_version 2>/dev/null || true)
    [[ -n "$major" ]] && (( major >= 2 )) && return 0
    claude_cli_present || codex_cli_present
}

agent_hash_files() {
    local dir="$1" out="$2"
    ( cd "$dir" && find . -type f ! -name '.installed-from' -print0 |
        LC_ALL=C sort -z | xargs -0 -r sha256sum ) > "$out"
}

# A skill we installed is intact when every recorded file still matches and no
# extra file appeared. Extras matter: a generated helper beside SKILL.md is
# still an edit to a directory the user did not ask us to manage.
agent_skill_intact() {
    local dir="$1" hashes="$2" expected actual
    [[ -d "$dir" && -f "$hashes" ]] || return 1
    expected=$(wc -l < "$hashes")
    actual=$(find "$dir" -type f ! -name '.installed-from' | wc -l)
    [[ "$expected" -eq "$actual" ]] || return 1
    ( cd "$dir" && sha256sum --quiet -c "$hashes" ) >/dev/null 2>&1
}

write_agent_skills_manifest() {
    local state="$1" installed_at="$2" tmp="$1/manifest.json.tmp"
    local skill first_skill=1 first_file hash path

    {
        printf '{\n'
        printf '  "repo": "mattpocock/skills",\n'
        printf '  "tag": "%s",\n' "$POCOCK_SKILLS_VERSION"
        printf '  "commit": "%s",\n' "$POCOCK_SKILLS_COMMIT"
        printf '  "installed_at": "%s",\n' "$installed_at"
        printf '  "skills": {'
        # Every installed skill belongs in the manifest, not only the profile
        # selected on this run: installing extras after core must keep the core
        # hashes in the record.
        while IFS= read -r skill; do
            [[ -f "$state/hashes/$skill" ]] || continue
            if (( first_skill )); then printf '\n'; first_skill=0; else printf ',\n'; fi
            printf '    "%s": {\n      "files": {' "$skill"
            first_file=1
            while read -r hash path; do
                path=${path#./}
                if (( first_file )); then printf '\n'; first_file=0; else printf ',\n'; fi
                printf '        "%s": "%s"' "$path" "$hash"
            done < "$state/hashes/$skill"
            printf '\n      }\n    }'
        done < <(find "$state/hashes" -maxdepth 1 -type f -printf '%f\n' | LC_ALL=C sort)
        (( first_skill )) || printf '\n'
        printf '  }\n}\n'
    } > "$tmp" || return 1
    mv -f "$tmp" "$state/manifest.json"
}

# Codex discovers personal skills in ~/.agents/skills, Claude Code in
# ~/.claude/skills, and OpenCode reads its own ~/.config/opencode/skills first.
# Link each installed skill into both compatibility locations without ever
# overwriting a user-owned skill or symlink.
link_agent_skill_compat() {
    local skill="$1" src="$2" group="$3" root target
    for root in "$REAL_HOME/.agents/skills" "$REAL_HOME/.claude/skills"; do
        install -d -o "$REAL_USER" -g "$group" -m 0755 "$root" || return 1
        target="$root/$skill"
        if [[ -L "$target" ]]; then
            if [[ "$(readlink "$target")" != "$src" ]]; then
                warn "Skill link $target points elsewhere — left untouched"
            fi
        elif [[ -e "$target" ]]; then
            warn "Skill path $target already exists — left untouched"
        else
            ln -s "$src" "$target" || return 1
            chown -h "$REAL_USER:$group" "$target" || return 1
        fi
    done
}

install_agent_skills() {
    local profile="${1:-$AGENT_SKILLS_PROFILE}"
    local cfg dest state group tmp top skill src dst
    local missing=() changed=()
    local -a skills=()
    local installed_at

    if ! mapfile -t skills < <(agent_skills_profile_list "$profile") ||
       [[ ${#skills[@]} -eq 0 ]]; then
        err "Unknown agent-skills profile: $profile"
        return 1
    fi

    cfg=$(agent_config_home) || return 1
    dest="$cfg/opencode/skills"
    state="$cfg/opencode/agent-skills"
    group=$(id -gn "$REAL_USER") || return 1

    for skill in "${skills[@]}"; do
        if [[ ! -d "$dest/$skill" ]]; then
            missing+=("$skill")
        elif [[ -f "$state/hashes/$skill" ]] &&
             ! agent_skill_intact "$dest/$skill" "$state/hashes/$skill"; then
            changed+=("$skill")
        fi
    done

    if [[ ${#changed[@]} -gt 0 ]]; then
        warn "Locally modified skills left untouched: ${changed[*]}"
    fi

    # Nothing missing: do not download, and do not rewrite a manifest for
    # directories we did not create. Still make sure the Codex/Claude links exist.
    if [[ ${#missing[@]} -eq 0 ]]; then
        for skill in "${skills[@]}"; do
            if [[ -d "$dest/$skill" ]]; then
                link_agent_skill_compat "$skill" "$dest/$skill" "$group" || return 1
            fi
        done
        if [[ -f "$state/manifest.json" ]]; then
            ok "Curated skills already installed in $dest (OpenCode, Codex, Claude Code)"
        else
            ok "Skill directories already present in $dest (left untouched)"
        fi
        return 0
    fi

    tmp=$(mktemp -d) || return 1
    if ! curl -fsSL \
        "https://codeload.github.com/mattpocock/skills/tar.gz/$POCOCK_SKILLS_COMMIT" \
        -o "$tmp/skills.tar.gz"; then
        rm -rf "$tmp"
        return 1
    fi
    mkdir -p "$tmp/src"
    if ! tar -xzf "$tmp/skills.tar.gz" -C "$tmp/src"; then
        rm -rf "$tmp"
        return 1
    fi
    top="$tmp/src/skills-$POCOCK_SKILLS_COMMIT"

    # Refuse a truncated tarball before touching the destination. Every path in
    # the selected profile is part of the contract, auxiliary files included.
    for skill in "${skills[@]}"; do
        if [[ ! -f "$top/${AGENT_SKILL_PATHS[$skill]}/SKILL.md" ]]; then
            err "Pinned tarball is missing ${AGENT_SKILL_PATHS[$skill]}/SKILL.md"
            rm -rf "$tmp"
            return 1
        fi
    done

    if ! install -d -o "$REAL_USER" -g "$group" -m 0755 \
        "$dest" "$state" "$state/hashes" "$state/licenses"; then
        rm -rf "$tmp"
        return 1
    fi

    if [[ -f "$state/installed-at" ]]; then
        installed_at=$(<"$state/installed-at")
    else
        installed_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
        printf '%s\n' "$installed_at" > "$state/installed-at"
    fi

    for skill in "${missing[@]}"; do
        src="$top/${AGENT_SKILL_PATHS[$skill]}"
        dst="$dest/$skill"
        if ! install -d -o "$REAL_USER" -g "$group" -m 0755 "$dst" ||
           ! cp -a "$src/." "$dst/"; then
            rm -rf "$tmp"
            return 1
        fi
        # agents/ holds Codex metadata; OpenCode does not read it and the user
        # did not opt into a second harness's files.
        rm -rf "$dst/agents"
        find "$dst" -type d -exec chmod 0755 {} +
        find "$dst" -type f -exec chmod 0644 {} +
        find "$dst" -type f -name '*.sh' -exec chmod 0755 {} +
        chown -R "$REAL_USER:$group" "$dst" || { rm -rf "$tmp"; return 1; }

        agent_hash_files "$dst" "$state/hashes/$skill" || { rm -rf "$tmp"; return 1; }
        {
            printf 'repo=mattpocock/skills\n'
            printf 'tag=%s\n' "$POCOCK_SKILLS_VERSION"
            printf 'commit=%s\n' "$POCOCK_SKILLS_COMMIT"
            printf 'source=%s\n' "${AGENT_SKILL_PATHS[$skill]}"
            printf 'installed_at=%s\n' "$installed_at"
        } > "$dst/.installed-from" || { rm -rf "$tmp"; return 1; }
        chown "$REAL_USER:$group" "$dst/.installed-from" || { rm -rf "$tmp"; return 1; }
    done

    for skill in "${skills[@]}"; do
        if [[ -d "$dest/$skill" ]]; then
            link_agent_skill_compat "$skill" "$dest/$skill" "$group" || { rm -rf "$tmp"; return 1; }
        fi
    done

    if [[ -f "$top/LICENSE" ]]; then
        install -o "$REAL_USER" -g "$group" -m 0644 \
            "$top/LICENSE" "$state/licenses/LICENSE" || { rm -rf "$tmp"; return 1; }
    fi

    if ! write_agent_skills_manifest "$state" "$installed_at"; then
        rm -rf "$tmp"
        return 1
    fi
    chown -R "$REAL_USER:$group" "$state" || { rm -rf "$tmp"; return 1; }

    rm -rf "$tmp"
    ok "Installed ${#missing[@]} skill(s) into $dest (OpenCode, Codex, Claude Code; profile: $profile)"
}

# --- end agent-skills -----------------------------------------------------

# --- agent-guardrails helpers ---------------------------------------------
# Enumerated, not broad wildcards: *secret* and *credentials* would block
# legitimate code, tests and documentation. .env.example/.sample/.template stay
# readable because the agent needs them to know which variables exist.
AGENT_SECRET_GLOBS=(
    ".env" ".env.local" ".env.production" ".env.staging" ".env.development"
    "*.pem" "id_rsa*" "id_ed25519*"
    ".ssh/*" ".aws/*" ".gnupg/*" ".kube/config" ".docker/config.json"
    ".config/gh/*"
)
AGENT_PUBLIC_ENV=(".env.example" ".env.sample" ".env.template")

agent_guardrails_agents_md() {
    cat <<'AGENTSMD'
# Agent guardrails

## Proportionality

Work inline by default. Size a task by how well it is understood, how risky it is,
and whether it can be resumed from the diff alone. Never by file count or line count.
A mechanical change that touches many files can still be inline.
A small change to auth, payments, data schemas, or a public contract is high risk
and gets full rigor.

## Delegation needs a named reason

Delegate a writer only for one of these:
- real parallelism: two or more independent units with disjoint edit surfaces,
  each several minutes of work;
- context backstop: the parent session is close to its context limit;
- independent verification of a high-risk change (see below).

Without a named reason, work inline. Never delegate because of change size or cost.

## Independent verification (high risk only)

High risk means changes to database schemas or migrations, authentication or
authorization, payments, or public API contracts. For these, before committing,
run the `code-review` skill in a fresh context that has not seen the author's
reasoning, and make it read the diff against the spec or request and look for
edge cases.

## Spec by reference

When handing work to another agent, pass the spec by path, never paraphrased.
If there is no spec document, pass the user's request verbatim.

## Verification

Before claiming work is complete, run the repository's verification commands
and quote the output. Do not report success from memory.

## Parallel work

Use one `git worktree` per parallel writer. A worktree has no untracked files
(`.env`, `node_modules`, `.venv`): run the project's install step in it
(`uv sync`, `pnpm install`) and use a versioned `.env.test` with dummy values.
Never copy a real `.env`.

## Skills

Model-invoked (use when the task fits):
- core: `tdd`, `diagnosing-bugs`, `code-review`, `domain-modeling`,
  `codebase-design`, `grilling`, `writing-for-agents`.
- extras (only if installed): `pr`, `research`, `prototype`.
- optional (only if installed): `wizard`.

User-invoked (suggest, do not run on your own):
- core: `grill-with-docs` before a non-trivial change, `handoff` when a session
  must continue elsewhere.
- extras (only if installed): `retro`, `improve-codebase-architecture`,
  `wait-what`.
- optional (only if installed): `to-questionnaire`, `grill-me`.
- pipeline (only if installed): `to-spec`, `to-tickets`, `implement`,
  `setup-matt-pocock-skills`. Run `implement` on one ticket at a time in the
  current checkout; do not invent per-ticket worktrees.

Never suggest or invoke a skill that is not installed; the profiles above are
cumulative, so extras already contains core and full contains extras.

## Scope

Do not add abstractions, configuration, dependencies, or refactors the task
did not ask for.
AGENTSMD
}

# OpenCode 2's schema is `policies: [{action, resource, effect}]`, with the
# resource written as `tool:glob`. Both the bare form and the `**/` form are
# needed: in the glob engine `**/x` does not match a file at the root of the
# search path (verified with a live read of .env vs config/.env). The ~/ form
# covers tools that keep the tilde instead of resolving it.
agent_guardrails_policies_json() {
    local tool pattern path first=1
    printf '{\n  "policies": ['
    for tool in read edit; do
        for pattern in "${AGENT_SECRET_GLOBS[@]}"; do
            for path in "$pattern" "**/$pattern" "~/$pattern"; do
                (( first )) || printf ','
                printf '\n    {"action":"tool.use","resource":"%s:%s","effect":"deny"}' \
                    "$tool" "$path"
                first=0
            done
        done
    done
    for pattern in "${AGENT_PUBLIC_ENV[@]}"; do
        for path in "$pattern" "**/$pattern" "~/$pattern"; do
            (( first )) || printf ','
            printf '\n    {"action":"tool.use","resource":"read:%s","effect":"allow"}' \
                "$path"
            first=0
        done
    done
    printf '\n  ]\n}\n'
}

agent_file_has_policies() {
    grep -Eq '"policies"[[:space:]]*:' "$1"
}

# A dangling symlink is still an existing path. Treating it as absent would let
# us write through it, outside the config directory that we are allowed to own.
agent_path_exists() {
    [[ -e "$1" || -L "$1" ]]
}

# Picks the one file OpenCode will merge without editing anything that already
# exists. Matrix from the verified behaviour: both opencode.json and
# opencode.jsonc are loaded and their policies are unioned.
install_guardrails_rules_for() {
    local path="$1" snippet="$2" group="$3" dir
    dir=$(dirname "$path")
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir" || return 1
    if ! agent_path_exists "$path"; then
        agent_guardrails_agents_md > "$path" || return 1
        chown "$REAL_USER:$group" "$path" || return 1
        chmod 0644 "$path" || return 1
        ok "Guardrail rules written to $path"
    else
        agent_guardrails_agents_md > "$snippet" || return 1
        chown "$REAL_USER:$group" "$snippet" || return 1
        chmod 0644 "$snippet" || return 1
        warn "$path already exists — left untouched; snippet: $snippet"
    fi
}

install_agent_guardrails() {
    local cfg state group json jsonc target=""
    local agents_md

    cfg=$(agent_config_home) || return 1
    state="$cfg/opencode/agent-guardrails"
    group=$(id -gn "$REAL_USER") || return 1
    json="$cfg/opencode/opencode.json"
    jsonc="$cfg/opencode/opencode.jsonc"
    agents_md="$cfg/opencode/AGENTS.md"

    install -d -o "$REAL_USER" -g "$group" -m 0755 \
        "$cfg/opencode" "$state" || return 1

    if ! agent_path_exists "$agents_md"; then
        agent_guardrails_agents_md > "$agents_md" || return 1
        chown "$REAL_USER:$group" "$agents_md" || return 1
        chmod 0644 "$agents_md" || return 1
        ok "AGENTS.md written to $agents_md"
    else
        agent_guardrails_agents_md > "$state/AGENTS.snippet.md" || return 1
        chown "$REAL_USER:$group" "$state/AGENTS.snippet.md" || return 1
        chmod 0644 "$state/AGENTS.snippet.md" || return 1
        warn "AGENTS.md already exists — left untouched; snippet: $state/AGENTS.snippet.md"
    fi

    install_guardrails_rules_for "$REAL_HOME/.codex/AGENTS.md" \
        "$state/codex.AGENTS.snippet.md" "$group" || return 1
    install_guardrails_rules_for "$REAL_HOME/.claude/CLAUDE.md" \
        "$state/claude.CLAUDE.snippet.md" "$group" || return 1

    agent_guardrails_policies_json > "$state/opencode.policies.snippet.json" || return 1
    chown "$REAL_USER:$group" "$state/opencode.policies.snippet.json" || return 1
    chmod 0644 "$state/opencode.policies.snippet.json" || return 1

    if agent_path_exists "$json" && agent_path_exists "$jsonc"; then
        warn "Both opencode.json and opencode.jsonc exist — not editing either."
        warn "Policies snippet: $state/opencode.policies.snippet.json"
    elif agent_path_exists "$json"; then
        if [[ ! -f "$json" ]]; then
            warn "opencode.json is not a regular file — not touching it."
            warn "Policies snippet: $state/opencode.policies.snippet.json"
        elif ! python3 -m json.tool "$json" >/dev/null 2>&1; then
            warn "opencode.json is not valid JSON — not touching it."
            warn "Policies snippet: $state/opencode.policies.snippet.json"
        elif agent_file_has_policies "$json"; then
            warn "opencode.json already has policies — not touching it."
            warn "Policies snippet: $state/opencode.policies.snippet.json"
        else
            target="$jsonc"
        fi
    elif agent_path_exists "$jsonc"; then
        if [[ ! -f "$jsonc" ]]; then
            warn "opencode.jsonc is not a regular file — not touching it."
            warn "Policies snippet: $state/opencode.policies.snippet.json"
        elif agent_file_has_policies "$jsonc"; then
            warn "opencode.jsonc already has policies — not touching it."
            warn "Policies snippet: $state/opencode.policies.snippet.json"
        else
            target="$json"
        fi
    else
        target="$json"
    fi

    if [[ -n "$target" ]]; then
        agent_guardrails_policies_json > "$target" || return 1
        if ! python3 -m json.tool "$target" >/dev/null 2>&1; then
            rm -f "$target"
            err "Generated $target did not validate; removed it"
            return 1
        fi
        chown "$REAL_USER:$group" "$target" || { rm -f "$target"; return 1; }
        chmod 0644 "$target" || return 1
        ok "Secret deny-list written to $target"
    fi
}
# --- end agent-guardrails -------------------------------------------------

# --- engram helpers -------------------------------------------------------
# Engram is pinned like the skills: the release tag and both Linux digests are
# constants, so a re-run installs the reviewed build even if GitHub has a newer
# one. The digests are the exact lines from the release's checksums.txt.
engram_arch() {
    case "$(uname -m)" in
        x86_64|amd64)  printf 'amd64\n' ;;
        aarch64|arm64) printf 'arm64\n' ;;
        *)             return 1 ;;
    esac
}

engram_sha256() {
    case "$1" in
        amd64) printf '%s\n' "$ENGRAM_SHA256_AMD64" ;;
        arm64) printf '%s\n' "$ENGRAM_SHA256_ARM64" ;;
        *)     return 1 ;;
    esac
}

engram_installed_version() {
    local bin="${1:-}"
    [[ -n "$bin" ]] || bin=$(command -v engram 2>/dev/null || true)
    [[ -n "$bin" && -x "$bin" ]] || return 1
    "$bin" version 2>/dev/null | awk 'NR == 1 { print $NF }'
}

# Download and verify the pinned tarball; print the extracted binary path and
# let the caller remove its parent directory after installing it.
engram_download() {
    local arch version url sha tmp tarball
    arch=$(engram_arch) || { err "Engram has no build for $(uname -m)"; return 1; }
    sha=$(engram_sha256 "$arch") || return 1
    version=${ENGRAM_VERSION#v}
    url="https://github.com/Gentleman-Programming/engram/releases/download/${ENGRAM_VERSION}/engram_${version}_linux_${arch}.tar.gz"
    tmp=$(mktemp -d) || return 1
    tarball="$tmp/engram.tar.gz"

    if ! curl -fsSL "$url" -o "$tarball"; then
        rm -rf "$tmp"
        return 1
    fi
    if ! printf '%s  %s\n' "$sha" "$tarball" | sha256sum -c - >/dev/null 2>&1; then
        err "Checksum mismatch for $url"
        rm -rf "$tmp"
        return 1
    fi
    if ! tar -xzf "$tarball" -C "$tmp" engram || [[ ! -x "$tmp/engram" ]]; then
        err "The Engram archive does not contain an executable engram"
        rm -rf "$tmp"
        return 1
    fi
    printf '%s\n' "$tmp/engram"
}

install_engram_binary() {
    local target="${1:-/usr/local/bin/engram}" path current
    current=$(engram_installed_version "$target" 2>/dev/null || true)
    if [[ "$current" == "${ENGRAM_VERSION#v}" ]]; then
        ok "Engram ${ENGRAM_VERSION#v} already installed at $target"
        return 0
    fi

    path=$(engram_download) || return 1
    if ! install -m 0755 "$path" "$target"; then
        rm -rf "$(dirname "$path")"
        return 1
    fi
    rm -rf "$(dirname "$path")"

    current=$(engram_installed_version "$target" 2>/dev/null || true)
    if [[ "$current" != "${ENGRAM_VERSION#v}" ]]; then
        err "Installed Engram reports '${current:-no version}', expected ${ENGRAM_VERSION#v}"
        return 1
    fi
}

# The plugin bakes the binary path into itself and setup rewrites tui.json, so
# remember the version plus the plugin digest and skip setup when both match.
engram_plugin_sha() {
    sha256sum "$1" | awk '{ print $1 }'
}

engram_run_doctor() {
    local bin="$1"
    if as_user "'$bin' doctor" >>"$LOG_FILE" 2>&1; then
        ok "engram doctor passed"
    else
        warn "engram doctor reported problems (not fatal)"
    fi
}

configure_engram_opencode() {
    local bin="${1:-/usr/local/bin/engram}"
    local cfg state marker plugin group want have plugin_sha marker_sha

    cfg=$(agent_config_home) || return 1
    state="$cfg/opencode/engram-setup"
    marker="$state/setup"
    plugin="$cfg/opencode/plugins/engram.ts"
    group=$(id -gn "$REAL_USER") || return 1
    install -d -o "$REAL_USER" -g "$group" -m 0755 \
        "$cfg/opencode" "$state" || return 1

    want="${ENGRAM_VERSION#v}"
    if [[ -f "$plugin" && -f "$marker" ]]; then
        have=$(sed -n 's/^version=//p' "$marker" | head -n1)
        marker_sha=$(sed -n 's/^plugin_sha256=//p' "$marker" | head -n1)
        plugin_sha=$(engram_plugin_sha "$plugin")
        if [[ "$have" == "$want" && "$plugin_sha" == "$marker_sha" ]]; then
            ok "Engram OpenCode plugin already configured"
            engram_run_doctor "$bin"
            return 0
        fi
    fi

    if ! as_user "'$bin' setup opencode" >>"$LOG_FILE" 2>&1; then
        return 1
    fi
    if [[ ! -f "$plugin" ]]; then
        err "engram setup did not create $plugin"
        return 1
    fi

    plugin_sha=$(engram_plugin_sha "$plugin")
    {
        printf 'version=%s\n' "$want"
        printf 'plugin_sha256=%s\n' "$plugin_sha"
        printf 'configured_at=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    } > "$marker" || return 1
    chown -R "$REAL_USER:$group" "$state" || return 1
    engram_run_doctor "$bin"
}

# Older versions of this script also configured Claude Code and Codex. Leave
# those integrations untouched, but warn with the exact manual cleanup commands.
engram_warn_legacy_agents() {
    local cfg state
    cfg=$(agent_config_home) || return 0
    state="$cfg/opencode/engram-setup"
    if [[ -f "$state/claude-code" ]]; then
        warn "Engram was previously configured for Claude Code; this section now configures OpenCode only"
        warn "Remove the old Claude Code integration manually: claude mcp remove engram --scope user && claude plugin uninstall engram@engram --scope user && claude plugin marketplace remove engram"
    fi
    if [[ -f "$state/codex" ]]; then
        warn "Engram was previously configured for Codex CLI; this section now configures OpenCode only"
        warn "Remove the old Codex integration manually: codex mcp remove engram && codex plugin remove engram@engram && codex plugin marketplace remove engram"
    fi
}

opencode_bin() {
    if [[ -n "$REAL_HOME" && -x "$REAL_HOME/.opencode/bin/opencode" ]]; then
        printf '%s\n' "$REAL_HOME/.opencode/bin/opencode"
    elif command -v opencode >/dev/null 2>&1; then
        command -v opencode
    fi
}
# --- end engram -----------------------------------------------------------

# --- context7 helpers -----------------------------------------------------
# Context7 is Upstash's hosted documentation MCP server. It is configured over
# Streamable HTTP at CONTEXT7_MCP_URL, so no npm package or Node runtime is
# needed. The free tier works without an API key; a key from
# context7.com/dashboard only raises rate limits and can be added later.

# OpenCode stores MCP servers at mcp.servers.<name> (v2) or mcp.<name> (the
# accepted v1 shape). Classify the global config so an existing context7 entry
# is never overwritten: present | absent | invalid | conflict.
opencode_context7_state() {
    local cfg="$1"
    python3 - "$cfg" <<'PY'
import json
import os
import re
import sys

root = os.path.join(sys.argv[1], "opencode")
paths = [os.path.join(root, name) for name in ("opencode.json", "opencode.jsonc")]
existing = [path for path in paths if os.path.exists(path)]
if len(existing) > 1:
    print("conflict")
    raise SystemExit(0)
if not existing:
    print("absent")
    raise SystemExit(0)
try:
    with open(existing[0], encoding="utf-8") as fh:
        text = fh.read()
except OSError:
    print("invalid")
    raise SystemExit(0)

# Strip JSONC comments outside strings, then allow trailing commas before the
# closing brace/bracket. Strings are matched first so "//" inside a URL or
# comment stays intact.
strip = re.compile(r'("(?:\\.|[^"\\])*")|//[^\n]*|/\*.*?\*/', re.S)
cleaned = strip.sub(lambda match: match.group(1) or "", text)
cleaned = re.sub(r",(\s*[}\]])", r"\1", cleaned)
try:
    data = json.loads(cleaned)
except Exception:
    print("invalid")
    raise SystemExit(0)

mcp = data.get("mcp") if isinstance(data, dict) else None
present = False
if isinstance(mcp, dict):
    servers = mcp.get("servers")
    present = (isinstance(servers, dict) and "context7" in servers) or "context7" in mcp
print("present" if present else "absent")
PY
}

configure_context7_opencode() {
    local cfg state bin
    if ! command -v python3 >/dev/null 2>&1; then
        err "Context7 OpenCode detection needs python3"
        return 1
    fi
    cfg=$(agent_config_home) || return 1
    state=$(opencode_context7_state "$cfg") || return 1
    case "$state" in
        present)
            ok "Context7 already in OpenCode config — left untouched"
            return 0
            ;;
        invalid)
            warn "OpenCode config is not valid JSON/JSONC — not touching it"
            warn "Add Context7 manually: opencode mcp add --global --url $CONTEXT7_MCP_URL context7"
            return 1
            ;;
        conflict)
            warn "Both opencode.json and opencode.jsonc exist — not editing either"
            warn "Add Context7 manually: opencode mcp add --global --url $CONTEXT7_MCP_URL context7"
            return 1
            ;;
        absent) ;;
        *)
            err "Could not inspect OpenCode config ($state)"
            return 1
            ;;
    esac
    bin=$(opencode_bin || true)
    [[ -n "$bin" ]] || { err "OpenCode binary not found"; return 1; }
    if as_user "'$bin' mcp add --global --url $CONTEXT7_MCP_URL context7" >>"$LOG_FILE" 2>&1; then
        ok "Context7 configured for OpenCode"
    else
        err "FAILED: context7 OpenCode registration (see $LOG_FILE)"
        return 1
    fi
}

configure_context7_claude() {
    local bin out
    bin=$(claude_cli_bin || true)
    [[ -n "$bin" ]] || { err "Claude Code binary not found"; return 1; }
    if out=$(as_user "'$bin' mcp get context7" 2>&1); then
        if [[ "$out" == *"$CONTEXT7_MCP_URL"* ]]; then
            ok "Context7 already configured for Claude Code — left untouched"
            return 0
        fi
        if [[ "$out" != *"not found"* && "$out" != *"No MCP server"* && "$out" != *"No server"* ]]; then
            warn "Claude Code already has a different 'context7' MCP server — left untouched"
            warn "To replace it: claude mcp remove context7 --scope user && claude mcp add --scope user --transport http context7 $CONTEXT7_MCP_URL"
            return 0
        fi
    fi
    if as_user "'$bin' mcp add --scope user --transport http context7 $CONTEXT7_MCP_URL" >>"$LOG_FILE" 2>&1; then
        ok "Context7 configured for Claude Code"
    else
        err "FAILED: context7 Claude Code registration (see $LOG_FILE)"
        return 1
    fi
}

configure_context7_codex() {
    local dir path group mode=0644 tmp status
    dir="$REAL_HOME/.codex"
    path="$dir/config.toml"
    if ! command -v python3 >/dev/null 2>&1; then
        err "Context7 Codex config needs python3"
        return 1
    fi
    if [[ -L "$path" ]]; then
        warn "Codex config $path is a symlink — left untouched"
        warn "Add manually: [mcp_servers.context7] with url = \"$CONTEXT7_MCP_URL\""
        return 1
    fi
    if [[ -e "$path" && ! -f "$path" ]]; then
        warn "Codex config $path is not a regular file — left untouched"
        warn "Add manually: [mcp_servers.context7] with url = \"$CONTEXT7_MCP_URL\""
        return 1
    fi
    group=$(id -gn "$REAL_USER") || return 1
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir" || return 1
    [[ -f "$path" ]] && mode=$(stat -c '%a' "$path" 2>/dev/null || printf '0644')
    tmp=$(mktemp) || return 1

    # `codex mcp add --url` probes OAuth and starts an interactive browser login
    # when the server advertises OAuth (Context7 does). Write the TOML table
    # directly, validate the result with tomllib, and never overwrite an
    # existing context7 entry.
    if ! status=$(python3 - "$path" "$tmp" "$CONTEXT7_MCP_URL" <<'PY'
import sys
import tomllib

path, out, url = sys.argv[1:4]
try:
    with open(path, "rb") as fh:
        raw = fh.read()
except FileNotFoundError:
    raw = None

data = {}
if raw is not None:
    try:
        data = tomllib.loads(raw.decode("utf-8"))
    except Exception:
        print("invalid")
        raise SystemExit(0)

servers = data.get("mcp_servers") if isinstance(data, dict) else None
entry = servers.get("context7") if isinstance(servers, dict) else None
if entry is not None:
    print("present" if isinstance(entry, dict) and entry.get("url") == url else "different")
    raise SystemExit(0)

block = ('[mcp_servers.context7]\nurl = "' + url + '"\n').encode("utf-8")
if raw is None:
    new = block
else:
    new = raw
    if new and not new.endswith(b"\n"):
        new += b"\n"
    if new:
        new += b"\n"
    new += block
try:
    parsed = tomllib.loads(new.decode("utf-8"))
    if parsed.get("mcp_servers", {}).get("context7", {}).get("url") != url:
        raise ValueError("url missing after parse")
except Exception:
    print("conflict")
    raise SystemExit(0)
with open(out, "wb") as fh:
    fh.write(new)
print("absent")
PY
    ); then
        rm -f "$tmp"
        err "Could not inspect Codex config"
        return 1
    fi

    case "$status" in
        present)
            rm -f "$tmp"
            ok "Context7 already configured for Codex CLI — left untouched"
            return 0
            ;;
        different)
            rm -f "$tmp"
            warn "Codex CLI already has a different 'context7' MCP server — left untouched"
            warn "To replace it: edit $path or run: codex mcp remove context7"
            return 0
            ;;
        invalid)
            rm -f "$tmp"
            warn "Codex config $path is not valid TOML — not touching it"
            warn "Add manually: [mcp_servers.context7] with url = \"$CONTEXT7_MCP_URL\""
            return 1
            ;;
        conflict)
            rm -f "$tmp"
            warn "Codex config $path cannot take a [mcp_servers.context7] table — left untouched"
            warn "Add manually: [mcp_servers.context7] with url = \"$CONTEXT7_MCP_URL\""
            return 1
            ;;
        absent) ;;
        *)
            rm -f "$tmp"
            err "Could not inspect Codex config ($status)"
            return 1
            ;;
    esac

    if ! install -o "$REAL_USER" -g "$group" -m "$mode" "$tmp" "$path"; then
        rm -f "$tmp"
        err "Could not write Codex config $path"
        return 1
    fi
    rm -f "$tmp"
    ok "Context7 configured for Codex CLI"
}
# --- end context7 helpers -------------------------------------------------

section_agent-skills() {
    header "AGENT-SKILLS — curated Pocock skills for OpenCode, Claude Code and Codex (opt-in)"

    local skills
    if ! agent_any_present; then
        warn "No coding agent (OpenCode 2, Claude Code or Codex CLI) found — skipping agent-skills"
        return
    fi
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping agent-skills"
        FAILED_STEPS+=("agent-skills (no home directory for $REAL_USER)")
        return
    fi
    if ! command -v curl >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
        err "agent-skills needs curl and tar"
        FAILED_STEPS+=("agent-skills (curl or tar missing)")
        return
    fi

    log "Install curated skills (Pocock $POCOCK_SKILLS_VERSION, profile $AGENT_SKILLS_PROFILE, pinned commit)"
    if install_agent_skills "$AGENT_SKILLS_PROFILE"; then
        skills=$(agent_skills_profile_list "$AGENT_SKILLS_PROFILE" | paste -sd ' ')
        ok "Skills ($AGENT_SKILLS_PROFILE): $skills"
        ok "Update manually: bump POCOCK_SKILLS_VERSION/COMMIT and re-run this section."
    else
        err "FAILED: agent-skills (see $LOG_FILE)"
        FAILED_STEPS+=("agent-skills ($POCOCK_SKILLS_VERSION)")
    fi
}

# The pipeline runs in one workspace on purpose. OpenCode 2 creates a child
# session at the parent's location and ignores `location` when `parentID` is
# set, so it cannot give each implementer subagent its own worktree. `to-spec`,
# `to-tickets` and `implement` do not need that isolation: they work on the
# current checkout and the frontier is implemented one ticket at a time.
# `implement-spec` is therefore not in the profile.
section_agent-pipeline() {
    header "AGENT-PIPELINE — spec → tickets → implement in one workspace (opt-in)"

    local skills
    if ! agent_any_present; then
        warn "No coding agent (OpenCode 2, Claude Code or Codex CLI) found — skipping agent-pipeline"
        return
    fi
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping agent-pipeline"
        FAILED_STEPS+=("agent-pipeline (no home directory for $REAL_USER)")
        return
    fi
    if ! command -v curl >/dev/null 2>&1 || ! command -v tar >/dev/null 2>&1; then
        err "agent-pipeline needs curl and tar"
        FAILED_STEPS+=("agent-pipeline (curl or tar missing)")
        return
    fi

    log "Install pipeline skills (Pocock $POCOCK_SKILLS_VERSION, pinned commit)"
    if install_agent_skills pipeline; then
        skills=$(agent_skills_profile_list pipeline | paste -sd ' ')
        ok "Skills (pipeline): $skills"
        ok "Run the frontier one ticket at a time in the current checkout; no per-ticket worktrees."
        ok "implement-spec is not installed: OpenCode 2 has no per-subagent worktree placement."
        ok "Free models have daily caps; a full spec → tickets → implement run needs headroom."
    else
        err "FAILED: agent-pipeline (see $LOG_FILE)"
        FAILED_STEPS+=("agent-pipeline ($POCOCK_SKILLS_VERSION)")
    fi
}

section_agent-guardrails() {
    header "AGENT-GUARDRAILS — rules for OpenCode/Codex/Claude + OpenCode secret deny-list (opt-in)"

    if ! agent_any_present; then
        warn "No coding agent (OpenCode 2, Claude Code or Codex CLI) found — skipping agent-guardrails"
        return
    fi
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping agent-guardrails"
        FAILED_STEPS+=("agent-guardrails (no home directory for $REAL_USER)")
        return
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        err "agent-guardrails needs python3 to validate the generated JSON"
        FAILED_STEPS+=("agent-guardrails (python3 missing)")
        return
    fi

    log "Write AGENTS.md rules and the secret deny-list"
    if install_agent_guardrails; then
        ok "Guardrails in $(agent_config_home)/opencode, ~/.codex/AGENTS.md and ~/.claude/CLAUDE.md"
        warn "The deny-list reduces accidental reads of read/edit; bash, grep and"
        warn "glob can bypass it. It is not a security boundary."
    else
        err "FAILED: agent-guardrails (see $LOG_FILE)"
        FAILED_STEPS+=("agent-guardrails")
    fi
}

section_engram() {
    header "ENGRAM — persistent memory for OpenCode (SQLite + MCP, opt-in)"

    local major arch bin
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping engram"
        FAILED_STEPS+=("engram (no home directory for $REAL_USER)")
        return
    fi
    engram_warn_legacy_agents
    major=$(opencode_major_version)
    if [[ -z "$major" ]] || (( major < 2 )); then
        warn "OpenCode 2 not found — skipping engram"
        return
    fi
    if ! arch=$(engram_arch); then
        err "Engram has no Linux build for $(uname -m)"
        FAILED_STEPS+=("engram (unsupported architecture $(uname -m))")
        return
    fi

    log "Install Engram $ENGRAM_VERSION ($arch, SHA-256 verified)"
    if install_engram_binary; then
        ok "Engram $ENGRAM_VERSION at /usr/local/bin/engram"
    else
        err "FAILED: engram binary (see $LOG_FILE)"
        FAILED_STEPS+=("engram ($ENGRAM_VERSION binary)")
        return
    fi

    if ! as_user "command -v engram" >/dev/null 2>&1; then
        warn "engram is not on $REAL_USER's PATH — open a new shell or add /usr/local/bin"
    fi

    log "Configure the OpenCode plugin and MCP server for $REAL_USER"
    if configure_engram_opencode /usr/local/bin/engram; then
        ok "Engram configured for OpenCode"
        bin=$(opencode_bin || true)
        if [[ -n "$bin" ]]; then
            step_soft "Check OpenCode MCP registration" as_user "'$bin' mcp list"
        fi
        warn "Restart OpenCode, then confirm Engram with: opencode mcp list"
    else
        err "FAILED: engram OpenCode setup (see $LOG_FILE)"
        FAILED_STEPS+=("engram (OpenCode setup)")
    fi
}

section_context7() {
    header "CONTEXT7 — live library docs MCP for OpenCode/Claude Code/Codex (opt-in)"

    local major have_opencode=0 have_claude=0 have_codex=0 failed_before=${#FAILED_STEPS[@]}
    major=$(opencode_major_version)
    [[ -n "$major" ]] && (( major >= 2 )) && have_opencode=1
    claude_cli_present && have_claude=1
    codex_cli_present && have_codex=1
    if (( have_opencode + have_claude + have_codex == 0 )); then
        warn "No coding agent (OpenCode 2, Claude Code or Codex CLI) found — skipping context7"
        return
    fi
    if [[ -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping context7"
        FAILED_STEPS+=("context7 (no home directory for $REAL_USER)")
        return
    fi

    warn "Context7 is Upstash's hosted service: library queries go to mcp.context7.com. The free tier works without an API key; a key from context7.com/dashboard raises rate limits."

    if (( have_opencode )); then
        log "Register Context7 MCP for OpenCode ($REAL_USER)"
        if ! configure_context7_opencode; then
            FAILED_STEPS+=("context7 (OpenCode setup)")
        fi
    fi
    if (( have_claude )); then
        log "Register Context7 MCP for Claude Code ($REAL_USER)"
        if ! configure_context7_claude; then
            FAILED_STEPS+=("context7 (Claude Code setup)")
        fi
    fi
    if (( have_codex )); then
        log "Register Context7 MCP for Codex CLI ($REAL_USER)"
        if ! configure_context7_codex; then
            FAILED_STEPS+=("context7 (Codex setup)")
        fi
    fi

    if (( ${#FAILED_STEPS[@]} == failed_before )); then
        ok "Context7 ready: restart the agent and ask for docs with 'use context7'"
    fi
}

section_virt() {
    header "VIRT — KVM/QEMU + virt-manager"

    step "Install virtualization group" bash -c \
        'dnf -y group install virtualization ||
         dnf -y install qemu-kvm libvirt virt-manager virt-install'


    step "Enable libvirt daemon" systemctl enable --now libvirtd
    if [[ "$REAL_USER" != "root" ]]; then
        step "Add $REAL_USER to libvirt group" usermod -aG libvirt "$REAL_USER"
    fi
}

# Microsoft TrueType core fonts: Arial, Times New Roman, Courier New, Verdana,
# Georgia, Impact, Comic Sans, Trebuchet, Andale Mono, Webdings.
#
# Deliberately NOT the msttcore-fonts-installer RPM. That package is unsigned,
# was built in 2013 with SHA-1 digests, and current rpm rejects it outright on
# Fedora 43+ ("fails verification: no digest"). The --nodigest workaround that
# circulates in forums just disables the last integrity check standing, and its
# %post scriptlet fetches archives from the network as root.
#
# This does what Debian's ttf-mscorefonts-installer does instead: download
# Microsoft's original self-extracting cabinets, verify each against known-good
# SHA-256 sums, then extract locally. Nothing runs as root from the network and
# nothing is redistributed — the EULA covers downloading and extracting here.
#
# Sums are Debian's cabfiles.sha256sums (msttcorefonts 3.8.1), cross-checked
# against cabinets downloaded fresh from the mirror below. These files have not
# changed since 2001; a mismatch means the download is wrong, not stale.
install_msttcore_fonts() {
    local dest="/usr/share/fonts/msttcore"

    if compgen -G "$dest/*.ttf" >/dev/null 2>&1; then
        ok "Microsoft core fonts already installed"
        return 0
    fi

    declare -A sums=(
        [andale32.exe]="0524fe42951adc3a7eb870e32f0920313c71f170c859b5f770d82b4ee111e970"
        [arial32.exe]="85297a4d146e9c87ac6f74822734bdee5f4b2a722d7eaa584b7f2cbf76f478f6"
        [arialb32.exe]="a425f0ffb6a1a5ede5b979ed6177f4f4f4fdef6ae7c302a7b7720ef332fec0a8"
        [comic32.exe]="9c6df3feefde26d4e41d4a4fe5db2a89f9123a772594d7f59afd062625cd204e"
        [courie32.exe]="bb511d861655dde879ae552eb86b134d6fae67cb58502e6ff73ec5d9151f3384"
        [georgi32.exe]="2c2c7dcda6606ea5cf08918fb7cd3f3359e9e84338dc690013f20cd42e930301"
        [impact32.exe]="6061ef3b7401d9642f5dfdb5f2b376aa14663f6275e60a51207ad4facf2fccfb"
        [times32.exe]="db56595ec6ef5d3de5c24994f001f03b2a13e37cee27bc25c58f6f43e8f807ab"
        [trebuc32.exe]="5a690d9bb8510be1b8b4fe49f1f2319651fe51bbe54775ddddd8ef0bd07fdac9"
        [verdan32.exe]="c1cb61255e363166794e47664e2f21af8e3a26cb6346eb8d2ae2fa85dd5aad96"
        [webdin32.exe]="64595b5abc1080fba8610c5c34fab5863408e806aafe84653ca8575bed17d75a"
    )

    local mirror="https://downloads.sourceforge.net/corefonts"
    local tmp; tmp=$(mktemp -d) || return 1
    local verified=0 cab sum

    for cab in "${!sums[@]}"; do
        if ! curl -fsSL --retry 3 --max-time 120 -o "$tmp/$cab" "$mirror/$cab"; then
            warn "msttcore: download failed for $cab"
            continue
        fi
        sum=$(sha256sum "$tmp/$cab" | cut -d' ' -f1)
        if [[ "$sum" != "${sums[$cab]}" ]]; then
            warn "msttcore: SHA-256 mismatch for $cab ($sum) — discarded"
            rm -f "$tmp/$cab"
            continue
        fi
        if cabextract -L -q -d "$tmp/ttf" "$tmp/$cab" >/dev/null 2>&1; then
            verified=$((verified + 1))
        else
            warn "msttcore: extraction failed for $cab"
        fi
    done

    if [[ $verified -eq 0 ]]; then
        rm -rf "$tmp"
        return 1
    fi

    mkdir -p "$dest"
    find "$tmp/ttf" -iname '*.ttf' -exec install -m 0644 -t "$dest" {} +
    rm -rf "$tmp"

    if ! compgen -G "$dest/*.ttf" >/dev/null 2>&1; then
        warn "msttcore: cabinets verified but no .ttf extracted"
        return 1
    fi

    fc-cache -f "$dest" >/dev/null 2>&1
    log "msttcore: $verified/${#sums[@]} cabinets verified, $(find "$dest" -iname '*.ttf' | wc -l) fonts in $dest"
    return 0
}

section_archives() {
    header "ARCHIVES — archive formats + desktop GUI"

    step "Archive formats" dnf -y install \
        unzip p7zip p7zip-plugins unrar

    if has_gnome; then
        step_soft "Archive GUI (file-roller)" dnf -y install file-roller
    fi
    if has_kde; then
        step_soft "Archive GUI (ark)" dnf -y install ark
    fi
    if has_cosmic; then
        step_soft "Archive GUI (file-roller)" dnf -y install file-roller
    fi
}

section_disk-usage() {
    header "DISK USAGE — graphical disk usage viewer"

    if has_kde; then
        step_soft "Disk usage viewer (filelight)" dnf -y install filelight
    elif has_cosmic; then
        step_soft "Disk usage viewer (baobab)" dnf -y install baobab
    else
        ok "No extra disk usage viewer needed on this desktop"
    fi
}

section_gnome-tweaks() {
    header "GNOME TWEAKS — GNOME shell/theme settings"

    if ! has_gnome; then
        ok "GNOME-only — skipped on this desktop"
        return
    fi
    step "GNOME Tweaks" dnf -y install gnome-tweaks
}



section_fastfetch() {
    header "FASTFETCH — system information"
    step "fastfetch" dnf -y install fastfetch
}

section_tldr() {
    header "TLDR — simplified man pages"
    step "tldr" dnf -y install tldr
}

section_wl-clipboard() {
    header "WL-CLIPBOARD — Wayland clipboard CLI"
    step "wl-clipboard" dnf -y install wl-clipboard
}

section_mission-center() {
    header "MISSION CENTER — graphical system monitor"

    step "Flatpak + Flathub" ensure_flatpak
    step "Mission Center (graphical system monitor, per-process GPU)" \
        flatpak install -y --noninteractive flathub io.missioncenter.MissionCenter
}

section_aura() {
    header "AURA — live wallpapers"

    # Aura's upstream installer verifies the published release checksum and
    # installs into the user's local application paths.
    step_soft "Aura (live wallpapers; GNOME support is experimental)" \
        runuser -u "$REAL_USER" -- bash -c \
        'tmp=$(mktemp); trap '\''rm -f "$tmp"'\'' EXIT; curl -fsSL https://raw.githubusercontent.com/antwny/aura/main/install.sh -o "$tmp" && bash "$tmp"'
}

section_fonts() {
    header "FONTS — open fonts, metric substitutes + Microsoft core fonts"

    step_soft "Fonts" dnf -y install \
        google-noto-emoji-fonts google-noto-sans-fonts jetbrains-mono-fonts \
        fira-code-fonts

    # Metric-compatible substitutes, from Fedora's own signed repos: Liberation
    # covers Arial/Times New Roman/Courier New, Carlito covers Calibri, Caladea
    # covers Cambria. They keep line breaks and page counts close when a document
    # asks for a font that is not installed.
    step_soft "Metric-compatible MS font substitutes" dnf -y install \
        liberation-fonts google-carlito-fonts google-crosextra-caladea-fonts

    step "Font extraction tooling" dnf -y install curl cabextract fontconfig
    step_soft "Microsoft core fonts (verified download)" install_msttcorefonts
}


# ---------------------------------------------------------------------------
# Optional sections (require --with)
# ---------------------------------------------------------------------------

# A global DNS= list does not replace the resolvers NetworkManager learns from
# DHCP: resolved queries per-link servers in parallel with the global ones and
# prefers the link for routed domains, so a router would still see plaintext
# queries. Setting ipv4/ipv6.ignore-auto-dns drops the DHCP resolver, leaving the
# drop-in as the only upstream. Prior values go to a small revert script because
# a profile may already carry an explicit setting worth restoring.
lock_per_connection_dns() {
    local state_dir="$PRIVACY_STATE_DIR"
    local revert_file="$state_dir/privacy-dns-revert.sh"

    if ! command -v nmcli >/dev/null 2>&1; then
        warn "NetworkManager not found — per-connection DNS left untouched"
        return 0
    fi

    install -d -m 0755 "$state_dir"
    local line name type dev v4 v6 restore created=0 locked=0
    # Append-only on purpose: a second run must not overwrite the pre-run values
    # recorded by the first one with the already-locked ones, or the revert
    # would restore the locked state instead of the original.
    if [[ ! -f "$revert_file" ]]; then
        {
            echo '#!/bin/bash'
            echo '# Generated by fedora-postinstall.sh --with privacy.'
            echo '# Restores the per-connection DNS values the privacy section changed.'
        } >"$revert_file"
        created=1
    fi

    while IFS= read -r line; do
        name="${line%:*}"
        type="${line##*:}"
        name="${name//\\:/:}"
        case "$type" in
            802-3-ethernet|802-11-wireless) ;;
            *) continue ;;
        esac
        [[ -n "$name" ]] || continue

        restore=$(printf '%q' "$name")
        if ! grep -Fqs -- "connection modify $restore " "$revert_file"; then
            v4=$(nmcli -g ipv4.ignore-auto-dns connection show "$name" 2>/dev/null)
            v6=$(nmcli -g ipv6.ignore-auto-dns connection show "$name" 2>/dev/null)
            printf 'nmcli connection modify %s ipv4.ignore-auto-dns %q ipv6.ignore-auto-dns %q\n' \
                "$restore" "${v4:-no}" "${v6:-no}" >>"$revert_file"
        fi

        step "Disable DHCP DNS on '$name'" \
            nmcli connection modify "$name" ipv4.ignore-auto-dns yes ipv6.ignore-auto-dns yes

        # A static DNS= on the profile races with the drop-in as well; rewriting
        # it is the user's decision, so this only reports it. Both families are
        # checked, and the empty lines/comma NM prints for unset fields are
        # stripped before the test.
        if [[ -n "$(nmcli -g ipv4.dns,ipv6.dns connection show "$name" 2>/dev/null |
            tr -d '[:space:],')" ]]; then
            warn "'$name' also sets static DNS — remove it to use the drop-in only"
        fi

        # Reapply keeps the link up; reactivating the profile would drop it.
        dev=$(nmcli -g GENERAL.DEVICES connection show "$name" 2>/dev/null | head -n 1)
        dev="${dev%%,*}"
        if [[ -n "$dev" && "$dev" != "--" ]]; then
            step_soft "Apply DNS change to '$name' ($dev)" nmcli device reapply "$dev"
        fi
        locked=$((locked + 1))
    done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null)

    if (( locked == 0 )); then
        warn "No Ethernet/Wi-Fi profiles found — per-connection DNS left untouched"
        # Only discard a revert script this run created; an older one is the
        # user's only record of the pre-run values.
        if (( created )); then rm -f "$revert_file"; fi
        return 0
    fi
    ok "Locked DNS on $locked profile(s); revert: bash $revert_file"
}

# Darkly's shape and title-bar options. 8 px on floating windows; Darkly drops
# the radius on the edges a maximised window touches, so a fully maximised
# window is square while its title bar stays visible.
write_darkly_decoration() {
    kde_write darklyrc Common CornerRadius 8
    kde_write darklyrc Common FloatingTitlebar true
    kde_write darklyrc Common OutlineCloseButton true
    kde_write darklyrc Common ShadowStrength 60
    kde_write darklyrc Windeco ButtonSize ButtonLarge
    kde_write darklyrc Windeco DrawBorderOnMaximizedWindows false
    kde_write darklyrc Windeco DrawHighlight true
    kde_write darklyrc Windeco MatchInactiveTitleBar true
    kde_write darklyrc Windeco OutlineEnabled true
    kde_write darklyrc Windeco RoundedCorners true
    kde_write darklyrc Windeco TitleAlignment AlignCenter
}

# Translucent surfaces, a calmer selection and a flat breadcrumb. These are
# Darkly [Style] options, not new packages: Dolphin keeps its stock widgets and
# only the painting changes.
write_darkly_dolphin_style() {
    kde_write darklyrc Style DisableDolphinUrlNavigatorBackground true
    kde_write darklyrc Style DolphinAltRowOpacity 100
    kde_write darklyrc Style DolphinSidebarOpacity 78
    kde_write darklyrc Style DolphinViewOpacity 92
    kde_write darklyrc Style NewDolphinSelectionStyle true
    kde_write darklyrc Style OpaqueInactiveWindows true
    kde_write darklyrc Style ToolBarOpacity 90
}

# Places 26 px, details 22 px, previews 48 px, menu bar hidden: the same visual
# weight as the shell's sidebar and dock, without a plugin.
write_dolphin_layout() {
    kde_write dolphinrc PlacesPanel IconSize 26
    kde_write dolphinrc "KFileDialog Settings" "Places Icons Auto-resize" false
    kde_write dolphinrc "KFileDialog Settings" "Places Icons Static Size" 26
    kde_write dolphinrc DetailsMode IconSize 22
    kde_write dolphinrc DetailsMode PreviewSize 48
    kde_write dolphinrc MainWindow MenuBar Disabled
}

# ---------------------------------------------------------------------------
# Brand icons on top of an icon pack
# ---------------------------------------------------------------------------
# Papirus-derived packs ship their own artwork for system and KDE icons, but
# they often lack third-party application logos, or carry a same-prefixed icon
# that KIconLoader picks before hicolor ("orca-ide" fuzzily matches "orca", the
# screen reader). A derived theme solves both: it inherits the pack untouched
# and only adds the exact icon names of third-party desktop entries, copied
# from the hicolor roots that already contain the vendor artwork.
#
# BRAND_ICON_ROOTS / BRAND_DESKTOP_DIRS are colon-separated test seams; the
# defaults use the real desktop user's home, not root's.

brand_icon_roots() {
    local roots=${BRAND_ICON_ROOTS:-}
    local -a parts
    if [[ -z "$roots" ]]; then
        roots="${REAL_HOME:-$HOME}/.local/share/icons"
        roots+=":${REAL_HOME:-$HOME}/.icons"
        roots+=":/usr/share/icons"
        roots+=":${REAL_HOME:-$HOME}/.local/share/flatpak/exports/share/icons"
        roots+=":/var/lib/flatpak/exports/share/icons"
    fi
    IFS=: read -ra parts <<<"$roots"
    printf '%s\n' "${parts[@]}"
}

brand_desktop_dirs() {
    local dirs=${BRAND_DESKTOP_DIRS:-}
    local -a parts
    if [[ -z "$dirs" ]]; then
        dirs="${REAL_HOME:-$HOME}/.local/share/applications"
        dirs+=":/usr/share/applications"
        dirs+=":${REAL_HOME:-$HOME}/.local/share/flatpak/exports/share/applications"
        dirs+=":/var/lib/flatpak/exports/share/applications"
    fi
    IFS=: read -ra parts <<<"$dirs"
    printf '%s\n' "${parts[@]}"
}

# Willow Light is the pack this setup is built around; Papirus Light is the
# packaged stand-in with the same inheritance chain, so a fresh Fedora still
# gets a working derived theme.
brand_base_theme() {
    local name root
    for name in willow-icons-light Papirus-Light Papirus-Dark Papirus; do
        while IFS= read -r root; do
            [[ -d "$root/$name" ]] && { printf '%s\n' "$name"; return 0; }
        done < <(brand_icon_roots)
    done
    return 1
}

brand_theme_dir() {
    local name="$1" root
    while IFS= read -r root; do
        [[ -d "$root/$name" ]] && { printf '%s\n' "$root/$name"; return 0; }
    done < <(brand_icon_roots)
    return 1
}

brand_theme_id() {
    case "$1" in
        willow*) printf 'willow-brand\n' ;;
        *)       printf '%s-brand\n' "$1" ;;
    esac
}

# KDE/Plasma/system names stay in the pack's own style. Third-party entries
# such as org.telegram.desktop or com.brave.Origin pass through.
brand_is_system_name() {
    case "$1" in
        org.kde.*|org.freedesktop.*|kde|kde-*|plasma|plasma-*|breeze|breeze-*)
            return 0 ;;
        preferences-*|system-*|utilities-*|applications-*|kcm_*|kcmshell*)
            return 0 ;;
        x-*|cs-*|input-*) return 0 ;;
    esac
    return 1
}

brand_is_system_package() {
    local pkg="$1" url
    case "$pkg" in
        kf5-*|kf6-*|plasma*|breeze-*|hicolor-*|fedora-logos|generic-logos|kde-*)
            return 0 ;;
    esac
    url=$(rpm -q --qf '%{URL}' "$pkg" 2>/dev/null || true)
    case "$url" in
        *kde.org*) return 0 ;;
    esac
    return 1
}

# Icon names referenced by desktop entries. NoDisplay entries are kept on
# purpose: a pinned tile (Orca, for instance) still needs its brand icon even
# when the entry itself is hidden from the application grid. Hidden=true means
# the entry was deleted, so those are skipped along with absolute paths.
brand_desktop_icon_names() {
    local dir file icon type
    while IFS= read -r dir; do
        [[ -d "$dir" ]] || continue
        for file in "$dir"/*.desktop; do
            [[ -f "$file" ]] || continue
            icon=$(sed -n 's/^Icon=//p' "$file" | head -n 1)
            [[ -n "$icon" ]] || continue
            [[ "$icon" == /* || "$icon" == */* ]] && continue
            type=$(sed -n 's/^Type=//p' "$file" | head -n 1)
            [[ -z "$type" || "$type" == Application ]] || continue
            [[ $(sed -n 's/^Hidden=//p' "$file" | head -n 1 | tr '[:upper:]' '[:lower:]') == true ]] && continue
            printf '%s\n' "$icon"
        done
    done < <(brand_desktop_dirs) | sort -u
}

# build_brand_icon_theme <base-theme> <output-dir>
#
# The active theme is the pack plus the original artwork of every application
# that has a desktop entry. Only KDE/Plasma/system names (brand_is_system_name)
# and icons owned by system packages (brand_is_system_package) stay in the
# pack: a vendor logo belongs to the application and does not get restyled by
# an icon pack, not even when the pack ships its own version of that name.
build_brand_icon_theme() {
    local base="$1" out="$2" base_dir root file rel name dir pkg size
    local -A dirs=() seen_rel=()

    base_dir=$(brand_theme_dir "$base") || {
        printf 'brand theme: base theme %s not found\n' "$base" >&2
        return 1
    }

    mkdir -p "$out"

    while IFS= read -r name; do
        brand_is_system_name "$name" && continue

        local -a files=()
        while IFS= read -r root; do
            for file in "$root"/hicolor/*/apps/"$name".*; do
                [[ -f "$file" ]] && files+=("$file")
            done
        done < <(brand_icon_roots)
        ((${#files[@]})) || continue

        local system=0
        for file in "${files[@]}"; do
            pkg=$(rpm -qf --qf '%{NAME}' "$file" 2>/dev/null | head -n 1 || true)
            if [[ -n "$pkg" ]] && brand_is_system_package "$pkg"; then
                system=1
                break
            fi
        done
        ((system)) && continue

        while IFS= read -r root; do
            for file in "$root"/hicolor/*/apps/"$name".*; do
                [[ -f "$file" ]] || continue
                rel=${file#"$root/hicolor/"}
                [[ "$rel" == symbolic/* ]] && continue
                [[ -n "${seen_rel[$rel]:-}" ]] && continue
                seen_rel[$rel]=1
                dir=${rel%/*}
                dirs[$dir]=1
                install -D -m 0644 "$file" "$out/$rel"
            done
        done < <(brand_icon_roots)
    done < <(brand_desktop_icon_names)

    local dir_list
    dir_list=$(printf '%s\n' "${!dirs[@]}" | sort | paste -sd, -)
    {
        printf '[Icon Theme]\n'
        printf 'Name=%s (brand icons)\n' "$(sed -n 's/^Name=//p' "$base_dir/index.theme" | head -n 1)"
        printf 'Comment=%s plus the original icons of third-party applications\n' "$base"
        printf 'Inherits=%s,hicolor\n' "$base"
        printf 'Directories=%s\n' "$dir_list"
    } > "$out/index.theme"

    while IFS= read -r dir; do
        [[ -d "$out/$dir" ]] || continue
        printf '\n[%s]\nContext=Applications\n' "$dir" >> "$out/index.theme"
        size=${dir%%/*}
        if [[ "$size" =~ ^([0-9]+)x([0-9]+)@([0-9]+)$ ]]; then
            printf 'Size=%d\nScale=%d\nType=Fixed\n' \
                "$((10#${BASH_REMATCH[1]}))" "$((10#${BASH_REMATCH[3]}))" \
                >> "$out/index.theme"
        elif [[ "$size" =~ ^([0-9]+)x([0-9]+)$ ]]; then
            printf 'Size=%d\nType=Fixed\n' "$((10#${BASH_REMATCH[1]}))" >> "$out/index.theme"
        else
            printf 'Size=128\nMinSize=16\nMaxSize=512\nType=Scalable\n' >> "$out/index.theme"
        fi
    done < <(printf '%s\n' "${!dirs[@]}" | sort)
    return 0
}

# The greeter runs as the unprivileged plasmalogin user and cannot read a pack
# stored under a 0700 home, so the pack and the derived theme have to live in
# /usr/share/icons. A non-root run (unusual: the installer expects root) still
# works for the current session by writing to the user's icon directory.
icon_theme_install_root() {
    if [[ $(id -u) -eq 0 ]]; then
        printf '/usr/share/icons\n'
    else
        printf '%s\n' "${REAL_HOME:-$HOME}/.local/share/icons"
    fi
}

install_brand_icon_theme() {
    local base="$1" brand="$2" src root dst tmp
    src=$(brand_theme_dir "$base") || return 1
    root=$(icon_theme_install_root)
    install -d -m 0755 "$root" || return 1

    dst="$root/$base"
    if [[ $(id -u) -eq 0 && "$src" != "$dst" ]] &&
        { [[ ! -d "$dst" ]] || [[ "$src/index.theme" -nt "$dst/index.theme" ]]; }; then
        if command -v rsync >/dev/null 2>&1; then
            rsync -a "$src/" "$dst/" || return 1
        else
            rm -rf "$dst" && cp -a "$src" "$dst" || return 1
        fi
        # The pack comes from the user's home; the system copy must be readable
        # by every session, greeter included.
        chown -R root:root "$dst" 2>/dev/null || true
        chmod -R a+rX "$dst" 2>/dev/null || true
    fi

    tmp=$(mktemp -d "${TMPDIR:-/tmp}/brand-icons.XXXXXX") || return 1
    if ! build_brand_icon_theme "$base" "$tmp/theme"; then
        rm -rf "$tmp"
        return 1
    fi
    if ! rm -rf "$root/$brand" || ! cp -a "$tmp/theme" "$root/$brand"; then
        rm -rf "$tmp"
        return 1
    fi
    rm -rf "$tmp"
    chmod -R a+rX "$root/$brand" 2>/dev/null || true

    if command -v gtk-update-icon-cache >/dev/null 2>&1; then
        gtk-update-icon-cache -q -t -f "$root/$brand" >/dev/null 2>&1 || true
        [[ -d "$root/$base" ]] &&
            gtk-update-icon-cache -q -t -f "$root/$base" >/dev/null 2>&1 || true
    fi
}

# plasma-login-manager's greeter applies the user's Plasma look-and-feel as
# *defaults*, so the only thing missing for its power buttons is the icon theme
# key in the greeter's own kdeglobals — the same key the KCM's "synchronise
# Plasma settings" writes. Skip silently when plasma-login-manager is absent.
sync_greeter_icon_theme() {
    local theme="$1" home cfg
    getent passwd plasmalogin >/dev/null 2>&1 || return 0
    [[ $(id -u) -eq 0 ]] || return 0
    home=$(getent passwd plasmalogin | cut -d: -f6)
    [[ -n "$home" && -d "$home" ]] || return 0

    install -d -o plasmalogin -g plasmalogin -m 0700 "$home/.config" || return 1
    cfg="$home/.config/kdeglobals"
    kwriteconfig6 --file "$cfg" --group Icons --key Theme "$theme" || return 1
    chown plasmalogin:plasmalogin "$cfg" && chmod 0600 "$cfg"
}

# KDE look that the settings panels cannot express in one pass: the Willow
# Light icon pack (with original third-party brand icons), the Darkly style,
# Material-minimal window buttons, square maximised corners and a Dolphin that
# matches the rest of the desktop. Caelestia's own shell is deliberately out of
# scope here — it is a separate installer and lives in CAELESTIA.md. Every value
# is written per key, so a re-run updates only these settings and leaves
# anything else in the same config file alone.
section_appearance() {
    header "APPEARANCE — KDE polish (icons, window buttons, Dolphin)"

    if ! has_kde; then
        warn "No KDE Plasma session found — the appearance section only applies to KDE."
        return 0
    fi

    step "Icon pack parent (Papirus)" dnf -y install papirus-icon-theme

    # Papirus is not the active theme. Willow Light declares it as its parent
    # (Inherits=Papirus-Light,breeze) and deliberately ships only part of the
    # artwork, so Papirus fills the gaps Willow leaves (Kate, Ark and other
    # names the overlay does not carry). It is also the packaged fallback when
    # Willow is absent. The derived theme keeps the pack for KDE/Plasma/system
    # icons and re-adds the original vendor artwork of every application, so a
    # vendor logo is never restyled and an "orca-ide" cannot fuzzily resolve to
    # the screen reader. The login screen can read the theme from
    # /usr/share/icons.
    local icon_base icon_theme
    if icon_base=$(brand_base_theme); then
        icon_theme=$(brand_theme_id "$icon_base")
        step "Icon theme with original app icons ($icon_theme)" \
            install_brand_icon_theme "$icon_base" "$icon_theme"
        step "Icon theme for KDE apps" \
            kde_write kdeglobals Icons Theme "$icon_theme"
        step "Icon theme for the login screen" \
            sync_greeter_icon_theme "$icon_theme"
    else
        warn "No icon pack found (Willow Light or Papirus) — icons left untouched."
    fi

    # Darkly is the Qt style and KWin decoration behind the large outlined
    # buttons and the translucent Dolphin panes. Fedora carries it in a COPR:
    # guard the repo like asus-linux so a missing build for this release leaves
    # the rest of the section usable instead of wedging later dnf runs.
    local darkly=0
    if rpm -q darkly >/dev/null 2>&1; then
        darkly=1
    elif copr_enable_guarded deltacopy/darkly darkly darkly-qt6; then
        step "Darkly style + window decoration" dnf -y install darkly darkly-qt6
        rpm -q darkly >/dev/null 2>&1 && darkly=1
    else
        warn "Darkly COPR unusable on Fedora $FEDORA_VER — stock KDE style stays."
    fi

    # Buttons work with any decoration, so keep the minimal set even when the
    # Darkly COPR was unavailable: minimise, maximise, close, on the right.
    step "Window buttons (minimise / maximise / close)" \
        kde_write kwinrc org.kde.kdecoration2 ButtonsOnRight IAX
    step "No window buttons on the left" \
        kde_write kwinrc org.kde.kdecoration2 ButtonsOnLeft ""

    if [[ $darkly -eq 1 ]]; then
        step "Darkly widget style" \
            kde_write kdeglobals KDE widgetStyle darkly
        step "Darkly plasma style" \
            kde_write plasmarc Theme name darkly
        step "Darkly window decoration" \
            kde_write kwinrc org.kde.kdecoration2 library org.kde.darkly
        step "Darkly decoration theme" \
            kde_write kwinrc org.kde.kdecoration2 theme @darkly
        step "Window decoration shape and title" write_darkly_decoration
        step "Dolphin translucency and selection" write_darkly_dolphin_style
    fi

    # Dolphin's own keys do not depend on the style, so they land either way.
    step "Dolphin icon sizes and menu bar" write_dolphin_layout

    ok "Log out and back in (or restart Dolphin/KWin) for every window to pick this up."
}

# Proton VPN creates a NetworkManager link named proton0 (both its WireGuard and
# OpenVPN backends) and points it at Proton's internal resolver, 10.2.0.1 /
# 2a07:b944::2:1. That resolver does not speak DNS-over-TLS, so the strict
# DNSOverTLS=yes in the drop-in makes every lookup fail while the VPN is up.
# The resolver is only reachable through the encrypted tunnel, so plain DNS to
# it is not a leak: relax DoT for that link only and keep the strict setting for
# ordinary traffic. NetworkManager rebuilds the link on every connection, so the
# override has to run on each up event rather than once at install time.
write_privacy_vpn_dns_dispatcher() {
    local dir="${PRIVACY_DISPATCHER_DIR:-/etc/NetworkManager/dispatcher.d}"
    local dispatcher="$dir/90-privacy-vpn-dns"

    install -d -m 0755 "$dir"
    cat > "$dispatcher" <<'DISPATCHER'
#!/bin/bash
# Managed by fedora-postinstall.sh --with privacy.
# Proton VPN's internal resolver does not support DNS-over-TLS. Relax DoT for
# the tunnel link only; its queries are already encrypted by the VPN itself.
set -u
iface=${1:-}
action=${2:-}
case "$action" in
    up|vpn-up) ;;
    *) exit 0 ;;
esac
[[ -n "$iface" ]] || exit 0
command -v resolvectl >/dev/null 2>&1 || exit 0

# Both Proton backends name the link proton0. Fall back to the internal
# resolver address so a future rename does not silently reintroduce the bug.
case "$iface" in
    proton0) ;;
    *)
        dns=$(resolvectl dns "$iface" 2>/dev/null || true)
        case "$dns" in
            *10.2.0.1*|*2a07:b944::2:1*) ;;
            *) exit 0 ;;
        esac
        ;;
esac

# opportunistic keeps DoT where the resolver supports it and uses plain DNS
# otherwise, which is exactly what the resolver inside the tunnel needs.
for _ in 1 2 3 4 5; do
    resolvectl dnsovertls "$iface" opportunistic 2>/dev/null && break
    sleep 0.1
done
resolvectl flush-caches 2>/dev/null || true
exit 0
DISPATCHER
    chmod 0755 "$dispatcher"
    # NetworkManager ignores dispatcher scripts it does not own as root.
    chown root:root "$dispatcher" 2>/dev/null || true
    ok "VPN DNS dispatcher written: $dispatcher"
}

# NetworkManager re-sends per-link DNS settings every time its DNS state
# changes. Proton's protun plugin brings up the IPv6 killswitch link a couple
# of seconds after proton0, and NetworkManager then resets proton0's DoT to
# "default" (the strict global setting), undoing a one-shot resolvectl call.
# Keeping the exception in NetworkManager's own connection defaults makes every
# DNS update preserve opportunistic DoT on proton0 only.
write_privacy_vpn_dns_nm_conf() {
    local dir="${PRIVACY_NM_CONF_DIR:-/etc/NetworkManager/conf.d}"
    local conf="$dir/99-privacy-dns.conf"

    install -d -m 0755 "$dir"
    cat > "$conf" <<'NMCONF'
# Managed by fedora-postinstall.sh --with privacy.
# Proton VPN's tunnel resolver (proton0, 10.2.0.1 / 2a07:b944::2:1) does not
# speak DNS-over-TLS. Keep opportunistic DoT for that device only so it never
# falls back to the strict global DNSOverTLS=yes drop-in; all other links keep
# strict DoT from systemd-resolved.
[connection-privacy-proton-vpn]
match-device=interface-name:proton0
connection.dns-over-tls=1
NMCONF
    chmod 0644 "$conf"
    chown root:root "$conf" 2>/dev/null || true
    ok "VPN NetworkManager DNS drop-in written: $conf"
}

# Apply the hook immediately if Proton is already connected when the section
# runs, instead of waiting for the next connection.
apply_privacy_vpn_dns_now() {
    local dispatcher="${PRIVACY_DISPATCHER_DIR:-/etc/NetworkManager/dispatcher.d}/90-privacy-vpn-dns"
    [[ -x "$dispatcher" ]] || return 0
    if [[ -e /sys/class/net/proton0 ]]; then
        "$dispatcher" proton0 up || true
        ok "Applied VPN DNS compatibility to the active Proton VPN link"
    fi
}

# Called by the protonvpn section as well: installing the VPN on a machine that
# already uses the privacy section must not wait for a privacy re-run. The
# function guard keeps the extracted section testable on its own.
ensure_privacy_vpn_dns_compat() {
    [[ -f "$PRIVACY_DROPIN" ]] || return 0
    declare -F write_privacy_vpn_dns_dispatcher >/dev/null || return 0
    declare -F write_privacy_vpn_dns_nm_conf >/dev/null || return 0
    write_privacy_vpn_dns_dispatcher
    write_privacy_vpn_dns_nm_conf
    if command -v nmcli >/dev/null 2>&1; then
        nmcli general reload conf >/dev/null 2>&1 || true
    fi
    apply_privacy_vpn_dns_now
}

section_privacy() {
    header "PRIVACY — encrypted DNS (DNS-over-TLS via systemd-resolved)"

    local provider="${DNS_PROVIDER:-quad9}"
    local servers="${DNS_PROVIDERS[$provider]:-}"
    if [[ -z "$servers" ]]; then
        err "Unknown DNS provider: $provider (valid: quad9|cloudflare)"
        FAILED_STEPS+=("privacy: unknown DNS provider $provider")
        return 1
    fi

    # systemd-resolved ships with Fedora Workstation but is not enabled by
    # default; NetworkManager writes /etc/resolv.conf directly. Install it
    # defensively for minimal installs that stripped the package.
    if ! rpm -q systemd-resolved >/dev/null 2>&1; then
        step "systemd-resolved" dnf -y install systemd-resolved
    fi

    # Drop-in instead of editing resolved.conf: survives package upgrades and
    # is trivial to remove. DNSOverTLS=yes is strict (a server that cannot
    # complete the TLS handshake is not used) and FallbackDNS= is emptied so
    # resolved never silently falls back to plaintext servers.
    local dropin="$PRIVACY_DROPIN"
    install -d -m 0755 /etc/systemd/resolved.conf.d
    cat > "$dropin" <<RESOLVED
# Managed by fedora-postinstall.sh --with privacy
# Provider: $provider
[Resolve]
DNS=$servers
FallbackDNS=
DNSOverTLS=yes
DNSSEC=allow-downgrade
RESOLVED
    ok "resolved drop-in written: $dropin ($provider)"

    # Point /etc/resolv.conf at the resolved stub. A regular file (some minimal
    # images) is backed up once before it is replaced by the symlink.
    if [[ -f /etc/resolv.conf && ! -L /etc/resolv.conf ]]; then
        cp -a /etc/resolv.conf /etc/resolv.conf.pre-privacy
        warn "Backed up /etc/resolv.conf to /etc/resolv.conf.pre-privacy"
    fi
    step "Enable systemd-resolved" systemctl enable --now systemd-resolved
    ln -sfn ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
    ok "/etc/resolv.conf -> ../run/systemd/resolve/stub-resolv.conf"

    # The drop-in alone is not enough: NetworkManager keeps feeding DHCP DNS to
    # resolved as per-link servers, which resolve in parallel and win for routed
    # domains. Without this the router's plaintext resolver stays in the loop.
    lock_per_connection_dns

    # Proton's tunnel resolver cannot speak DoT, so keep strict DoT for the
    # normal links and relax it only for proton0 when the VPN connects.
    write_privacy_vpn_dns_dispatcher
    write_privacy_vpn_dns_nm_conf
    if section_enabled protonvpn || rpm -q proton-vpn-gnome-desktop >/dev/null 2>&1; then
        ok "Proton VPN: strict DoT for normal traffic, plain DNS only inside the encrypted tunnel"
    fi

    # NetworkManager may have started before resolved; reloading its config
    # loads the proton0 exception and its DNS state switches to the resolved
    # backend without dropping the connection.
    if command -v nmcli >/dev/null 2>&1; then
        nmcli general reload conf >/dev/null 2>&1 || true
        nmcli general reload dns-rc >/dev/null 2>&1 || true
    fi
    step "Restart systemd-resolved" systemctl restart systemd-resolved

    # A Proton connection may already be up when the section is re-run.
    apply_privacy_vpn_dns_now

    # Verify. A resolution failure is reported as a failed step; a missing DoT
    # marker is only a warning because the handshake may still be negotiating.
    if resolvectl query example.com >/dev/null 2>&1; then
        ok "DNS resolution works through systemd-resolved"
    else
        warn "resolvectl query failed — check 'resolvectl status' and $LOG_FILE"
        FAILED_STEPS+=("privacy: DNS resolution check failed")
    fi
    if resolvectl status 2>/dev/null | grep -Eq '\+DNSOverTLS|DNSOverTLS setting: yes'; then
        ok "DNS-over-TLS active"
    else
        warn "DNS-over-TLS not confirmed in 'resolvectl status' (may still be negotiating)"
    fi

    # Any remaining per-link server is a router that can still answer in
    # plaintext, which is exactly what this section is meant to prevent.
    local per_link
    per_link=$(resolvectl dns 2>/dev/null | grep -Ev '^[[:space:]]*Global:' |
        grep -E ':[[:space:]]+[^[:space:]]' || true)
    if [[ -n "$per_link" ]]; then
        warn "per-link DNS still configured — 'systemctl restart NetworkManager' and re-check"
    else
        ok "No per-link DNS servers — the drop-in is the only upstream"
    fi

    resolvectl status 2>/dev/null | grep -E 'Current DNS|DNS Servers|DNSOverTLS' | head -n 5 || true

    ok "Revert: rm -f $dropin && systemctl disable --now systemd-resolved"
    ok "        rm -f $PRIVACY_DISPATCHER_DIR/90-privacy-vpn-dns $PRIVACY_NM_CONF_DIR/99-privacy-dns.conf"
    ok "        ln -sfn ../run/NetworkManager/resolv.conf /etc/resolv.conf"
    ok "        bash $PRIVACY_STATE_DIR/privacy-dns-revert.sh && systemctl restart NetworkManager"
}

section_legion() {
    header "LEGION — Lenovo Legion power/fan control"

    # The firmware can reset the panel and the keyboard LED on resume like any
    # other laptop, and `base` already installs the generic sleep hook. Install
    # it here too so `--only legion` still restores both after sleeping.
    install_backlight_restore_hook

    # The mainline kernel now carries the whole Lenovo WMI stack under
    # drivers/platform/x86/lenovo/: wmi-gamezone.c (LENOVO_WMI_GAMEZONE) and
    # wmi-other.c (LENOVO_WMI_TUNING), both wired into ACPI_PLATFORM_PROFILE.
    # On a current Fedora kernel the power modes are already there natively.
    #
    # So we deliberately do NOT enable mrduarte/LenovoLegionLinux. Its last real
    # build was April 2025; the F43/F44 chroots are COPR auto-forks of that same
    # build rather than rebuilds. Shipping a 2025 DKMS module against a 2026
    # kernel means a rebuild that can fail on every kernel update, plus MOK
    # signing under Secure Boot — all to duplicate what the kernel does already.
    if [[ -e /sys/firmware/acpi/platform_profile ]]; then
        ok "Native power modes present — no third-party module needed"
        log "  current:   $(< /sys/firmware/acpi/platform_profile)"
        if [[ -e /sys/firmware/acpi/platform_profile_choices ]]; then
            log "  available: $(< /sys/firmware/acpi/platform_profile_choices)"
        fi
        ok "Switch with Fn+Q, your desktop's power panel, or: powerprofilesctl set <mode>"
        ok "Fan RPM readout:  dnf install lm_sensors && sensors-detect"
        return
    fi

    # Only worth the community module if the kernel genuinely does not cover it.
    warn "No /sys/firmware/acpi/platform_profile — the kernel does not drive this model."
    warn "Only in that case is the community module worth the maintenance cost:"
    warn "  dnf install dkms kernel-devel-\$(uname -r) openssl lm_sensors"
    warn "  git clone https://github.com/johnfanv2/LenovoLegionLinux"
    warn "  cd LenovoLegionLinux/kernel_module && make && sudo make dkms"
    warn "Confirmed models are roughly 2020–2023; newer Legions rely on the WMI drivers."
    if mokutil --sb-state 2>/dev/null | grep -qi "enabled"; then
        warn "Secure Boot is ON: that DKMS module must be signed with your MOK key"
    fi
    FAILED_STEPS+=("Legion power modes — no native platform_profile, manual build needed")
}

section_asus() {
    header "ASUS — asusctl + supergfxctl (asus-linux.org)"

    # The firmware resets the keyboard LED (and the panel) on resume, so the
    # boot step below is not enough. Install the generic sleep hook first: it
    # still lands if the COPR is unavailable and this section stops early.
    install_backlight_restore_hook

    # Actively built (last rebuild Jun 2026) and the COPR asus-linux.org itself
    # points at — there is no in-repo alternative for asusctl/supergfxctl.
    if ! copr_enable_guarded lukenukem/asus-linux asusctl supergfxctl asusctl-rog-gui; then
        err "asus-linux COPR unusable on Fedora $FEDORA_VER — section skipped"
        FAILED_STEPS+=("asusctl/supergfxctl — COPR has no packages for F$FEDORA_VER")
        return
    fi

    step "Install asusctl + supergfxctl + rog-control-center" \
        dnf -y install asusctl supergfxctl asusctl-rog-gui
    step "Enable services" bash -c \
        'systemctl enable --now asusd 2>/dev/null; systemctl enable --now supergfxd 2>/dev/null || true'

    # TUF/ROG keyboards expose the backlight as a plain LED class device. asusd
    # restores the Aura *effect* at boot but never the brightness, and TUF
    # firmware starts it at 0 (off) — so the keyboard stays dark until someone
    # presses the brightness key, which looks exactly like this section doing
    # nothing. Set it now and restore a sane level on every boot.
    local led=/sys/class/leds/asus::kbd_backlight
    if [[ -d "$led" ]]; then
        local rule=/etc/udev/rules.d/99-asus-kbd-backlight.rules
        if [[ -f "$rule" ]]; then
            ok "Keeping existing keyboard backlight rule"
        else
            cat > "$rule" <<'ASUSKBD'
# asusd restores the Aura effect but not the brightness, and the firmware boots
# with the keyboard backlight off. Restore a usable level (2 = med). It is a
# LED class device, so only asus::kbd_backlight is touched.
# Change it live with: asusctl leds set <off|low|med|high>
ACTION=="add", SUBSYSTEM=="leds", KERNEL=="asus::kbd_backlight", ATTR{brightness}="2"
ASUSKBD
            udevadm control --reload-rules 2>/dev/null || true
            ok "Keyboard backlight will be on (med) after every boot"
        fi

        # asusctl keeps asusd's own config in sync; the sysfs write is the
        # fallback for the odd boot where the daemon is not answering yet.
        step "Turn the keyboard backlight on" bash -c \
            'asusctl leds set med 2>/dev/null || echo 2 > /sys/class/leds/asus::kbd_backlight/brightness'
        ok "Keyboard backlight: $(cat "$led/brightness" 2>/dev/null || echo '?')/$(cat "$led/max_brightness" 2>/dev/null || echo '?')"
        ok "Change it live: asusctl leds set off|low|med|high"
    else
        warn "No asus::kbd_backlight LED on this machine: the firmware owns"
        warn "keyboard lighting here, so there is nothing to configure."
    fi

    ok "GUI: rog-control-center (lighting, fans) | GPU modes: supergfxctl -m <mode>"
    ok "TUF effects: asusctl aura effect <static|breathe|rainbow-cycle|...>"
}

section_battery() {
    header "BATTERY — charge threshold (Lenovo, ASUS, ThinkPad, anything that exposes it)"

    # Deliberately vendor-neutral, and that is the whole design.
    #
    # Lenovo (ideapad_laptop, thinkpad_acpi), ASUS (asus-wmi), Huawei
    # (huawei-wmi), System76 and Framework all register the SAME power_supply
    # attributes: charge_control_start_threshold / charge_control_end_threshold.
    # A per-vendor section would be N copies of one write to sysfs, gated on a
    # DMI string that says nothing about whether the feature is actually there —
    # plenty of Legions expose it and plenty of others do not, same model line.
    # What genuinely differs is which of three interfaces the firmware offers,
    # so that is detected at runtime and nothing is inferred from the vendor.
    #
    # Deliberately NOT TLP. TLP is the answer every forum gives for charge
    # thresholds and it is the wrong one here: it conflicts with
    # power-profiles-daemon, which Fedora ships by default and which backs the
    # GNOME/KDE power panels AND the platform_profile modes the 'legion'
    # section points at. Trading working Fn+Q power modes for a threshold that
    # a oneshot unit writes just as well is a bad deal.
    install_battery_limit_tool

    local iface
    iface=$(/usr/local/bin/battery-limit detect 2>/dev/null | awk '{print $1}')

    case "$iface" in
        range|end)
            ok "Charge threshold supported natively (interface: $iface)"
            ;;
        conservation)
            warn "Only ideapad conservation mode is exposed: an on/off switch, no free value."
            warn "The firmware picks the cap (~55-60%) and ignores any percentage you pass."
            ;;
        nobattery)
            warn "No system battery found — desktop or VM. Section skipped."
            rm -f /usr/local/bin/battery-limit
            return
            ;;
        *)
            warn "This machine's firmware exposes no charge-threshold interface."
            warn "Checked: charge_control_end_threshold on every power_supply battery,"
            warn "         and ideapad_acpi conservation_mode."
            warn "Some models only expose it once the vendor module is loaded:"
            warn "  Lenovo Legion 2020-2023 → LenovoLegionLinux (see the 'legion' section)"
            warn "  ASUS                    → asusctl/asus-wmi (--with asus)"
            warn "Nothing to persist, so no service was installed."
            rm -f /usr/local/bin/battery-limit
            return
            ;;
    esac

    # Re-running must not silently overwrite a threshold the user has since
    # tuned by hand — the whole point of the config file is that it outlives
    # this script.
    if [[ -f /etc/default/battery-limit ]]; then
        ok "Keeping existing setting: $(grep -s '^BATTERY_STOP' /etc/default/battery-limit)"
    else
        cat > /etc/default/battery-limit <<'BATCONF'
# Stop charging at this percentage. 100 disables the cap (travel mode).
# Change it with:  sudo battery-limit 80   /   sudo battery-limit full
BATTERY_STOP_THRESHOLD=80
BATCONF
        ok "Default cap set to 80%"
    fi

    install_battery_limit_service

    step "Apply charge threshold now" /usr/local/bin/battery-limit apply
    /usr/local/bin/battery-limit status | while read -r l; do ok "  $l"; done

    ok "Change it anytime:  sudo battery-limit 80   |   travel: sudo battery-limit full"
    ok "Check it:           battery-limit status"

    # Two conflicts worth naming while the user is looking at the output.
    if has_gnome; then
        warn "GNOME's Settings > Power has its own 'Battery charge limit' toggle."
        warn "It writes the same sysfs attribute — set it in ONE place, not both."
    fi
    if command -v asusctl >/dev/null 2>&1; then
        warn "asusctl is installed and asusd also manages the charge limit."
        warn "Keep them in sync ('asusctl -c 80') or asusd will win at boot."
    fi

    # Capping forever is correct for the cell and wrong for the gauge.
    warn "Capped batteries drift out of calibration: the percentage readout slowly"
    warn "lies because the gauge never sees a full charge. Every few months run"
    warn "'sudo battery-limit full', charge to 100%, then set the cap back."
}

# The runtime tool. Self-contained on purpose: it is also what the systemd unit
# and the udev rule invoke, long after this installer has exited.
install_battery_limit_tool() {
    cat > /usr/local/bin/battery-limit <<'BATLIM'
#!/usr/bin/env bash
# battery-limit — cap charging to protect the cell.
#
#   battery-limit             show current state
#   battery-limit 80          stop charging at 80% (persisted across reboots)
#   battery-limit full        charge to 100% (travel mode, persisted)
#   battery-limit apply       re-apply the saved value (systemd/udev entry point)
#   battery-limit detect      print "<interface> <battery path>" for scripts
#
# Works on any laptop whose driver exposes the standard power_supply controls:
# Lenovo, ASUS, ThinkPad, Huawei, System76, Framework.
set -uo pipefail

CONF=/etc/default/battery-limit

# Read a sysfs attribute, empty string if it is missing or unreadable.
#
# This exists because $(< "$f" 2>/dev/null) does NOT do what it looks like.
# $(<file) is a bash fast path only when the redirection is the ONLY thing
# inside the substitution; adding 2>/dev/null turns it into a command
# substitution running an empty command, which yields an empty string for
# every file — including ones that read perfectly well. Silent, and it would
# have made every verify() below pass an empty value against its target.
readval() {
    [[ -r "$1" ]] || return 1
    printf '%s' "$(< "$1")"
}

# The node is not always BAT0 — BAT1, BATT and CMB0 all ship in the wild, and
# /sys/class/power_supply also lists AC adapters and USB-PD ports. Filter on
# the type attribute, then drop scope=Device: wireless mice and controllers
# register as type=Battery too, and capping a mouse is not the goal.
batteries() {
    local p scope
    for p in /sys/class/power_supply/*; do
        [[ -r "$p/type" ]] || continue
        [[ "$(< "$p/type")" == "Battery" ]] || continue
        scope=""
        [[ -r "$p/scope" ]] && scope=$(< "$p/scope")
        [[ "$scope" == "Device" ]] && continue
        printf '%s\n' "$p"
    done
}

conservation_node() {
    local n
    for n in /sys/bus/platform/drivers/ideapad_acpi/*/conservation_mode; do
        [[ -e "$n" ]] && { printf '%s\n' "$n"; return 0; }
    done
    return 1
}

iface_for() {
    local bat="$1"
    if [[ -e "$bat/charge_control_start_threshold" && -e "$bat/charge_control_end_threshold" ]]; then
        echo range
    elif [[ -e "$bat/charge_control_end_threshold" ]]; then
        echo end
    elif conservation_node >/dev/null; then
        echo conservation
    else
        echo none
    fi
}

first_battery() { batteries | head -n1; }

detect() {
    local bat
    bat=$(first_battery)
    [[ -z "$bat" ]] && { echo "nobattery -"; return; }
    echo "$(iface_for "$bat") $bat"
}

read_conf() {
    local v=80
    [[ -r "$CONF" ]] && v=$(awk -F= '/^BATTERY_STOP_THRESHOLD=/{gsub(/[^0-9]/,"",$2); print $2}' "$CONF")
    [[ "$v" =~ ^[0-9]+$ ]] || v=80
    (( v < 1 || v > 100 )) && v=80
    echo "$v"
}

write_conf() {
    cat > "$CONF" <<EOF
# Stop charging at this percentage. 100 disables the cap (travel mode).
# Change it with:  sudo battery-limit 80   /   sudo battery-limit full
BATTERY_STOP_THRESHOLD=$1
EOF
}

# Writing a value that is already set still emits a sysfs change event, and the
# udev rule that calls this script listens for exactly those. Skipping the
# no-op write is what keeps that from looping.
poke() {
    local node="$1" val="$2"
    [[ -e "$node" ]] || return 1
    [[ "$(readval "$node")" == "$val" ]] && return 0
    printf '%s\n' "$val" > "$node" 2>/dev/null
}

apply_to() {
    local bat="$1" stop="$2" iface start
    iface=$(iface_for "$bat")

    case "$iface" in
        range)
            # Order matters. Both drivers reject a write that would put start
            # above end, so going UP fails if start is written first and going
            # DOWN fails if end is. Dropping start to 0 first (always legal,
            # means "no start threshold") makes either direction valid.
            start=0
            (( stop > 5 && stop < 100 )) && start=$(( stop - 5 ))
            poke "$bat/charge_control_start_threshold" 0
            poke "$bat/charge_control_end_threshold" "$stop"
            poke "$bat/charge_control_start_threshold" "$start"
            ;;
        end)
            poke "$bat/charge_control_end_threshold" "$stop"
            ;;
        conservation)
            local node
            node=$(conservation_node) || return 1
            if (( stop >= 100 )); then poke "$node" 0; else poke "$node" 1; fi
            ;;
        *)
            return 1
            ;;
    esac

    # Never trust the write. Drivers accept only certain values on some models
    # and fail with EINVAL on the rest; an unverified write reports success
    # while the battery keeps charging to 100%.
    verify "$bat" "$stop"
}

verify() {
    local bat="$1" want="$2" got iface
    iface=$(iface_for "$bat")
    case "$iface" in
        range|end) got=$(readval "$bat/charge_control_end_threshold") ;;
        conservation)
            got=$(readval "$(conservation_node)")
            [[ "$got" == "1" && "$want" -lt 100 ]] && return 0
            [[ "$got" == "0" && "$want" -ge 100 ]] && return 0
            return 1
            ;;
        *) return 1 ;;
    esac
    [[ "$got" == "$want" ]]
}

need_root() {
    [[ $EUID -eq 0 ]] && return 0
    exec sudo -- "$0" "$@"
}

status() {
    local bat iface stop cap
    bat=$(first_battery)
    if [[ -z "$bat" ]]; then echo "no system battery found"; return 1; fi
    iface=$(iface_for "$bat")
    cap=$(readval "$bat/capacity")
    stop=$(read_conf)

    echo "battery:   ${bat##*/} (${cap:-?}% now)"
    echo "interface: $iface"
    case "$iface" in
        range|end)
            echo "cap:       $(readval "$bat/charge_control_end_threshold")% (configured: ${stop}%)"
            ;;
        conservation)
            if [[ "$(readval "$(conservation_node)")" == "1" ]]; then
                echo "cap:       conservation mode ON (firmware picks ~55-60%)"
            else
                echo "cap:       conservation mode OFF (charges to 100%)"
            fi
            ;;
        *) echo "cap:       unsupported on this hardware" ;;
    esac
    systemctl is-enabled battery-limit.service &>/dev/null &&
        echo "at boot:   enabled" || echo "at boot:   not enabled"
}

case "${1:-status}" in
    status|"")  status ;;
    detect)     detect ;;
    apply)
        need_root "$@"
        stop=$(read_conf); rc=0
        while read -r bat; do
            apply_to "$bat" "$stop" || rc=1
        done < <(batteries)
        exit $rc
        ;;
    full|100)
        need_root "$@"
        write_conf 100
        rc=0
        while read -r bat; do apply_to "$bat" 100 || rc=1; done < <(batteries)
        (( rc == 0 )) && echo "travel mode: charging to 100%"
        status
        exit $rc
        ;;
    [0-9]|[0-9][0-9])
        need_root "$@"
        want="$1"
        if (( want < 40 )); then
            echo "refusing ${want}%: below ~40% the cap fights normal use and the" >&2
            echo "gauge decalibrates fast. 60-80 is the useful range." >&2
            exit 1
        fi
        write_conf "$want"
        rc=0
        while read -r bat; do apply_to "$bat" "$want" || rc=1; done < <(batteries)
        if (( rc != 0 )); then
            echo "the driver rejected ${want}% — some firmware accepts only fixed steps" >&2
            echo "(often 60/80/100). Try one of those." >&2
        fi
        status
        exit $rc
        ;;
    -h|--help)
        echo "usage: battery-limit {status|<40-100>|full|apply|detect}"
        ;;
    *)
        echo "usage: battery-limit {status|<40-100>|full|apply|detect}" >&2
        exit 1
        ;;
esac
BATLIM
    chmod +x /usr/local/bin/battery-limit
}

# sysfs thresholds do not survive a reboot, and several drivers drop them across
# suspend or when the AC adapter is re-plugged. Boot alone is not enough.
install_battery_limit_service() {
    cat > /etc/systemd/system/battery-limit.service <<'BATSVC'
[Unit]
Description=Apply battery charge threshold
Documentation=man:systemd.sleep(7)
After=suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
ConditionPathExists=/usr/local/bin/battery-limit

[Service]
Type=oneshot
ExecStart=/usr/local/bin/battery-limit apply
RemainAfterExit=no

[Install]
WantedBy=multi-user.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
BATSVC

    # WantedBy=multi-user covers boot; the sleep targets combined with After=
    # make the same unit run on the way OUT of suspend, which is when several
    # ideapad and asus-wmi models have quietly reset the threshold.
    #
    # The udev rule catches the third case: the battery being re-added on an AC
    # transition. It starts the unit rather than running the tool directly so
    # udev is not blocked on sysfs writes, and apply skips no-op writes so the
    # change event it would otherwise emit cannot feed back into this rule.
    cat > /etc/udev/rules.d/99-battery-limit.rules <<'BATUDEV'
ACTION=="add|change", SUBSYSTEM=="power_supply", ATTR{type}=="Battery", \
    RUN+="/usr/bin/systemctl start --no-block battery-limit.service"
BATUDEV

    step "Enable battery-limit at boot and after resume" bash -c \
        'systemctl daemon-reload && systemctl enable battery-limit.service && udevadm control --reload-rules'
}

section_distrobox() {
    header "DISTROBOX — containerized dev environments (Podman-backed)"

    step "Install distrobox" dnf -y install distrobox

    # DistroShelf over BoxBuddy: it covers container status, package install,
    # fine-grained export management and cloning, and it already shipped
    # Distrobox v2 compatibility. Both are GTK4/libadwaita and both are on
    # Flathub, so the deciding factor is scope and upkeep, not stack.
    step "Flatpak + Flathub" ensure_flatpak
    step "DistroShelf (Distrobox GUI)" \
        flatpak install -y --noninteractive flathub com.ranfdev.DistroShelf

    ok "Create an env when you need one:  distrobox create -n <name> -i <image>"
    ok "Enter it:                          distrobox enter <name>"
}

section_solaar() {
    header "SOLAAR — Logitech HID++ devices"
    step "Solaar (Logitech HID++)" dnf -y install solaar
    ok "Solaar: Logitech Unifying/Bolt/USB/Bluetooth — battery, pairing, per-device settings"
}

section_piper() {
    header "PIPER — gaming mice (ratbagd)"
    step "Piper + ratbagd" dnf -y install piper libratbag-ratbagd
    ok "Piper: gaming mice (Logitech G, ASUS ROG, SteelSeries, Roccat) — DPI, buttons, LEDs"
    ok "Piper's GUI can expose fewer buttons than the mouse has — 'ratbagctl' reaches all of them"
    ok "Wireless mice are often configurable only while cabled; settings persist in onboard memory"
}

section_openrgb() {
    header "OPENRGB — RGB lighting"
    step "OpenRGB" dnf -y install openrgb
    ok "OpenRGB: motherboard and RAM controllers may also need 'modprobe i2c-dev'"
}

section_input-remapper() {
    header "INPUT-REMAPPER — key/mouse remapping"
    step "input-remapper" dnf -y install input-remapper
    # input-remapper is split GUI/daemon: the GUI only writes presets, the
    # service is what actually applies them.
    step_soft "Enable input-remapper daemon" \
        systemctl enable --now input-remapper.service
}

section_openmouse() {
    header "OPENMOUSE — native mouse tuning for Logitech, Razer and ODM mice"

    # OpenMouse Desktop is a native GPUI/Rust app that talks to the mouse over
    # hidraw. Unlike the browser panel it needs no Chromium/WebHID and no
    # OpenMouse Bridge, which the web version requires for Razer's protected
    # collections and for many ODM mice (Ajazz, Attack Shark, VXE, ATK...).
    #
    # It is not a driver either: it writes DPI, polling rate, buttons, macros
    # and lighting to the device's onboard memory. That makes it the only tool
    # here that also reaches cheap 2.4 GHz ODM receivers, which Solaar (HID++)
    # and Piper/ratbagd do not. Runtime libraries are the ones the release
    # README lists for Fedora.
    step "OpenMouse Desktop runtime libraries" dnf -y install \
        systemd-libs libxkbcommon libxkbcommon-x11 libxcb libwayland-client \
        vulkan-loader polkit curl tar

    local group
    group=$(id -gn "$REAL_USER")
    step "OpenMouse Desktop directories" install -d \
        -o "$REAL_USER" -g "$group" -m 0755 \
        "$REAL_HOME/.local/share/openmouse-desktop" "$REAL_HOME/.local/bin" \
        "$REAL_HOME/.local/share/applications"

    # The app updates itself in place, so the install directory must belong to
    # the desktop user; a root-owned /opt copy would make that update fail.
    step "OpenMouse Desktop (latest Linux tarball, SHA-256 verified)" \
        install_latest_github_tarball_user "OpenMouse-Project/Desktop" \
        "openmouse-desktop-linux-x86_64.tar.gz" \
        "$REAL_HOME/.local/share/openmouse-desktop"

    step "OpenMouse Desktop command link" ln -sfn \
        "$REAL_HOME/.local/share/openmouse-desktop/openmouse-desktop" \
        "$REAL_HOME/.local/bin/openmouse-desktop"

    # /dev/hidraw* is root-only by default and the settings live on the vendor
    # collection, not on the mouse collection. The helper opens only the
    # hidraw nodes of USB devices that expose a mouse interface, so a combo
    # receiver's keyboard side never lands in the ACL. TAG+="uaccess" is enough
    # on Fedora, where systemd-logind always turns it into a seat ACL.
    local rule helper
    rule=$(mktemp)
    helper=$(mktemp)
    cat > "$helper" <<'OPENMOUSE_HELPER'
#!/bin/sh
# OpenMouse Desktop udev helper for /etc/udev/rules.d/69-openmouse-desktop.rules;
# safe to delete with it. Succeeds when the hidraw device at sysfs path $1
# belongs to a USB device with a mouse interface: a boot-protocol mouse, or a
# HID interface whose report descriptor has a Generic Desktop Mouse collection.
dev=$(readlink -f "$1/device") || exit 1
while [ ! -f "$dev/bNumInterfaces" ]; do
    [ "$dev" != / ] || exit 1
    dev=$(dirname "$dev")
done
interfaces="$dev/${dev##*/}:"
want=$(($(cat "$dev/bNumInterfaces")))

# Whether report descriptor $1 has a Generic Desktop Mouse application
# collection. Parses HID items, so a Report ID between the Usage Page and the
# Usage, or a 2-byte Usage Page, still counts. Short usages take the Usage
# Page in force at the main item; 4-byte usages carry their own.
is_mouse_descriptor() {
    set -- $(od -An -tu1 -v "$1")
    page=0
    usages=""
    while [ "$#" -gt 0 ]; do
        prefix=$1
        shift
        if [ "$prefix" -eq 254 ]; then
            [ "$#" -ge 2 ] || return 1
            skip=$(($1 + 2))
            [ "$#" -ge "$skip" ] || return 1
            shift "$skip"
            continue
        fi
        size=$((prefix & 3))
        [ "$size" -eq 3 ] && size=4
        [ "$#" -ge "$size" ] || return 1
        value=0
        byte=0
        while [ "$byte" -lt "$size" ]; do
            value=$((value | ($1 << (8 * byte))))
            shift
            byte=$((byte + 1))
        done
        kind=$(((prefix >> 2) & 3))
        case "$kind:$((prefix >> 4))" in
            1:0) page=$value ;;
            2:0)
                if [ "$size" -eq 4 ]; then usages="$usages $value"; else usages="$usages s$value"; fi
                ;;
            0:10)
                if [ "$value" -eq 1 ]; then
                    for usage in $usages; do
                        case "$usage" in s*) usage=$(((page << 16) | ${usage#s})) ;; esac
                        [ "$usage" -eq 65538 ] && return 0
                    done
                fi
                ;;
        esac
        [ "$kind" -eq 0 ] && usages=""
    done
    return 1
}

# On hotplug the interfaces, and the report descriptors under them, appear
# one by one: wait (up to a second) until every interface and every HID
# interface's descriptor is there.
complete() {
    count=0
    for interface in "$interfaces"*; do
        [ -e "$interface" ] || return 1
        count=$((count + 1))
        [ "$(cat "$interface/bInterfaceClass" 2>/dev/null)" = 03 ] || continue
        for descriptor in "$interface"/*/report_descriptor; do
            [ -e "$descriptor" ] || return 1
        done
    done
    [ "$count" -ge "$want" ]
}
tries=0
until complete || [ "$tries" -ge 10 ]; do
    tries=$((tries + 1))
    sleep 0.1
done

for interface in "$interfaces"*; do
    [ "$(cat "$interface/bInterfaceClass" 2>/dev/null)" = 03 ] || continue
    [ "$(cat "$interface/bInterfaceProtocol" 2>/dev/null)" = 02 ] && exit 0
    for descriptor in "$interface"/*/report_descriptor; do
        [ -r "$descriptor" ] && is_mouse_descriptor "$descriptor" && exit 0
    done
done
exit 1
OPENMOUSE_HELPER
    cat > "$rule" <<'OPENMOUSE_RULE'
# OpenMouse Desktop: let the signed-in user reach mice over hidraw.
# Installed by fedora-postinstall; safe to delete on uninstall.
# Every hidraw node of a USB device with a mouse interface (a mouse or its
# receiver), including the vendor interface its settings go through.
SUBSYSTEM=="hidraw", SUBSYSTEMS=="usb", PROGRAM="/bin/sh /etc/udev/openmouse-desktop-is-mouse %S%p", TAG+="uaccess"
OPENMOUSE_RULE
    step "OpenMouse hidraw udev helper" install -D -m 0644 "$helper" \
        /etc/udev/openmouse-desktop-is-mouse
    step "OpenMouse hidraw udev rule" install -D -m 0644 "$rule" \
        /etc/udev/rules.d/69-openmouse-desktop.rules
    rm -f "$rule" "$helper"
    step_soft "Reload udev rules" udevadm control --reload-rules
    step_soft "Apply OpenMouse udev rule to connected mice" \
        udevadm trigger --subsystem-match=hidraw --action=change
    udevadm settle --timeout=5 || true

    local tmp
    tmp=$(mktemp)
    cat > "$tmp" <<EOF
[Desktop Entry]
Type=Application
Name=OpenMouse Desktop
Comment=Configure gaming mice and keyboards
Exec="$REAL_HOME/.local/share/openmouse-desktop/openmouse-desktop"
Icon=$REAL_HOME/.local/share/openmouse-desktop/openmouse-app-icon.png
Terminal=false
Categories=Utility;Settings;HardwareSettings;
EOF
    step "OpenMouse Desktop menu entry" install -D \
        -o "$REAL_USER" -g "$group" -m 0644 "$tmp" \
        "$REAL_HOME/.local/share/applications/app.openmouse.desktop.desktop"
    rm -f "$tmp"

    ok "Pick your mouse in the app; DPI, polling, buttons and lighting are written to its onboard memory."
    ok "Autostart is off by default: enable it in the app for per-game profiles and tray battery."
    ok "$UPDATE_NOTICE"
}

section_printing() {
    header "PRINTING — printers and scanners over IPP/eSCL (no vendor drivers)"

    # Driverless is the whole point: CUPS speaks IPP Everywhere to modern
    # printers and SANE speaks eSCL/AirScan to network scanners, so there is no
    # vendor driver, no PPD and nothing to break on the next CUPS major. USB
    # multifunction devices work over IPP too, through ipp-usb.
    step "Printing stack (CUPS + IPP)" dnf -y install cups cups-filters ipp-usb
    step "Scanner stack (SANE + AirScan/eSCL)" \
        dnf -y install sane-backends sane-airscan

    # A configuration GUI per desktop, not both: KDE already has Print Manager
    # and Skanlite; everything else gets the GTK pair.
    if has_kde; then
        step "KDE Print Manager + Skanlite" \
            dnf -y install plasma-print-manager skanlite
    else
        step "Printer settings + Simple Scan" \
            dnf -y install system-config-printer simple-scan
    fi

    # cups.socket is what actually starts CUPS on demand, and avahi's socket is
    # how AirScan/AirPrint find devices on the LAN; neither needs a reboot.
    step "Enable CUPS (socket activation)" systemctl enable --now cups.socket
    step "Enable mDNS discovery (Avahi)" systemctl enable --now avahi-daemon.socket

    # mDNS discovery needs UDP 5353. Without it Avahi can run but the firewall
    # silently drops multicast, so network printers/scanners never appear in
    # desktop settings or in 'driverless'. Idempotent; no-op when firewalld is
    # not active.
    if command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
        step_soft "Allow mDNS in the firewall (printer/scanner discovery)" \
            firewall-cmd --permanent --add-service=mdns
        step_soft "Reload firewall for mDNS" firewall-cmd --reload
    fi

    ok "Printers appear in system settings; scanners appear in the scanner app, no driver install needed."
}


# ProtonPlus stores its preferences in the Flatpak's GSettings keyfile. Enable
# its boot-time tool update ("check-updates-on-boot") and mirror the systemd
# user units the app creates, so Proton-GE/CachyOS/DW-Proton do not silently
# go stale between manual launches. Runs as the desktop user; safe to re-run.
protonplus_enable_boot_updates() {
    local uid unit_dir interval bg_updates bg_freq
    [[ -n "$REAL_USER" && "$REAL_USER" != "root" && -n "$REAL_HOME" && -d "$REAL_HOME" ]] || return 1
    uid=$(id -u "$REAL_USER") || return 1
    unit_dir="$REAL_HOME/.config/systemd/user"

    runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
        flatpak run --command=gsettings com.vysp3r.ProtonPlus \
        set com.vysp3r.ProtonPlus.State check-updates-on-boot true || return 1

    # Keep any background-update interval the user already configured.
    bg_updates=$(runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
        flatpak run --command=gsettings com.vysp3r.ProtonPlus \
        get com.vysp3r.ProtonPlus.State background-updates 2>/dev/null |
        tr -d "[:space:]'\"") || bg_updates=false
    bg_freq=$(runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
        flatpak run --command=gsettings com.vysp3r.ProtonPlus \
        get com.vysp3r.ProtonPlus.State background-updates-frequency 2>/dev/null |
        tr -d "[:space:]'\"") || bg_freq=1h
    interval=""
    if [[ "$bg_updates" == "true" ]]; then
        case "$bg_freq" in
            1h|3h|6h|12h) interval="$bg_freq" ;;
            *) interval="1h" ;;
        esac
    fi

    runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" bash -c '
        unit_dir=$1 service=$2 timer=$3 interval=$4
        mkdir -p "$unit_dir" || exit 1
        cat > "$service" <<"UNIT"
[Unit]
Description=ProtonPlus

[Service]
Type=oneshot
ExecStart=/usr/bin/flatpak run com.vysp3r.ProtonPlus update all
UNIT
        {
            printf "%s\n" "[Unit]" "Description=ProtonPlus" "" "[Timer]" "OnBootSec=1min"
            [[ -n "$interval" ]] && printf "OnUnitActiveSec=%s\n" "$interval"
            printf "%s\n" "Persistent=true" "" "[Install]" "WantedBy=timers.target"
        } > "$timer" || exit 1
        mkdir -p "$unit_dir/timers.target.wants" || exit 1
        ln -sfn "$timer" "$unit_dir/timers.target.wants/protonplus.timer"
    ' _ "$unit_dir" "$unit_dir/protonplus.service" "$unit_dir/protonplus.timer" "$interval" || return 1

    # With an active user manager, load and start the timer right away;
    # without one the wants symlink still enables it at the next login.
    if [[ -S "/run/user/$uid/bus" ]]; then
        runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
            XDG_RUNTIME_DIR="/run/user/$uid" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
            systemctl --user daemon-reload || return 1
        runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
            XDG_RUNTIME_DIR="/run/user/$uid" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
            systemctl --user enable protonplus.timer || return 1
        runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" \
            XDG_RUNTIME_DIR="/run/user/$uid" \
            DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
            systemctl --user restart protonplus.timer || return 1
    fi
}

section_gametweaks() {
    header "GAMING TWEAKS — gamescope, MangoHud, overlays, proton tools and kernel tweaks"

    step "gamescope" dnf -y install gamescope
    step "MangoHud" dnf -y install mangohud

    # MangoHud's Vulkan layer is arch-specific: without the i686 build the
    # overlay silently never appears in 32-bit games (many older Steam titles).
    step_soft "32-bit graphics stack (MangoHud overlay included)" dnf -y install \
        mesa-vulkan-drivers.i686 mesa-dri-drivers.i686 mangohud.i686

    step "GOverlay (graphical MangoHud configurator)" dnf -y install goverlay
    step "vkBasalt" dnf -y install vkBasalt
    step "GameMode" dnf -y install gamemode
    step "protontricks" dnf -y install protontricks

    step "Flatpak + Flathub" ensure_flatpak
    step "ProtonPlus (GE-Proton manager)" \
        flatpak install -y --noninteractive flathub com.vysp3r.ProtonPlus
    step_soft "ProtonPlus: update tools on boot" protonplus_enable_boot_updates

    ok "Tip: launch options →  gamescope -f -- mangohud %command%"
    ok "Configure MangoHud graphically with GOverlay"

    # sched_ext schedulers run on Fedora's STOCK kernel (6.12+) — no custom
    # kernel needed, Secure Boot stays happy. scx_lavd is latency-oriented
    # (developed for the Steam Deck; benefits dual-CCD X3D CPUs).
    #
    # Design: INSTALLED but NOT enabled. Latency schedulers help games and
    # hurt long compiles, so this is a switch you flip, not a setting you set.
    step "Install SCX schedulers" dnf -y install scx-scheds
    if [[ -f /etc/default/scx ]]; then
        sed -i 's/^SCX_SCHEDULER=.*/SCX_SCHEDULER=scx_lavd/' /etc/default/scx \
            2>/dev/null || echo 'SCX_SCHEDULER=scx_lavd' >> /etc/default/scx
    else
        echo 'SCX_SCHEDULER=scx_lavd' > /etc/default/scx
    fi

    # Install the toggle helper
    cat > /usr/local/bin/scx-toggle <<'SCXT'
#!/usr/bin/env bash
# scx-toggle — flip the scx_lavd gaming scheduler on/off
# on/off      = this session only
# boot-on/off = persist across reboots
# status      = show current scheduler state
set -uo pipefail
case "${1:-status}" in
    on)       sudo systemctl start scx && echo "scx_lavd ACTIVE (session)" ;;
    off)      sudo systemctl stop scx && echo "default scheduler restored" ;;
    boot-on)  sudo systemctl enable --now scx && echo "scx_lavd ACTIVE + enabled at boot" ;;
    boot-off) sudo systemctl disable --now scx && echo "default scheduler, disabled at boot" ;;
    status)
        if systemctl is-active scx &>/dev/null; then
            echo "scheduler: scx_lavd (ACTIVE)"
        else
            echo "scheduler: kernel default (EEVDF)"
        fi
        systemctl is-enabled scx &>/dev/null && echo "boot: enabled" || echo "boot: disabled"
        ;;
    *) echo "usage: scx-toggle {on|off|boot-on|boot-off|status}"; exit 1 ;;
esac
SCXT
    chmod +x /usr/local/bin/scx-toggle
    ok "Installed 'scx-toggle' — game session: scx-toggle on | compile session: scx-toggle off"
    ok "Not enabled by default. Check anytime: scx-toggle status"

    # --- GameMode integration: scx_lavd flips on when a game starts ---------
    # GameMode's start/end hooks run as the user, so grant passwordless
    # rights for exactly two commands: starting and stopping the scx unit.
    cat > /etc/sudoers.d/scx-gamemode <<SUDO
# Allow GameMode hooks to toggle the scx scheduler without a password.
# Scoped to exactly these two commands — nothing else.
${REAL_USER} ALL=(root) NOPASSWD: /usr/bin/systemctl start scx, /usr/bin/systemctl stop scx
SUDO
    chmod 0440 /etc/sudoers.d/scx-gamemode
    if visudo -cf /etc/sudoers.d/scx-gamemode >/dev/null 2>&1; then
        ok "sudoers rule for GameMode hooks (scoped to scx start/stop only)"
    else
        rm -f /etc/sudoers.d/scx-gamemode
        err "sudoers validation failed — GameMode auto-toggle disabled"
        FAILED_STEPS+=("scx-gamemode sudoers rule")
    fi

    # Hook scx into GameMode: any game launched with GameMode (or Feral's
    # gamemoderun) automatically gets scx_lavd; it reverts when the game exits.
    if [[ -f /etc/sudoers.d/scx-gamemode ]]; then
        if [[ ! -f /etc/gamemode.ini ]] || ! grep -q "scx-toggle" /etc/gamemode.ini; then
            cat >> /etc/gamemode.ini <<'GMODE'

[custom]
start=/usr/local/bin/scx-toggle on
end=/usr/local/bin/scx-toggle off
GMODE
            ok "GameMode hooks: scx_lavd auto-starts with games, auto-stops after"
            ok "Use per-game in Steam:  gamemoderun %command%"
            ok "Combine with the rest: gamescope -f -- gamemoderun mangohud %command%"
        else
            ok "GameMode scx hooks already configured"
        fi
    fi

    # Some Windows games under Proton trigger x86 split-lock detection and
    # get throttled to unplayable framerates. SteamOS/Nobara disable it.
    # (No compile-time cost — safe to leave permanently on.)
    if ! grep -q "split_lock_detect=off" /proc/cmdline; then
        step "Disable split-lock throttling (kernel arg)" \
            grubby --update-kernel=ALL --args="split_lock_detect=off"
        warn "split_lock_detect=off applies after reboot"
    else
        ok "split_lock_detect=off already active"
    fi

    # SteamOS/Nobara-style: some titles exhaust the default mmap count.
    # Idempotent AND self-healing: fix the value even if the file already
    # exists with a wrong number, while preserving any other user tuning in it.
    if grep -qx 'vm.max_map_count=2147483642' /etc/sysctl.d/99-gaming.conf 2>/dev/null; then
        ok "vm.max_map_count already at the SteamOS value"
    else
        if ! grep -q '^vm.max_map_count=' /etc/sysctl.d/99-gaming.conf 2>/dev/null; then
            echo "vm.max_map_count=2147483642" >> /etc/sysctl.d/99-gaming.conf
        else
            sed -i 's/^vm.max_map_count=.*/vm.max_map_count=2147483642/' /etc/sysctl.d/99-gaming.conf
        fi
        sysctl --system >/dev/null 2>&1 || true
        ok "vm.max_map_count raised (SteamOS value — fixes crashes in some titles)"
    fi
}


section_heroic() {
    header "HEROIC — GOG / Epic / Amazon library launcher"

    step "Flatpak + Flathub" ensure_flatpak
    step "Install Heroic Games Launcher" \
        flatpak install -y --noninteractive flathub com.heroicgameslauncher.hgl

    ok "GOG Galaxy has no Linux client yet (announced Jul 2026, no release date)"
    ok "Overlaps Lutris — Heroic is store-first (log in, install, play);"
    ok "Lutris is the full platform (emulators, install scripts, custom runners)."
}


section_gimp() {
    header "GIMP — raster image editor"
    step "Flatpak + Flathub" ensure_flatpak
    step "GIMP" flatpak install -y --noninteractive flathub org.gimp.GIMP
}

section_inkscape() {
    header "INKSCAPE — vector graphics editor"
    step "Flatpak + Flathub" ensure_flatpak
    step "Inkscape" flatpak install -y --noninteractive flathub org.inkscape.Inkscape
}

section_krita() {
    header "KRITA — digital painting and animation"
    step "Flatpak + Flathub" ensure_flatpak
    step "Krita (digital painting)" flatpak install -y --noninteractive flathub org.kde.krita
}

section_filmcraft() {
    header "FILMCRAFT — open-source video editor with MCP"

    # FilmCraft is not on Flathub (upstream ships a standalone Flatpak bundle).
    # Fedora gets the official RPM from the latest GitHub release, verified
    # against the release API SHA-256. The filmcraft-cli MCP server ships with
    # the desktop app, so agents can drive the timeline.
    #
    # FilmCraft may also be installed as a Flatpak through ArtCraft Launcher;
    # do not install both copies at once. Keep whichever channel is already
    # present and show the manual command instead of removing anything.
    if command -v flatpak >/dev/null 2>&1 &&
       flatpak list --app --columns=application 2>/dev/null |
           grep -qx 'ai.storyteller.filmcraft'; then
        warn "FilmCraft is already installed from ArtCraft's Flatpak remote; skipping the native RPM. Remove the Flatpak first to switch channels: flatpak uninstall ai.storyteller.filmcraft"
        return 0
    fi

    step "FilmCraft (latest release, SHA-256 verified)" \
        install_latest_github_rpm "storytold/filmcraft" "-linux-x86_64.rpm" "filmcraft.rpm"
    ok "$UPDATE_NOTICE"
}

# HyperFrames requires Node.js >= 22.19 and npm. Check the runtime rather than
# assuming the Fedora package is new enough; print the parsed version for the
# error message so users know what to upgrade.
hyperframes_node_version() {
    local v
    v=$(node --version 2>/dev/null) || return 1
    v=${v#v}
    printf '%s\n' "$v"
}

hyperframes_node_ok() {
    local v major minor
    v=$(hyperframes_node_version) || return 1
    [[ "$v" =~ ^([0-9]+)\.([0-9]+) ]] || return 1
    major=${BASH_REMATCH[1]}
    minor=${BASH_REMATCH[2]}
    (( major > 22 || (major == 22 && minor >= 19) ))
}

section_hyperframes() {
    header "HYPERFRAMES — HTML-to-MP4 motion graphics + agent skills (npm)"

    # HyperFrames (HeyGen, Apache-2.0) renders deterministic motion graphics
    # from HTML/CSS/JS with headless Chrome and FFmpeg. It complements
    # FilmCraft: agents author the composition here, then FilmCraft imports and
    # edits the render. Needs Node.js >= 22.19, npm and full FFmpeg; the CLI
    # downloads its own headless Chrome on first render (~300 MB cache).
    if ! hyperframes_node_ok || ! command -v npm >/dev/null 2>&1; then
        step "Node.js 22.19+ + npm (Fedora package)" dnf -y install nodejs npm
    fi
    if ! hyperframes_node_ok; then
        err "HyperFrames needs Node.js >= 22.19; found $(hyperframes_node_version || echo none)"
        warn "Install a newer Node (for example the nvm section, then nvm install --lts) and re-run this section."
        FAILED_STEPS+=("hyperframes (Node.js >= 22.19 required)")
        return
    fi
    if ! command -v npm >/dev/null 2>&1; then
        err "HyperFrames needs npm; install it (dnf install npm) and re-run this section."
        FAILED_STEPS+=("hyperframes (npm missing)")
        return
    fi

    if rpm -q ffmpeg-free >/dev/null 2>&1; then
        step "Swap ffmpeg-free → ffmpeg (full)" \
            dnf -y swap ffmpeg-free ffmpeg --allowerasing
    elif ! command -v ffmpeg >/dev/null 2>&1; then
        step "Install full ffmpeg" dnf -y install ffmpeg --allowerasing
    fi

    step "HyperFrames CLI (npm global, latest)" npm install -g hyperframes

    if [[ -z "${REAL_HOME:-}" || ! -d "$REAL_HOME" ]]; then
        warn "No home directory for $REAL_USER — skipping HyperFrames agent skills"
        FAILED_STEPS+=("hyperframes (no home directory for $REAL_USER)")
        return
    fi

    # `skills update` installs the core set matching this CLI into the user's
    # agent skill folders (~/.agents/skills, plus ~/.claude/skills if present).
    # Run it as the user so the files are user-owned, and use the absolute
    # binary path because sudo PATHs can differ.
    local hf_bin
    hf_bin=$(command -v hyperframes 2>/dev/null || echo /usr/local/bin/hyperframes)
    step "HyperFrames core agent skills ($REAL_USER)" \
        as_user "HOME='$REAL_HOME' '$hf_bin' skills update"

    ok "CLI: hyperframes init/preview/lint/check/render · skills in ~/.agents/skills (+ ~/.claude/skills if present)"
    ok "First render downloads Chrome headless shell; verify with: hyperframes doctor"
    ok "Update manually: npm install -g hyperframes && hyperframes skills update (update-all does not refresh npm globals)."
}

section_drift() {
    header "DRIFT — quick-export video editor"
    step "Flatpak + Flathub" ensure_flatpak
    step "Drift" flatpak install -y --noninteractive flathub org.cutwire.Drift
}

section_audacity() {
    header "AUDACITY — audio editor"
    step "Flatpak + Flathub" ensure_flatpak
    step "Audacity" flatpak install -y --noninteractive flathub org.audacityteam.Audacity
}

section_blender() {
    header "BLENDER — 3D creation suite"
    step "Flatpak + Flathub" ensure_flatpak
    step "Blender" flatpak install -y --noninteractive flathub org.blender.Blender
}

section_drawio() {
    header "DRAW.IO — diagrams and flowcharts"
    step "Flatpak + Flathub" ensure_flatpak
    step "draw.io (diagrams: flowcharts, UML, ERD, network)" \
        flatpak install -y --noninteractive flathub com.jgraph.drawio.desktop
}

# Plenty's signed RPM repo hosts ZapFast (one package, repo metadata
# gpg-signed). The key fingerprint is checked before rpm --import, like Proton's.
ensure_plenty_repo() {
    local expected="B0B95BF2B3E883399AD408210F7B5D50F63E25E8"
    local actual="" tmp="" key_file="/etc/pki/rpm-gpg/RPM-GPG-KEY-plenty"
    local repo_file="/etc/yum.repos.d/plenty.repo"
    local key_url="https://pkgs.plenty.is/rpm/plenty.asc"
    local repo_url="https://pkgs.plenty.is/rpm/plenty.repo"

    if [[ -f "$repo_file" ]] && rpm -q gpg-pubkey-f63e25e8 >/dev/null 2>&1; then
        return 0
    fi

    command -v gpg >/dev/null 2>&1 || dnf -y install gnupg2

    tmp=$(mktemp -d) || return 1
    if ! curl -fsSL "$key_url" -o "$tmp/plenty.asc"; then
        err "Could not download the Plenty signing key from $key_url"
        rm -rf "$tmp"
        return 1
    fi
    actual=$(gpg --show-keys --with-colons "$tmp/plenty.asc" |
        awk -F: '$1 == "fpr" { print $10; exit }' | tr -d '[:space:]')
    if [[ "$actual" != "$expected" ]]; then
        err "Plenty signing key fingerprint mismatch: expected $expected, got ${actual:-none}"
        warn "No key was imported and no repo was written."
        rm -rf "$tmp"
        return 1
    fi

    install -d -m 0755 /etc/pki/rpm-gpg
    install -m 0644 "$tmp/plenty.asc" "$key_file"
    rpm --import "$key_file"

    curl -fsSL "$repo_url" -o "$tmp/plenty.repo" || {
        err "Could not download the Plenty repo config from $repo_url"
        rm -rf "$tmp"
        return 1
    }
    grep -q '^repo_gpgcheck *= *1' "$tmp/plenty.repo" ||
        { err "Plenty repo config does not enforce repo_gpgcheck=1; refusing to install it."; rm -rf "$tmp"; return 1; }
    sed -i "s|^gpgkey *=.*|gpgkey=file://$key_file|" "$tmp/plenty.repo"
    install -m 0644 "$tmp/plenty.repo" "$repo_file"
    rm -rf "$tmp"
}

section_discord() {
    header "DISCORD — official RPM (self-updating)"

    # Discord's official RPM is a small bootstrapper: it installs the client
    # into the user's home directory and Discord updates itself without sudo.
    # Track the stable `latest` endpoint instead of pinning a package that is
    # designed to be replaced; upstream does not publish an RPM checksum.
    step "Discord (official RPM, self-updating)" bash -c '
        url="https://discord.com/api/download?platform=linux&format=rpm"
        tmp=$(mktemp -d) || exit
        trap '\''rm -rf "$tmp"'\'' EXIT
        rpm="$tmp/Discord.rpm"
        curl -fsSL "$url" -o "$rpm" || exit
        dnf -y install "$rpm"
    '
}

section_telegram() {
    header "TELEGRAM — Flathub"

    # Each communication section can run on its own (--only telegram), so ensure
    # Flathub exists instead of assuming the 'flatpak' section ran first.
    step "Flatpak + Flathub" ensure_flatpak
    step "Telegram" \
        flatpak install -y --noninteractive flathub org.telegram.desktop
}

section_whatsapp() {
    header "WHATSAPP — ZapFast native client (signed repo)"

    # WhatsApp publishes no Linux client and no API a native one could use.
    # ZapFast (Rust + egui, no browser engine) is the best native option: it
    # links as a companion device, uses ~200 MB idle RAM, and has a signed
    # Fedora repo so it updates with the system. ZapZap was the old Web-wrapper
    # fallback; the section is named for the service, the app is ZapFast.
    step "Plenty repo (signed, for ZapFast)" ensure_plenty_repo
    step "ZapFast (native WhatsApp client)" dnf -y install zapfast
}

section_slack() {
    header "SLACK — team chat (Flathub)"

    # Official Slack Linux client is x86_64/beta. Flathub keeps it current via
    # flatpak update (update-all covers it) and avoids a vendor RPM repo that
    # would need manual refresh. Each communication section can run alone.
    step "Flatpak + Flathub" ensure_flatpak
    step "Slack" \
        flatpak install -y --noninteractive flathub com.slack.Slack
}

section_limusic() {
    header "LIMUSIC — music player (latest self-updating AppImage)"

    # limusic bundles libmpv in its AppImage, so no RPM Fusion or mpv-libs are
    # needed here. Tauri replaces the AppImage in place, so it has to live in
    # the user's own app folder instead of a root-owned /opt path. Upstream also
    # publishes an RPM, but that build does not update itself and there is no
    # dnf repository for it (only a community COPR), so the self-updating
    # AppImage is the better channel.
    step "FUSE 2 for AppImages" dnf -y install fuse fuse-libs
    step "limusic (latest AppImage, SHA-256 verified)" \
        install_latest_github_appimage_user "SimoHypers/limusic" "_amd64.AppImage" \
        "$REAL_HOME/AppImages/limusic.AppImage"

    # The desktop entry shipped inside the AppImage points at its own runtime,
    # not at the installed file. Copy it and its icon into the user's app menu
    # and rewrite Exec so the launcher keeps working after an in-place update.
    local tmp desktop icon group
    group=$(id -gn "$REAL_USER")
    tmp=$(mktemp -d)
    if step "limusic desktop assets (from the verified AppImage)" \
        bash -c "cd \"\$1\" && \"\$2\" --appimage-extract >/dev/null 2>&1" bash "$tmp" \
        "$REAL_HOME/AppImages/limusic.AppImage"; then
        desktop=$(find "$tmp/squashfs-root/usr/share/applications" -maxdepth 1 -name '*.desktop' | head -n1)
        icon=$(find "$tmp/squashfs-root/usr/share/icons" -type f -path '*/apps/*' | head -n1)
        if [[ -n "$desktop" ]]; then
            awk -v exe="$REAL_HOME/AppImages/limusic.AppImage %F" \
                '$0 ~ /^Exec=/ { print "Exec=" exe; next } { print }' \
                "$desktop" > "$tmp/limusic.desktop"
            step "limusic desktop entry" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$tmp/limusic.desktop" \
                "$REAL_HOME/.local/share/applications/limusic.desktop"
        else
            warn "limusic AppImage did not expose a desktop entry; launch it from $REAL_HOME/AppImages/limusic.AppImage."
        fi
        if [[ -n "$icon" ]]; then
            step "limusic icon" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$icon" "$REAL_HOME/.local/share/icons/hicolor/128x128/apps/limusic.png"
        fi
    else
        warn "limusic AppImage did not expose its desktop assets; launch it from $REAL_HOME/AppImages/limusic.AppImage."
    fi
    rm -rf "$tmp"
    ok "limusic updates itself from its AppImage; update-all does not refresh it."
}

section_nexus() {
    header "NEXUS LAUNCHER — Microsoft Store / Xbox games on Linux (latest AppImage)"

    # Nexus Launcher is an unofficial, Xodus-based client for Microsoft Store
    # and PC Game Pass games. It installs its backend and its own Wine-based
    # runtime on first run, and updates the launcher in place from Settings, so
    # the AppImage must live in a user-writable directory. Keep everything in
    # ~/.local instead of a root-owned /opt path.
    step "Nexus Launcher prerequisites (AppImage + WebKit runtime)" \
        dnf -y install fuse fuse-libs webkit2gtk4.1 gtk3 nss libXtst alsa-lib desktop-file-utils

    local group
    group=$(id -gn "$REAL_USER")
    step "Nexus Launcher app directories" install -d \
        -o "$REAL_USER" -g "$group" -m 0755 \
        "$REAL_HOME/.local/opt/xodus-nexus" "$REAL_HOME/.local/bin" \
        "$REAL_HOME/.local/share/applications"

    step "Nexus Launcher (latest AppImage, SHA-256 verified)" \
        install_latest_github_appimage_user "domsvoboda/nexus-launcher" "-x86_64.AppImage" \
        "$REAL_HOME/.local/opt/xodus-nexus/Nexus-Launcher.AppImage"

    step "Nexus Launcher command link" ln -sfn \
        "$REAL_HOME/.local/opt/xodus-nexus/Nexus-Launcher.AppImage" \
        "$REAL_HOME/.local/bin/xodus-nexus"

    # Take the launcher and icon from the same verified AppImage so the menu
    # entry never points at the AppImage's internal AppRun. The shipped entry
    # uses Icon=xodus-nexus (a theme lookup); an absolute path keeps working
    # without installing into a system-wide icon theme.
    local tmp desktop icon
    tmp=$(mktemp -d)
    if step "Nexus Launcher desktop assets (from the verified AppImage)" \
        bash -c "cd \"\$1\" && \"\$2\" --appimage-extract >/dev/null 2>&1" bash "$tmp" \
        "$REAL_HOME/.local/opt/xodus-nexus/Nexus-Launcher.AppImage"; then
        desktop=$(find "$tmp/squashfs-root" -maxdepth 2 -name '*.desktop' 2>/dev/null | head -n1)
        icon=$(find "$tmp/squashfs-root/usr/share/icons" -type f -path '*/apps/*' -iname '*.png' 2>/dev/null | head -n1)
        if [[ -n "$desktop" ]]; then
            awk -v exe="$REAL_HOME/.local/opt/xodus-nexus/Nexus-Launcher.AppImage %U" \
                -v icon="$REAL_HOME/.local/opt/xodus-nexus/icon.png" \
                '$0 ~ /^Exec=/ { print "Exec=" exe; next }
                 $0 ~ /^Icon=/ { print "Icon=" icon; next }
                 { print }' \
                "$desktop" > "$tmp/nexus.desktop"
            step "Nexus Launcher desktop entry" install -D \
                -o "$REAL_USER" -g "$group" -m 0644 \
                "$tmp/nexus.desktop" "$REAL_HOME/.local/share/applications/xodus-nexus.desktop"
        else
            warn "Nexus Launcher AppImage did not expose a desktop entry; launch it from $REAL_HOME/.local/bin/xodus-nexus."
        fi
        if [[ -n "$icon" ]]; then
            step "Nexus Launcher icon" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$icon" "$REAL_HOME/.local/opt/xodus-nexus/icon.png"
        fi
    else
        warn "Nexus Launcher AppImage did not expose its desktop assets; launch it from $REAL_HOME/.local/bin/xodus-nexus."
    fi
    rm -rf "$tmp"

    ok "First run: open Settings to install the Nexus backend and runtime, then sign in (a Microsoft Store or PC Game Pass licence is required)."
    ok "Nexus updates itself from Settings; update-all does not refresh it."
}

section_ytdlgui() {
    header "OPEN VIDEO DOWNLOADER — yt-dlp GUI (latest official RPM)"

    # jely2002/youtube-dl-gui publishes a Fedora x86_64 RPM with a release API
    # SHA-256. Resolve the latest release and verify the file before dnf installs
    # it. The GUI carries its own yt-dlp downloader; no CLI section is needed.
    step "Open Video Downloader (latest release, SHA-256 verified)" \
        install_latest_github_rpm "jely2002/youtube-dl-gui" "-1.x86_64.rpm" "open-video-downloader.rpm"
    ok "$UPDATE_NOTICE"
}

# Online neural voice for Foliate: edge-tts through Speech Dispatcher's generic
# module. edge-tts is not packaged for Fedora, so it lives in its own venv under
# /opt; the helper picks a voice from the language of the text, streams the
# audio through mpv, and falls back to the local eSpeak NG voice when the
# service is unreachable. Only Foliate is switched to it (client config), so
# Orca, spd-say and the rest of the desktop keep the stock module.
install_edge_tts() {
    local venv=/opt/edge-tts

    python3 -m venv "$venv" >>"$LOG_FILE" 2>&1 || return 1
    "$venv/bin/pip" install --quiet --disable-pip-version-check --upgrade \
        edge-tts langdetect >>"$LOG_FILE" 2>&1 || return 1

    cat > /usr/local/bin/edge-tts-say <<'EDGE_TTS_SAY'
#!/opt/edge-tts/bin/python3
"""Speech Dispatcher bridge to the online edge-tts neural voices.

Called from the edge-tts-generic module as:

    edge-tts-say VOICE RATE TEXT LANGUAGE PITCH

With VOICE "auto" (or empty) the language is detected from the text and a
matching neural voice is used, so a Spanish book is read in Spanish and an
English one in English without any per-book setup. If the service is
unreachable the local eSpeak NG voice reads the text instead.
"""
from __future__ import annotations

import asyncio
import os
import re
import subprocess
import sys
import time

import edge_tts

# Language -> neural voice. Spanish defaults to the neutral Latin-American
# voice; use es-ES-ElviraNeural for Castilian.
VOICES = {
    "es": "es-MX-DaliaNeural",
    "en": "en-US-AriaNeural",
    "ca": "ca-ES-JoanaNeural",
    "gl": "gl-ES-SabelaNeural",
    "pt": "pt-BR-FranciscaNeural",
    "fr": "fr-FR-YvetteNeural",
    "de": "de-DE-TanjaNeural",
    "it": "it-IT-ElsaNeural",
}
FALLBACK = "en-US-AvaMultilingualNeural"
CACHE = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"),
                     f"edge-tts-lang-{os.getuid()}")
CACHE_TTL = 15 * 60


def cached_lang() -> str | None:
    try:
        if time.time() - os.path.getmtime(CACHE) > CACHE_TTL:
            return None
        with open(CACHE, encoding="utf-8") as fh:
            lang = fh.read().strip()
        return lang or None
    except OSError:
        return None


def store_lang(lang: str) -> None:
    try:
        with open(CACHE, "w", encoding="utf-8") as fh:
            fh.write(lang + "\n")
    except OSError:
        pass


def detect_lang(text: str, previous: str | None, default: str) -> str:
    # Short chunks (headings, page numbers) are unreliable on their own; keep
    # the language of the current reading session instead.
    if len(text) < 40:
        return previous or default
    try:
        from langdetect import DetectorFactory, detect_langs

        DetectorFactory.seed = 0
        guesses = detect_langs(text)
        if guesses and guesses[0].prob >= 0.75:
            lang = guesses[0].lang.lower()
            store_lang(lang)
            return lang
    except Exception:
        pass
    return previous or default


def parse_num(value: str, low: int, high: int) -> int:
    if not re.match(r"^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$", value.strip()):
        return 0
    return max(low, min(high, int(float(value))))


def stream_audio(text: str, voice: str, rate: int, pitch: int) -> bool:
    """Synthesize and play as the audio arrives.  False means no audio."""
    async def run() -> bool:
        communicate = edge_tts.Communicate(
            text, voice, rate=f"{rate:+d}%", pitch=f"{pitch:+d}Hz")
        proc = subprocess.Popen(
            ["mpv", "--no-video", "--no-terminal", "--really-quiet", "-"],
            stdin=subprocess.PIPE,
        )
        played = False
        try:
            assert proc.stdin is not None
            async for chunk in communicate.stream():
                if chunk.get("type") == "audio" and chunk.get("data"):
                    proc.stdin.write(chunk["data"])
                    proc.stdin.flush()
                    played = True
        except Exception:
            if proc.poll() is None:
                proc.kill()
            return played
        finally:
            try:
                if proc.stdin:
                    proc.stdin.close()
            except (BrokenPipeError, OSError):
                pass
            proc.wait()
        return played

    try:
        return asyncio.run(run())
    except Exception:
        return False


def play_wav(data: bytes) -> None:
    for cmd in (
        ["mpv", "--no-video", "--no-terminal", "--really-quiet", "-"],
        ["ffplay", "-nodisp", "-autoexit", "-loglevel", "quiet", "-"],
        ["paplay"],
        ["aplay", "-q"],
    ):
        try:
            proc = subprocess.Popen(
                cmd, stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            continue
        try:
            proc.communicate(data)
        except Exception:
            proc.kill()
        if proc.returncode == 0:
            return


def speak_offline(text: str, language: str) -> None:
    for lang in (language, "en"):
        try:
            synth = subprocess.run(
                ["espeak-ng", "-v", lang, "--stdout"],
                input=text.encode("utf-8"),
                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        except OSError:
            return
        if synth.returncode == 0 and synth.stdout:
            play_wav(synth.stdout)
            return


def main() -> int:
    voice = sys.argv[1] if len(sys.argv) > 1 else ""
    rate = parse_num(sys.argv[2] if len(sys.argv) > 2 else "0", -50, 100)
    text = sys.argv[3] if len(sys.argv) > 3 else ""
    lang_arg = sys.argv[4] if len(sys.argv) > 4 else ""
    pitch = parse_num(sys.argv[5] if len(sys.argv) > 5 else "0", -50, 50)

    if not text:
        return 0

    default = (lang_arg.split("-", 1)[0] or "en").lower()
    if voice and voice not in ("auto", "no_voice"):
        chosen = voice
        lang = voice.split("-", 1)[0].lower()
    else:
        lang = detect_lang(text, cached_lang(), default)
        chosen = VOICES.get(lang, FALLBACK)

    if not stream_audio(text, chosen, rate, pitch):
        speak_offline(text, lang if lang in VOICES else default)
    return 0


if __name__ == "__main__":
    sys.exit(main())
EDGE_TTS_SAY
    chmod 0755 /usr/local/bin/edge-tts-say

    install -d -m 0755 /etc/speech-dispatcher/modules
    cat > /etc/speech-dispatcher/modules/edge-tts-generic.conf <<'EDGE_TTS_MODULE'
# Online neural voices (Microsoft Edge speech service) through the generic
# module. The helper detects the language of each chunk and picks a matching
# voice; if the service is unreachable it reads with the local eSpeak NG voice.
Debug 0

GenericDefaultCharset "utf-8"
GenericExecuteSynth "/usr/local/bin/edge-tts-say '$VOICE' '$RATE' '$DATA' '$LANGUAGE' '$PITCH'"
GenericMaxChunkLength 1200

# "auto" lets the helper choose the voice from the text.
AddVoice "en-US" "MALE1" "auto"
AddVoice "en" "MALE1" "auto"
AddVoice "es" "FEMALE1" "es-MX-DaliaNeural"
AddVoice "es" "MALE1" "es-ES-AlvaroNeural"
AddVoice "en" "FEMALE1" "en-US-AriaNeural"
AddVoice "en" "MALE1" "en-US-GuyNeural"
AddVoice "ca" "FEMALE1" "ca-ES-JoanaNeural"
AddVoice "gl" "FEMALE1" "gl-ES-SabelaNeural"
AddVoice "pt" "FEMALE1" "pt-BR-FranciscaNeural"
AddVoice "fr" "FEMALE1" "fr-FR-YvetteNeural"
AddVoice "de" "FEMALE1" "de-DE-TanjaNeural"
AddVoice "it" "FEMALE1" "it-IT-ElsaNeural"

DefaultVoice "auto"
EDGE_TTS_MODULE

    # Only Foliate is switched to the online voice; the rest of the desktop
    # keeps the system default module. Foliate names its SSIP client
    # "<user>:foliate:tts", so the pattern matches every user. This has to live
    # in the main file: Fedora's speechd.conf Include "clients/*.conf" resolves
    # relative to the working directory and matches nothing.
    if ! grep -q 'fedora-postinstall: edge-tts' /etc/speech-dispatcher/speechd.conf 2>/dev/null; then
        cat >> /etc/speech-dispatcher/speechd.conf <<'EDGE_TTS_MAIN'

# --- fedora-postinstall: edge-tts ---
AddModule "edge-tts-generic" "sd_generic" "edge-tts-generic.conf"
BeginClient "*foliate*"
    DefaultModule "edge-tts-generic"
EndClient
# Foliate runs `speech-dispatcher --spawn` on start; let the systemd user
# socket own the daemon so a spawned copy cannot unlink the live socket.
DisableAutoSpawn
# --- fedora-postinstall: end edge-tts ---
EDGE_TTS_MAIN
    fi
}

section_foliate() {
    header "FOLIATE — PDF/e-book reader + natural narration"

    # Fedora ships Foliate 3.3, which reads PDF as well as EPUB/MOBI/FB2/CBZ.
    # Native avoids a second WebKitGTK and reads books straight off any mounted
    # drive without sandbox permissions. Narration is Speech Dispatcher; the
    # online module installed below gives it natural neural voices, and eSpeak
    # NG stays as the offline fallback so reading never goes silent.
    step "Foliate + Speech Dispatcher + eSpeak NG fallback" \
        dnf -y install foliate speech-dispatcher speech-dispatcher-espeak-ng mpv python3

    # The online voice sends the read text to Microsoft's speech service, which
    # is why the offline fallback exists. A failure here is reported but does
    # not break the section: without the helper Foliate keeps eSpeak NG.
    step "Online neural voice for Foliate (edge-tts)" install_edge_tts

    # Fedora ships the user socket but does not enable it by default. Native
    # Foliate can spawn the daemon itself; the socket also covers sandboxed
    # clients and keeps narration available after a restart. Soft failure: a
    # headless/root-only run has no user bus, and Foliate still works there.
    step_soft "Enable Speech Dispatcher for $REAL_USER" \
        runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" XDG_RUNTIME_DIR="/run/user/$(id -u "$REAL_USER")" \
        systemctl --user enable --now speech-dispatcher.socket

    # Reload the daemon so a previously running instance picks up the module.
    step_soft "Load the online voice in Speech Dispatcher" \
        runuser -u "$REAL_USER" -- env HOME="$REAL_HOME" XDG_RUNTIME_DIR="/run/user/$(id -u "$REAL_USER")" \
        systemctl --user restart speech-dispatcher.service
}

section_newsflash() {
    header "NEWSFLASH — RSS feed reader"

    step "Flatpak + Flathub" ensure_flatpak
    step "NewsFlash (RSS reader)" \
        flatpak install -y --noninteractive flathub io.gitlab.news_flash.NewsFlash
}

section_browser() {
    header "BROWSER — Brave Origin (official Brave RPM repo)"

    # Brave Origin is the standalone minimalist build: Shields, Chromium
    # security/privacy patches, and none of Rewards/Wallet/VPN/Leo/News/etc.
    # It is free on Linux. Use Brave's official Fedora RPM repository as
    # documented at https://brave.com/origin/linux/ so dnf/update-all keep it
    # current. This adds a vendor repo; check its Fedora support before a
    # system-upgrade, same caveat as the other vendor repos in the catalog.
    step "Brave repo tooling (dnf-plugins-core)" dnf -y install dnf-plugins-core

    if [[ ! -f /etc/yum.repos.d/brave-browser.repo ]]; then
        step "Add official Brave RPM repository" \
            dnf config-manager addrepo \
                --from-repofile=https://brave-browser-rpm-release.s3.brave.com/brave-browser.repo
    else
        ok "Brave RPM repository already configured"
    fi

    if command -v brave-origin >/dev/null 2>&1; then
        ok "Brave Origin already present"
    else
        step "Brave Origin (official RPM repo)" dnf -y install brave-origin
    fi
    ok "Brave Origin updates with dnf/update-all via Brave's official repo"
}

section_localsend() {
    header "LOCALSEND — LAN file transfer"

    step "Flatpak + Flathub" ensure_flatpak
    # LocalSend is the "AirDrop that works": device-to-device over the LAN, no
    # account, no cloud, no external server.
    step "LocalSend (send files over the local network)" \
        flatpak install -y --noninteractive flathub org.localsend.localsend_app
}

section_freefilesync() {
    header "FREEFILESYNC — folder comparison and sync"

    step "Flatpak + Flathub" ensure_flatpak
    step "FreeFileSync (folder comparison & synchronization)" \
        flatpak install -y --noninteractive flathub org.freefilesync.FreeFileSync
}

section_syncthing() {
    header "SYNCTHING — continuous private sync"

    step "Syncthing (continuous, private sync across your devices)" \
        dnf -y install syncthing
    step "Enable Syncthing for $REAL_USER at boot" \
        systemctl enable "syncthing@$REAL_USER.service"
}

section_alto() {
    header "ALTO — two-way cloud folder sync (latest RPM, SHA-256 verified)"

    # Alto is the Celeste successor: a desktop GUI that keeps local folders in
    # true two-way sync with Google Drive, Dropbox, OneDrive, Proton Drive,
    # Nextcloud, ownCloud, Jottacloud and WebDAV. It drives rclone through its
    # remote-control API and has bundled its own rclone since 0.10.0, so no
    # system rclone package is required; since 0.12.0 it also accepts custom
    # OAuth clients for Google Drive and Dropbox (recommended over rclone's
    # shared Google client, which Google will heavily rate-limit from 2027).
    #
    # Fedora has no official package or Flatpak yet (upstream lists Flathub as
    # "coming soon"), and its recommended Snap channel would require snapd.
    # Install the official x86_64 RPM from the latest GitHub release instead:
    # no vendor repo, installed through dnf, and checked against the SHA-256 digest
    # published in the release API before dnf sees the file.
    if command -v snap >/dev/null 2>&1 && snap list alto >/dev/null 2>&1; then
        warn "Alto is also installed as a Snap. Remove the duplicate to avoid two copies syncing: sudo snap remove alto"
    fi

    step "Alto (latest release RPM, SHA-256 verified)" \
        install_latest_github_rpm "hwittenborn/alto" ".x86_64.rpm" "alto.rpm"
    ok "$UPDATE_NOTICE"
}

section_photos() {
    header "PHOTOS — encrypted photo backup"

    step "Flatpak + Flathub" ensure_flatpak
    # Ente Photos is verified on Flathub (io.ente.photos).
    step "Ente Photos (end-to-end encrypted photo backup)" \
        flatpak install -y --noninteractive flathub io.ente.photos
}

section_mousam() {
    header "MOUSAM — weather desktop widget (Flathub)"

    # Mousam is verified on Flathub (io.github.amit9838.mousam) and updates
    # with the rest of the Flatpak set via update-all. This section can run
    # alone, so ensure Flathub exists instead of assuming 'flatpak' ran first.
    step "Flatpak + Flathub" ensure_flatpak
    step "Mousam (weather desktop widget)" \
        flatpak install -y --noninteractive flathub io.github.amit9838.mousam
}

section_upscayl() {
    header "UPSCAYL — AI image upscaling (Flathub)"

    # Upscayl is published on Flathub by its own upstream and updates with the
    # rest of the Flatpak set via update-all. It has no vendor RPM repo and needs
    # no host integration. This section is optional and can run alone
    # (--only upscayl), so ensure Flathub exists instead of assuming the
    # 'flatpak' section ran first.
    step "Flatpak + Flathub" ensure_flatpak
    step "Upscayl (AI image upscaler)" \
        flatpak install -y --noninteractive flathub org.upscayl.Upscayl
}

section_aurora() {
    header "AURORA — game launcher (BETA — latest release, not a daily driver)"

    # Aurora is opt-in and explicitly unstable: the user accepts latest-release
    # risk here. The GitHub API digest still verifies the downloaded RPM.
    warn "Aurora is a BETA release candidate and follows the latest release — expect rough edges, do not rely on it daily."
    step "Aurora (BETA — latest release, SHA-256 verified)" \
        install_latest_github_rpm "mollie2999/Aurora" "-1.x86_64.rpm" "aurora.rpm"
    ok "$UPDATE_NOTICE"
}

# AnvilDroid is the front-end for a Waydroid container. This section installs
# only signed Fedora packages and a release-API digest-verified RPM; it never
# touches GRUB, SELinux, sysctl, an existing Waydroid image, or a hidden
# curl-to-shell. The GAPPS image, ARM translation, GPU selection, keymaps and
# device identity spoofing stay in AnvilDroid's GUI where the choice is visible.
section_anvildroid() {
    header "ANVILDROID — Waydroid + COD Mobile controls (opt-in)"

    warn "COD Mobile is not officially supported on Waydroid: boot, input and account risk depend on the game's own anti-cheat. No ban guarantee is made."
    warn "AnvilDroid device identity spoofing is a GUI option, NOT enabled here. Using it is an explicit, non-default choice and carries account risk."
    warn "Never present this setup as an anti-cheat bypass; use an account you accept risking."

    if [[ "${XDG_SESSION_TYPE:-}" != "wayland" ]]; then
        warn "Waydroid needs a Wayland session. Log into 'Plasma (Wayland)' before using AnvilDroid."
    fi

    local gpu=""
    if command -v lspci >/dev/null 2>&1; then
        gpu=$(lspci -nn 2>/dev/null | grep -Ei 'vga|3d|display' || true)
    fi
    if grep -qi nvidia <<<"$gpu"; then
        warn "NVIDIA GPU detected: AnvilDroid marks NVIDIA support experimental (driver 535+, kernel modesetting, /dev/udmabuf, single GPU, matching Vulkan ICD). AMD + Mesa is the supported default."
        local answer=""
        if [[ -t "$MENU_INPUT_FD" ]]; then
            printf 'Allow experimental NVIDIA support? [s/N] '
            IFS= read -r -n1 -s -u "$MENU_INPUT_FD" answer || answer=""
            printf '\n'
        else
            warn "No keyboard available; the NVIDIA confirmation defaults to 'no'."
        fi
        # Both 's' and 'y' are explicit opt-ins; every other answer declines.
        if [[ "$answer" != "s" && "$answer" != "S" && "$answer" != "y" && "$answer" != "Y" ]]; then
            err "NVIDIA needs an explicit opt-in: answer 's' or 'y' when asked"
            warn "No AnvilDroid or Waydroid changes were made."
            return 0
        fi
        warn "NVIDIA opt-in accepted; no kernel or driver setting is changed by this installer."
    fi

    step "Waydroid (Fedora package)" dnf -y install waydroid
    step "Waydroid container service" systemctl enable --now waydroid-container.service
    step "AnvilDroid controller (latest GitHub release, SHA-256 verified)" \
        install_latest_github_rpm "anvildroid/anvildroid" "-1.x86_64.rpm" "anvildroid.rpm"
    ok "$UPDATE_NOTICE"
}

# Gamypad turns an Android phone into a virtual Xbox 360 controller over the
# local network. The Linux app is a GitHub-release AppImage; the phone app is
# an APK sideloaded from the same release. Virtual gamepads can be flagged by
# anti-cheat systems, so the section is opt-in and says so before installing.
section_gamypad() {
    header "GAMYPAD — Android phone as a virtual Xbox 360 controller"

    warn "Gamypad creates a virtual gamepad through /dev/uinput; games with anti-cheat may detect virtual input devices."
    warn "The Android APK is downloaded from GitHub and must be sideloaded on the phone; phone and PC must be on the same LAN."

    step "FUSE 2 for AppImages" dnf -y install fuse fuse-libs

    local group
    group=$(id -gn "$REAL_USER")
    step "Gamypad app directories" install -d -o "$REAL_USER" -g "$group" -m 0755 \
        "$REAL_HOME/AppImages" "$REAL_HOME/.local/bin" \
        "$REAL_HOME/.local/share/applications" "$REAL_HOME/Downloads"

    step "Gamypad Linux AppImage (latest release, SHA-256 verified)" \
        install_latest_github_appimage_user "abhijeetsagr-g/gamypad" "-x86_64.AppImage" \
        "$REAL_HOME/AppImages/Gamypad.AppImage"

    step "Gamypad command link" ln -sfn \
        "$REAL_HOME/AppImages/Gamypad.AppImage" "$REAL_HOME/.local/bin/gamypad"

    step "Gamypad Android APK (latest release, SHA-256 verified)" \
        install_latest_github_file_user "abhijeetsagr-g/gamypad" "Gamypad-Android-*.apk" \
        "$REAL_HOME/Downloads/Gamypad-Android.apk"

    local tmp
    tmp=$(mktemp)
    cat > "$tmp" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Gamypad
Comment=Use an Android phone as a virtual Xbox 360 controller
Exec=$REAL_HOME/AppImages/Gamypad.AppImage
Icon=input-gaming
Terminal=false
Categories=Utility;Game;
DESKTOP
    step "Gamypad desktop entry" install -D -m 0644 "$tmp" \
        "$REAL_HOME/.local/share/applications/gamypad.desktop"
    rm -f "$tmp"

    # /dev/uinput is root-only on Fedora unless a udev rule grants the seat
    # user access. MODE 0660 keeps the ACL mask usable with TAG+="uaccess";
    # a later rule overrides distro rules that set MODE=0600.
    tmp=$(mktemp)
    cat > "$tmp" <<'RULE'
# Gamypad virtual gamepad (fedora-postinstall): let the logged-in desktop user
# create virtual input devices without making /dev/uinput world-writable.
KERNEL=="uinput", SUBSYSTEM=="misc", MODE="0660", TAG+="uaccess"
RULE
    step "Gamypad /dev/uinput udev rule" install -D -m 0644 "$tmp" \
        /etc/udev/rules.d/99-gamypad-uinput.rules
    rm -f "$tmp"

    tmp=$(mktemp)
    printf 'uinput\n' > "$tmp"
    step "Gamypad uinput module at boot" install -D -m 0644 "$tmp" \
        /etc/modules-load.d/gamypad-uinput.conf
    rm -f "$tmp"

    step_soft "Load uinput module" modprobe uinput
    step_soft "Reload udev rules for /dev/uinput" \
        bash -c 'udevadm control --reload-rules && udevadm trigger --name-match=uinput'

    ok "Gamypad installed: run 'gamypad' on the PC and sideload $REAL_HOME/Downloads/Gamypad-Android.apk on the phone (same Wi-Fi)."
    ok "Re-running this section updates the AppImage/APK; update-all does not refresh them."
}

# Write the XDG autostart entry for the Flatpak Trayscale as the desktop user.
# --hide-window keeps the full window out of the way at login while the tray
# icon stays available; Flatpak also provides the app-menu entry and icon.
write_trayscale_autostart() {
    local dir="$REAL_HOME/.config/autostart"
    local group
    group=$(id -gn "$REAL_USER") || return 1
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$dir" || return 1
    cat > "$dir/dev.deedles.Trayscale.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Version=1.0
Name=Trayscale
GenericName=Tailscale Client
Comment=Unofficial Tailscale GUI (starts in the system tray)
Exec=flatpak run dev.deedles.Trayscale --hide-window
TryExec=/usr/bin/flatpak
Icon=dev.deedles.Trayscale
Terminal=false
NoDisplay=false
StartupNotify=false
Categories=System;Network;
X-GNOME-Autostart-enabled=true
DESKTOP
    chown "$REAL_USER:$group" "$dir/dev.deedles.Trayscale.desktop" || return 1
    chmod 0644 "$dir/dev.deedles.Trayscale.desktop"
}

# Tailscale is packaged by Fedora itself, so this section adds no vendor repo.
# The full GUI is Trayscale from Flathub (upstream-verified, currently v0.22+):
# Fedora 45's trayscale RPM (0.18.9) bundles an older Tailscale client library
# and crashes against current tailscaled. Trayscale must never run as root:
# install the Flatpak system-wide but write autostart for the desktop user
# only. Authentication stays manual.
section_tailscale() {
    header "TAILSCALE — mesh VPN from Fedora repos + Trayscale GUI (opt-in)"

    warn "This installs the clients only. Sign in yourself with 'sudo tailscale up'; it opens a browser and this script cannot do it for you."
    warn "Trayscale is an unofficial beta GUI from Flathub (upstream-verified). Its tray icon works natively on KDE Plasma through StatusNotifierItem; GNOME needs the AppIndicator extension."

    step "Tailscale (Fedora package)" dnf -y install tailscale
    step "Flatpak + Flathub" ensure_flatpak
    step "Trayscale GUI (Flathub, upstream-verified)" \
        flatpak install -y --noninteractive flathub dev.deedles.Trayscale
    step "Tailscale daemon" systemctl enable --now tailscaled.service

    if rpm -q trayscale >/dev/null 2>&1; then
        warn "Old Fedora trayscale RPM (0.18.9) crashes against current tailscaled and is not used by this setup. Remove it: sudo dnf remove trayscale"
    fi

    if [[ "$REAL_USER" == "root" || -z "$REAL_HOME" || ! -d "$REAL_HOME" ]]; then
        warn "No desktop user session for $REAL_USER — Trayscale autostart was not configured."
        warn "After logging in as your desktop user, run: tailscale set --operator=\$USER"
        warn "Then start Trayscale from the app menu or with: flatpak run dev.deedles.Trayscale"
        return 0
    fi

    # tailscaled runs as root; the operator flag lets Trayscale and its tray
    # manage it without sudo. Serve/Funnel still require root upstream, which
    # we do not change.
    step "Allow $REAL_USER to manage Tailscale without sudo" \
        tailscale set --operator="$REAL_USER"

    step "Trayscale autostart in the tray for $REAL_USER" \
        write_trayscale_autostart

    # Older versions of this script enabled Tailscale's own systray. Running it
    # next to Trayscale shows two tray icons; warn with the manual removal
    # command instead of disabling user units automatically.
    if [[ -e "$REAL_HOME/.config/systemd/user/default.target.wants/tailscale-systray.service" ||
          -e "$REAL_HOME/.config/systemd/user/tailscale-systray.service" ||
          -e "$REAL_HOME/.config/autostart/tailscale-systray.desktop" ]]; then
        warn "Old Tailscale systray is still enabled and will show a second tray icon. Remove it as $REAL_USER: systemctl --user disable --now tailscale-systray.service && rm -f ~/.config/systemd/user/tailscale-systray.service ~/.config/autostart/tailscale-systray.desktop ~/.local/share/applications/tailscale-systray.desktop"
    fi

    ok "Trayscale: open it from the app menu or click its tray icon. It starts hidden at login."
}

# Proton has no Fedora package, so the GUI and CLI come from Proton's own
# per-release repo. The signing key is downloaded over HTTPS and its full
# fingerprint is checked against a per-release allowlist before rpm --import.
# $releasever stays literal in the repo file so a future Fedora upgrade does
# not silently keep pointing at the old release tree.
write_protonvpn_repo() {
    cat > /etc/yum.repos.d/protonvpn-stable.repo <<'REPO'
# ProtonVPN stable release — official Proton repo, managed by fedora-postinstall.
[protonvpn-fedora-stable]
name=ProtonVPN Fedora Stable repository
baseurl=https://repo.protonvpn.com/fedora-$releasever-stable
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=https://repo.protonvpn.com/fedora-$releasever-stable/public_key.asc
skip_if_unavailable=1
REPO
}

# proton-vpn-daemon's %posttrans scriptlet starts the split-tunneling service,
# which compiles a BPF program against the RUNNING kernel. Right after a kernel
# update the running kernel has no matching kernel-devel, so the unit exits 1 and
# dnf reports "Transaction failed" even though every package was already
# installed. The unit is enabled and starts on the next boot, so presence of the
# packages is the real success signal.
install_protonvpn_packages() {
    local rc=0
    dnf -y install proton-vpn-gnome-desktop || rc=$?
    if rpm -q proton-vpn-gnome-desktop proton-vpn-cli proton-vpn-gtk-app >/dev/null 2>&1; then
        if (( rc != 0 )); then
            warn "Proton VPN packages are installed, but RPM reported a post-install"
            warn "scriptlet error. Split tunneling starts on the next boot:"
            warn "  systemctl status me.proton.vpn.split_tunneling.service"
        fi
        return 0
    fi
    return "$rc"
}

section_protonvpn() {
    header "PROTON VPN — official GUI + CLI from Proton's Fedora repo (opt-in)"

    local release="${FEDORA_VER:-}" expected="" actual="" base_url=""
    local tmp=""
    case "$release" in
        43) expected="7BB2808996C47DC9EECDA475F7EB64B08C03490D" ;;
        44) expected="6929133BDE1CE1CFA9EDB286D84176F6844830D4" ;;
        45) expected="D3AA11B3B1BFB96DF3CA26A2D59CE240EB3EE0B0" ;;
        *)
            err "Proton VPN repo is only configured here for Fedora 43-45 (detected Fedora ${release:-unknown})."
            warn "No changes were made. Install it manually from https://protonvpn.com/support/official-linux-vpn-fedora"
            return 0
            ;;
    esac
    base_url="https://repo.protonvpn.com/fedora-${release}-stable"

    warn "This adds a VENDOR repo. Before 'dnf system-upgrade', check that Proton has published a tree for the new Fedora release; skip_if_unavailable is set so a missing tree warns instead of aborting."
    warn "The GUI and CLI cannot run at the same time. Sign in through the GUI; this installer does not connect or change kill-switch settings."
    warn "Stealth and Smart Protocol need Proton Protocols on Linux. They help on networks that block VPN traffic, not on a normal home connection."

    step "GnuPG key tools (fingerprint check)" dnf -y install gnupg2

    tmp=$(mktemp -d) || return 1
    if ! curl -fsSL "$base_url/public_key.asc" -o "$tmp/public_key.asc"; then
        err "Could not download the Proton signing key from $base_url"
        rm -rf "$tmp"
        return 1
    fi
    actual=$(gpg --show-keys --with-colons "$tmp/public_key.asc" |
        awk -F: '$1 == "fpr" { print $10; exit }' | tr -d '[:space:]')
    if [[ "$actual" != "$expected" ]]; then
        err "Proton signing key fingerprint mismatch: expected $expected, got ${actual:-none}"
        warn "No key was imported and no repo was written."
        rm -rf "$tmp"
        return 1
    fi

    step "Import verified Proton signing key (Fedora $release)" \
        rpm --import "$tmp/public_key.asc"
    step "Write official Proton repo config (skip_if_unavailable)" \
        write_protonvpn_repo
    rm -rf "$tmp"

    step "Proton VPN GUI + CLI (official repo)" install_protonvpn_packages

    # If privacy (strict DNS-over-TLS) is already configured, Proton's internal
    # resolver needs the per-link exception described in section_privacy.
    if declare -F ensure_privacy_vpn_dns_compat >/dev/null; then
        ensure_privacy_vpn_dns_compat
    fi

    warn "Tray icon: on KDE Plasma it appears natively; on GNOME install libappindicator-gtk3 gnome-shell-extension-appindicator gnome-extensions-app and enable AppIndicator Support."
}

# net-merge publishes RPM packages from its own signed repo (repo_gpgcheck=1).
# The key fingerprint is checked before rpm --import, like Proton/Plenty, and
# the local key file is wired into the repo config.
ensure_net_merge_repo() {
    local expected="0168C7AB77721656904811AE904F61E7F4F1C2A1"
    local actual="" tmp="" key_file="/etc/pki/rpm-gpg/RPM-GPG-KEY-net-merge"
    local repo_file="/etc/yum.repos.d/net-merge.repo"
    local key_url="https://pkg.net-merge.org/rpm/key.asc"
    local repo_url="https://pkg.net-merge.org/rpm/net-merge.repo"

    if [[ -f "$repo_file" ]] && rpm -q gpg-pubkey-f4f1c2a1 >/dev/null 2>&1; then
        return 0
    fi

    command -v gpg >/dev/null 2>&1 || dnf -y install gnupg2

    tmp=$(mktemp -d) || return 1
    if ! curl -fsSL "$key_url" -o "$tmp/key.asc"; then
        err "Could not download the net-merge signing key from $key_url"
        rm -rf "$tmp"
        return 1
    fi
    actual=$(gpg --show-keys --with-colons "$tmp/key.asc" |
        awk -F: '$1 == "fpr" { print $10; exit }' | tr -d '[:space:]')
    if [[ "$actual" != "$expected" ]]; then
        err "net-merge signing key fingerprint mismatch: expected $expected, got ${actual:-none}"
        warn "No key was imported and no repo was written."
        rm -rf "$tmp"
        return 1
    fi

    install -d -m 0755 /etc/pki/rpm-gpg
    install -m 0644 "$tmp/key.asc" "$key_file"
    rpm --import "$key_file"

    curl -fsSL "$repo_url" -o "$tmp/net-merge.repo" || {
        err "Could not download the net-merge repo config from $repo_url"
        rm -rf "$tmp"
        return 1
    }
    grep -q '^repo_gpgcheck *= *1' "$tmp/net-merge.repo" ||
        { err "net-merge repo config does not enforce repo_gpgcheck=1; refusing to install it."; rm -rf "$tmp"; return 1; }
    sed -i "s|^gpgkey *=.*|gpgkey=file://$key_file|" "$tmp/net-merge.repo"
    install -m 0644 "$tmp/net-merge.repo" "$repo_file"
    rm -rf "$tmp"
}

section_net-merge() {
    header "NET-MERGE — combine Wi-Fi, Ethernet and phone tethering (signed dnf repo)"

    warn "net-merge load-balances new connections across links that have a default route. It does not speed up a single connection and does nothing if both links share one router/ISP."
    warn "Turn off VPN apps on this computer while using it (ProtonVPN/Tailscale/WireGuard take all traffic); websites may see different public IPs, and phone tethering uses mobile data."
    warn "It creates a TUN interface and needs CAP_NET_ADMIN/CAP_NET_RAW (setcap). If the firewall blocks it: firewall-cmd --zone=trusted --add-interface=net-merge"
    step "net-merge repo (signed, key fingerprint verified)" ensure_net_merge_repo
    step "net-merge (multi-connection load balancer)" dnf -y install net-merge
    ok "Start it from the tray (net-merge tray) or enable 'Start at Sign-In' in its menu."
    ok "ISP lookups can be turned off with: net-merge isp-names off"
    ok "Updates with dnf/update-all via pkg.net-merge.org"
    ok "For a private LAN plus an extra internet link instead, use NetworkManager 'Use this connection only for resources on its network' (ipv4.never-default yes); do not use net-merge for that."
}

section_fastclient() {
    header "FASTCLIENT — Minecraft launcher (self-updating AppImage)"

    # FastClient's Tauri updater checks the bundle type baked into the binary.
    # The RPM build is a system package under /usr, so the updater refuses to
    # replace it and offers a migration to an AppImage instead. Install that
    # AppImage directly into the same ~/.local/opt/FastClient path the migration
    # uses: the updater writes FastClient.AppImage.new beside the running copy
    # and renames it over the original, which only works when both the file and
    # its directory belong to the desktop user.
    warn "FastClient publishes no SHA-256 digest for its AppImage; the launcher verifies the signed update feed itself."

    if rpm -q fast-client >/dev/null 2>&1; then
        warn "FastClient RPM (fast-client) is installed and cannot self-update. Remove it to avoid duplicates: dnf remove fast-client"
    fi

    # This is a type-2 AppImage, so FUSE 2 is needed on Fedora 43+. The other
    # packages are the same native GTK/WebKit runtime the former RPM required.
    step "FastClient prerequisites (AppImage + Tauri runtime)" \
        dnf -y install fuse fuse-libs webkit2gtk4.1 gtk3 \
        libayatana-appindicator-gtk3 desktop-file-utils

    local target group tmp desktop icon
    target="$REAL_HOME/.local/opt/FastClient/FastClient.AppImage"
    group=$(id -gn "$REAL_USER")
    step "FastClient directories" install -d -o "$REAL_USER" -g "$group" -m 0755 \
        "$REAL_HOME/.local/opt/FastClient" "$REAL_HOME/.local/bin" \
        "$REAL_HOME/.local/share/applications" \
        "$REAL_HOME/.local/share/icons/hicolor/128x128/apps"

    step "FastClient (latest self-updating AppImage)" \
        install_fastclient_appimage_user "$target"
    step "FastClient command link" ln -sfn "$target" \
        "$REAL_HOME/.local/bin/fastclient"

    # Take the launcher and icon from the installed AppImage rather than
    # pointing at its internal AppRun, which would survive an in-place update.
    tmp=$(mktemp -d)
    if step "FastClient desktop assets (from the installed AppImage)" \
        bash -c 'cd "$1" && "$2" --appimage-extract >/dev/null 2>&1' bash "$tmp" "$target"; then
        desktop=$(find "$tmp/squashfs-root" -maxdepth 4 -name '*.desktop' 2>/dev/null | head -n1)
        icon=$(find "$tmp/squashfs-root/usr/share/icons" -type f -path '*/apps/*' -iname '*.png' 2>/dev/null | head -n1)
        if [[ -n "$desktop" ]]; then
            awk -v exe="$target %U" \
                '$0 ~ /^Exec=/ { print "Exec=" exe; next } { print }' \
                "$desktop" > "$tmp/FastClient.desktop"
            step "FastClient desktop entry" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$tmp/FastClient.desktop" "$REAL_HOME/.local/share/applications/FastClient.desktop"
        else
            warn "FastClient AppImage did not expose a desktop entry; launch it from $REAL_HOME/.local/bin/fastclient."
        fi
        if [[ -n "$icon" ]]; then
            step "FastClient icon" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$icon" "$REAL_HOME/.local/share/icons/hicolor/128x128/apps/FastClient.png"
        fi
    else
        warn "FastClient AppImage did not expose its desktop assets; launch it from $REAL_HOME/.local/bin/fastclient."
    fi
    rm -rf "$tmp"

    ok "FastClient updates itself from its AppImage; update-all does not refresh it."
}

section_morrow() {
    header "MORROW — local-first notes/PKM workspace (self-updating AppImage)"

    # Morrow replaces Obsidian here: it opens existing Obsidian Markdown vaults
    # and keeps every page as a plain file in a folder of the user's choosing.
    # Version 2 is a Tauri app: its updater writes Morrow.AppImage.update next to
    # the running AppImage and renames it over the original, so the file and its
    # directory must belong to the user. A root-owned /opt copy cannot update
    # itself, which is why this installs into ~/AppImages like limusic. Upstream
    # ships a .deb and an .AppImage for Linux, and only the AppImage can update
    # itself, so this is the format with the longest support window.
    # Type-2 AppImages need FUSE 2 on Fedora 43+, which is no longer guaranteed
    # on a minimal install. Resolve the latest release and verify its API digest
    # before the AppImage becomes executable.
    step "FUSE 2 for AppImages" dnf -y install fuse fuse-libs

    local group
    group=$(id -gn "$REAL_USER")
    step "Morrow app directories" install -d -o "$REAL_USER" -g "$group" -m 0755 \
        "$REAL_HOME/AppImages" "$REAL_HOME/.local/bin" \
        "$REAL_HOME/.local/share/applications"

    step "Morrow notes workspace (latest AppImage, SHA-256 verified)" \
        install_latest_github_appimage_user "Aarav2709/Morrow" "_amd64.AppImage" \
        "$REAL_HOME/AppImages/Morrow.AppImage"

    step "Morrow command link" ln -sfn \
        "$REAL_HOME/AppImages/Morrow.AppImage" "$REAL_HOME/.local/bin/morrow"

    # The AppImage ships its .desktop and icon, but a bare symlink does not
    # expose them to the application menu, so copy those assets out of the same
    # verified archive and point Exec at the installed file. The copied entry
    # must not launch the AppImage's internal AppRun: an in-place update would
    # leave it pointing at a stale mount.
    local tmp desktop icon
    tmp=$(mktemp -d)
    if step "Morrow desktop assets (from the AppImage)" \
        bash -c "cd \"\$1\" && \"\$2\" --appimage-extract >/dev/null 2>&1" bash "$tmp" \
        "$REAL_HOME/AppImages/Morrow.AppImage"; then
        desktop=$(find "$tmp/squashfs-root" -maxdepth 4 -name '*.desktop' | head -n1)
        icon=$(find "$tmp/squashfs-root/usr/share/icons" -type f -path '*/apps/*' -iname '*.png' | head -n1)
        if [[ -n "$desktop" ]]; then
            awk -v exe="$REAL_HOME/AppImages/Morrow.AppImage %F" \
                '$0 ~ /^Exec=/ { print "Exec=" exe; next } { print }' \
                "$desktop" > "$tmp/Morrow.desktop"
            step "Morrow desktop entry" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$tmp/Morrow.desktop" "$REAL_HOME/.local/share/applications/Morrow.desktop"
        else
            warn "Morrow AppImage did not expose a desktop entry; launch it from $REAL_HOME/AppImages/Morrow.AppImage."
        fi
        if [[ -n "$icon" ]]; then
            step "Morrow icon" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$icon" "$REAL_HOME/.local/share/icons/hicolor/128x128/apps/morrow.png"
        fi
    else
        warn "Morrow AppImage did not expose its desktop assets; launch it from $REAL_HOME/AppImages/Morrow.AppImage."
    fi
    rm -rf "$tmp"
    ok "Morrow updates itself from its AppImage (Settings → About); update-all does not refresh it."
}

section_quoth() {
    header "QUOTH — offline private voice dictation (signed Flatpak)"

    # Quoth needs x86_64 + Wayland; X11 is not supported. The signed flatpakref
    # adds Quoth's own update remote and pulls the GNOME runtime from Flathub.
    # The loose .flatpak on the release page installs the same app but gets no
    # updates, so this section deliberately uses the ref instead.
    step "Flatpak + Flathub" ensure_flatpak
    step "Quoth (signed upstream Flatpak ref)" \
        flatpak install -y --noninteractive https://packages.quoth.dev/quoth.flatpakref
}

section_fullsteam() {
    header "FULL STEAM AHEAD — import games into Steam (Flathub)"

    # Verified Flathub ID (dev.creeperkatze.full-steam-ahead). The Flatpak
    # updates with the rest of the set via update-all; no vendor RPM repo.
    step "Flatpak + Flathub" ensure_flatpak
    step "Full Steam Ahead (import games into Steam)" \
        flatpak install -y --noninteractive flathub dev.creeperkatze.full-steam-ahead
}

# ONLYOFFICE is optional because Fedora Workstation already ships LibreOffice:
# a second suite has to earn its disk space. It earns it on OOXML round-trips —
# .docx/.xlsx/.pptx are read and written natively instead of being converted to
# ODF on open and back out on save, which is where tracked changes, form fields
# and pivot-table layout get mangled. Ribbon UI also shortens the jump off
# Office 365.
#
# It is installed from Flathub, not the vendor RPM repo. That repo is one
# channel with no per-Fedora chroots, so it keeps resolving after Fedora branches
# and then stops the next `dnf system-upgrade` dead — exactly the failure the
# THIRD-PARTY REPOSITORIES summary at the end of this script warns about.

warn_libreoffice_overlap() {
    if rpm -q libreoffice-core >/dev/null 2>&1; then
        warn "Fedora's LibreOffice is installed too. Set the default per file type in"
        warn "Settings > Apps (GNOME) or System Settings > File Associations (KDE)."
    fi
}

section_onlyoffice() {
    header "ONLYOFFICE — OOXML-native suite + all-in-one PDF editor (Flathub)"

    warn_libreoffice_overlap

    step "Flatpak + Flathub" ensure_flatpak
    step "ONLYOFFICE Desktop Editors" \
        flatpak install -y --noninteractive flathub org.onlyoffice.desktopeditors

    ok "Native OOXML engine — the suite to reach for when a .docx has to come back"
    ok "out looking the way it went in. Also edits diagrams."
    ok "One PDF app: edit text/images, annotate, fill forms, merge/split, compress,"
    ok "protect, redact and convert PDFs — no separate PDF toolkit needed."
    ok "Works fully offline; the cloud/collaboration side is opt-in, not required."
}

section_mycomputer() {
    header "MY COMPUTER — drives & volumes panel for GNOME Files"

    # Gated on Nautilus itself, not on has_gnome: this is a Nautilus extension,
    # and Nautilus is perfectly installable next to Plasma or COSMIC. Checking
    # for gnome-shell would refuse a setup that actually works and accept a
    # GNOME install where the user swapped Files out.
    if ! has_nautilus; then
        warn "Nautilus is not installed — nothing to extend. Section skipped."
        return
    fi

    # Upstream's own COPR, which only builds for Fedora 43+ (the README claims
    # 41-44, but the repo is empty below 43). The guard turns that into a clean
    # skip instead of a dead repo left behind on the system.
    if ! copr_enable_guarded yannmasoch/nautilus-my-computer nautilus-my-computer; then
        err "my-computer COPR unusable on Fedora $FEDORA_VER — section skipped"
        FAILED_STEPS+=("nautilus-my-computer — COPR has no packages for F$FEDORA_VER")
        return
    fi

    step "Install My Computer for GNOME Files" dnf -y install nautilus-my-computer

    local nver
    nver=$(rpm -q --qf '%{VERSION}' nautilus 2>/dev/null)
    nver=${nver%%.*}
    if [[ "$nver" =~ ^[0-9]+$ ]] && (( nver < 50 )); then
        warn "GNOME Files $nver — the panel loads, but the full feature set needs Files 50+"
    fi

    # Not the documented nautilus-python provider API (MenuProvider and friends):
    # it injects into Nautilus' internal widget tree, which upstream GNOME makes
    # no stability promise about. That is precisely why this section is optional.
    ok "Restart Files to see the panel:  nautilus -q"
    ok "Hooks into Nautilus internals, not the stable extension API — a GNOME"
    ok "major bump can break it. Back out with: sudo dnf remove nautilus-my-computer"
}

section_openxplorer() {
    header "OPENXPLORER — Windows 11-style file manager (signed Flatpak)"

    # OpenXplorer (formerly Winspace) is a native GTK 4 file manager for Linux.
    # It is not on Flathub or in Fedora's repos, so upstream publishes a signed
    # flatpakref that adds its own update remote (flatpak.openxplorer.app) and
    # pulls the GNOME runtime from Flathub. The loose .flatpak on the release
    # page does not update itself, and the x86_64 RPM has no repo and only
    # targets the latest Fedora release; the ref is the update-friendly path
    # and flatpak update/update-all keep it current.
    #
    # It deliberately does not change the default file manager or other apps'
    # Open/Save dialogs: making it the default is an explicit opt-in in its own
    # Settings, so an unattended post-install never swaps the desktop's file UI.
    warn "OpenXplorer uses its own signed Flatpak remote (not Flathub); default file manager and Open/Save dialogs stay unchanged."
    step "Flatpak + Flathub" ensure_flatpak
    step "OpenXplorer (signed upstream Flatpak ref)" \
        flatpak install -y --noninteractive https://openxplorer.app/openxplorer.flatpakref
    ok "Open OpenXplorer → Settings to make it your default file manager (opt-in)."
}

section_opencodesign() {
    header "OPEN CODESIGN — local-first AI design workbench (latest RPM)"

    # Open CoDesign is not in Fedora's repos or on Flathub (upstream has
    # deferred Flatpak publication), and it publishes no vendor dnf repo. Take
    # the official x86_64 RPM from the latest GitHub release and check it
    # against the release API SHA-256 before dnf installs it. Upstream's
    # Electron installers are still unsigned and its auto-update metadata is
    # disabled, so this asset is manually refreshed via the release page.
    warn "Open CoDesign's upstream Linux installer is unsigned; this section verifies its SHA-256 digest from the GitHub release API."
    step "Open CoDesign (latest release RPM, SHA-256 verified)" \
        install_latest_github_rpm "OpenCoworkAI/open-codesign" "-x64.rpm" "open-codesign.rpm"
    ok "$UPDATE_NOTICE"
}

section_godot() {
    header "GODOT ENGINE — 2D/3D game engine and editor (Fedora package)"

    # Fedora packages Godot properly with its desktop entry and AppStream
    # metadata, so dnf/update-all keep it current with no vendor repo and no
    # Flatpak sandbox between the editor and project files. Export templates
    # are a separate multi-GB download managed inside the editor, not here.
    step "Godot Engine (Fedora package)" dnf -y install godot
    ok "Godot updates through dnf/update-all; install export templates from the editor when a project needs them."
}

# ArtCraft publishes its Craft App Suite through its own signed Flatpak OCI
# remote instead of Flathub. Pin its signing key fingerprint and verify the
# downloaded remote descriptor before flatpak trusts the remote.
ensure_artcraft_flatpak_remote() {
    local expected="2B76741B414AAD6CD33E631213A005C0B9D7C3ED"
    local url="https://getartcraft.com/artcraft-oci.flatpakrepo"
    local tmp file key actual existing

    command -v gpg >/dev/null 2>&1 || dnf -y install gnupg2 || return 1

    tmp=$(mktemp -d) || return 1
    file="$tmp/artcraft-oci.flatpakrepo"
    if ! curl -fsSL "$url" -o "$file"; then
        err "Could not download the ArtCraft Flatpak remote descriptor from $url"
        rm -rf "$tmp"
        return 1
    fi

    key=$(sed -n 's/^GPGKey=//p' "$file" | head -n1)
    if [[ -z "$key" ]]; then
        err "ArtCraft Flatpak descriptor has no GPGKey"
        rm -rf "$tmp"
        return 1
    fi
    actual=$(printf '%s' "$key" | base64 -d 2>/dev/null |
        gpg --show-keys --with-colons 2>/dev/null |
        awk -F: '$1 == "fpr" { print $10; exit }')
    if [[ "$actual" != "$expected" ]]; then
        err "ArtCraft Flatpak signing key fingerprint mismatch: expected $expected, got ${actual:-none}"
        warn "No ArtCraft Flatpak remote was written."
        rm -rf "$tmp"
        return 1
    fi

    existing=$(flatpak remotes --columns=name,url 2>/dev/null |
        awk '$1 == "artcraft-oci" { print $2; exit }')
    if [[ -n "$existing" && "$existing" != "oci+https://getartcraft.com" ]]; then
        err "Existing ArtCraft Flatpak remote points to $existing; expected oci+https://getartcraft.com"
        rm -rf "$tmp"
        return 1
    fi

    if ! flatpak remote-add --if-not-exists artcraft-oci "$file"; then
        rm -rf "$tmp"
        return 1
    fi
    rm -rf "$tmp"
}

section_artcraft() {
    header "ARTCRAFT LAUNCHER — Craft App Suite apps on demand (signed Flatpak)"

    # ArtCraft is not on Flathub. Install only the Launcher from ArtCraft's
    # official signed OCI Flatpak remote; the Launcher then installs and
    # updates whichever Craft apps the user picks (including PdfCraft), so the
    # post-install never pulls the whole 18-app suite (~4.9 GB) unasked.
    warn "ArtCraft Launcher is not on Flathub — using ArtCraft's official signed Flatpak OCI remote. Only the Launcher is installed now; choose apps inside it."
    step "Flatpak + Flathub" ensure_flatpak
    step "ArtCraft Flatpak remote (signing key verified)" ensure_artcraft_flatpak_remote

    step "ArtCraft Launcher (official Flatpak remote)" \
        flatpak install -y --noninteractive artcraft-oci ai.storyteller.artcraft-launcher
    ok "Open ArtCraft Launcher to install/update only the Craft apps you choose."
    ok "The Launcher updates through flatpak update/update-all via the artcraft-oci remote."
}

section_neutron() {
    header "NEUTRON / COLLIDER — run your licensed Adobe CC apps on Linux (BETA)"

    # Neutron is a patched Wine runtime for Adobe Creative Cloud (Photoshop,
    # Premiere Pro, After Effects, Lightroom Classic, Illustrator, InDesign,
    # Audition, Media Encoder, Animate) and some other Windows creative apps.
    # It is NOT a license workaround: you need your own paid Adobe subscription
    # and sign in inside the Adobe apps. Install only Collider (the launcher,
    # Apache-2.0) from the official GitHub release with the release-API SHA-256
    # digest; its Setup button downloads the Neutron engine/runtime, Mud Hut
    # and Adobe's own installer. Do not run upstream's remote setup script
    # from here; let the user click Set up in the app.
    warn "Neutron is BETA (beta 2, Dec 2026): expect rough edges and breakage when Adobe updates. It needs a Wayland session, a Vulkan GPU (NVIDIA/AMD/Intel), 32-bit libraries and your own legally licensed Adobe CC subscription. It includes no Adobe software and is not affiliated with Adobe."
    warn "Only download Neutron/Collider from neutronproject.org or github.com/Nico-LaFoucate — a fake copy on GitHub distributes malware."

    step "Neutron prerequisites (AppImage, 32-bit libs, cabextract)" \
        dnf -y install python3 cabextract fuse fuse-libs glibc.i686 \
        libwayland-client.so.0 libwayland-egl.so.1 libxkbcommon.so.0 \
        libxkbregistry.so.0 libfreetype.so.6 libfontconfig.so.1 libgnutls.so.30 \
        libX11.so.6 libXext.so.6 libxcb.so.1 libxcb-randr.so.0 libXrender.so.1 \
        libXrandr.so.2 libXi.so.6 libXcursor.so.1 libXfixes.so.3 libXcomposite.so.1
    if has_amd_gpu; then
        step_soft "AMD OpenCL for Premiere/Photoshop (Mesa)" dnf -y install mesa-libOpenCL
    fi
    if has_intel_gpu; then
        step_soft "Intel OpenCL + media driver" \
            dnf -y install intel-opencl intel-compute-runtime intel-media-driver
    fi

    step "Collider launcher (latest AppImage, SHA-256 verified)" \
        install_latest_github_appimage_user "Nico-LaFoucate/Collider" \
        "-x86_64.AppImage" "$REAL_HOME/AppImages/Collider.AppImage"

    local group
    group=$(id -gn "$REAL_USER")
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$REAL_HOME/.local/bin"
    ln -sfn "$REAL_HOME/AppImages/Collider.AppImage" "$REAL_HOME/.local/bin/collider"

    ok "First run: open Collider (~/.local/bin/collider or ~/AppImages/Collider.AppImage) and click 'Set up'. Setup downloads Neutron's engine/Wine runtime, Mud Hut and Adobe's installer (~3 GB), then adds Collider to your app menu."
    ok "Install Photoshop/Premiere/After Effects inside Collider (from Adobe with your subscription, or from an offline/existing Windows install). Dynamic Link works when Premiere and After Effects share a prefix."
    ok "Updates: Collider > Update Neutron and its Adobe app update checks; update-all does not refresh Neutron/Collider."
}

section_kudu() {
    header "KUDU — all-in-one system cleaner, disk analyzer and privacy tools (AppImage)"

    # Kudu (AdventDevInc, MIT) is an Electron maintenance suite: cleaner with
    # transparent JSON rules, preview/risk levels/receipts, uninstaller, disk
    # analyzer, startup manager, network/privacy cleanup, software updater,
    # performance monitor and a lightweight malware scanner. Install the
    # official x64 AppImage from GitHub Releases with the release-API SHA-256
    # digest. Its AppImage self-updates via electron-updater; update-all does
    # not refresh it.
    warn "Kudu is a space/cleanup tool, not a speed-up or an antivirus. On Linux the registry cleaner, debloater, game mode and driver updates are Windows-only; the GUI cannot elevate, so system-wide caches need sudo ~/.local/bin/kudu --cli."
    warn "Kudu Cloud is an optional paid service (\$5/device/month) and is not configured here. Do not enable scheduled auto-cleanup without reviewing its rules; nothing is scheduled or cleaned by this section."
    warn "It is an Electron AppImage (~160 MB, higher RAM than BleachBit). For CLI maintenance on Fedora, dnf/flatpak/journalctl remain the native route."

    step "FUSE 2 for AppImages" dnf -y install fuse fuse-libs
    step "Kudu (latest AppImage, SHA-256 verified)" \
        install_latest_github_appimage_user "AdventDevInc/kudu" \
        "-x86_64.AppImage" "$REAL_HOME/AppImages/Kudu.AppImage"

    local group tmp desktop icon
    group=$(id -gn "$REAL_USER")
    install -d -o "$REAL_USER" -g "$group" -m 0755 "$REAL_HOME/.local/bin"
    ln -sfn "$REAL_HOME/AppImages/Kudu.AppImage" "$REAL_HOME/.local/bin/kudu"

    # The AppImage ships its .desktop entry and icon; copy them into the user's
    # app menu and rewrite Exec so the launcher follows the installed AppImage
    # across self-updates.
    tmp=$(mktemp -d)
    if step "Kudu desktop assets (from the verified AppImage)" \
        bash -c "cd \"\$1\" && \"\$2\" --appimage-extract >/dev/null 2>&1" bash "$tmp" \
        "$REAL_HOME/AppImages/Kudu.AppImage"; then
        desktop=$(find "$tmp/squashfs-root" -maxdepth 4 -name '*.desktop' 2>/dev/null | head -n1)
        icon=$(find "$tmp/squashfs-root" -type f -name '*.png' 2>/dev/null | head -n1)
        if [[ -n "$desktop" ]]; then
            awk -v exe="$REAL_HOME/AppImages/Kudu.AppImage" \
                '$0 ~ /^Exec=/ { print "Exec=" exe; next } { print }' \
                "$desktop" > "$tmp/kudu.desktop"
            if [[ -n "$icon" ]]; then
                step "Kudu icon" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                    "$icon" "$REAL_HOME/.local/share/icons/hicolor/256x256/apps/kudu.png"
                sed -i "s|^Icon=.*|Icon=$REAL_HOME/.local/share/icons/hicolor/256x256/apps/kudu.png|" \
                    "$tmp/kudu.desktop"
            fi
            step "Kudu desktop entry" install -D -o "$REAL_USER" -g "$group" -m 0644 \
                "$tmp/kudu.desktop" "$REAL_HOME/.local/share/applications/kudu.desktop"
        else
            warn "Kudu AppImage did not expose a desktop entry; launch it with ~/.local/bin/kudu."
        fi
    else
        warn "Kudu AppImage did not expose its desktop assets; launch it with ~/.local/bin/kudu."
    fi
    rm -rf "$tmp"

    ok "Launch Kudu from your app menu or ~/.local/bin/kudu; for system caches run: sudo ~/.local/bin/kudu --cli"
    ok "Kudu self-updates from GitHub (AppImage); update-all does not refresh it — re-run this section to update now."
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
# Preserve the original invocation: the loop below shifts $@ away, so the
# "run with sudo" hint (require_root) would otherwise lose the user's flags.
ORIGINAL_ARGS=("$@")
while [[ $# -gt 0 ]]; do
    case "$1" in
        --menu)        MENU_MODE="yes"; shift ;;
        --nvidia)      FORCE_NVIDIA="yes"; shift ;;
        --no-nvidia)   FORCE_NVIDIA="no"; shift ;;
        --only)        if [[ -n "${2:-}" ]]; then
                           ONLY_SECTIONS="$2"; shift 2
                       else
                           err "--only needs a comma-separated section list"; exit 1
                       fi ;;
        --skip)        if [[ -n "${2:-}" ]]; then
                           SKIP_SECTIONS="$2"; shift 2
                       else
                           err "--skip needs a comma-separated section list"; exit 1
                       fi ;;
        --with)        if [[ -n "${2:-}" ]]; then
                           WITH_SECTIONS="$2"; shift 2
                       else
                           err "--with needs a comma-separated section list"; exit 1
                       fi ;;
        --agent-skills-profile)
                       if [[ "${2:-}" =~ ^(core|extras|full)$ ]]; then
                           AGENT_SKILLS_PROFILE="$2"; shift 2
                       else
                           err "--agent-skills-profile takes: core|extras|full"; exit 1
                       fi ;;
        --parallel)    if [[ "${2:-}" =~ ^[0-9]+$ ]] && (( $2 >= 1 && $2 <= 20 )); then
                           PARALLEL_DL="$2"; shift 2
                       else
                           err "--parallel takes a number 1-20"; exit 1
                       fi ;;
        --dns)         if [[ -n "${2:-}" && -n "${DNS_PROVIDERS[$2]:-}" ]]; then
                           DNS_PROVIDER="$2"; DNS_PROVIDER_SET="yes"; shift 2
                       else
                           err "--dns takes: quad9|cloudflare"; exit 1
                       fi ;;
        --scx)         if [[ -z "${2:-}" ]]; then
                           err "--scx needs a verb: on|off|status|boot-on|boot-off"; exit 1
                       elif command -v scx-toggle >/dev/null 2>&1; then
                           exec scx-toggle "$2"
                       else
                           err "scx-toggle not installed — run with --with gametweaks first"
                           exit 1
                       fi ;;
        --battery)     if [[ -z "${2:-}" ]]; then
                           err "--battery needs a verb: <40-100>|full|status|apply"; exit 1
                       elif command -v battery-limit >/dev/null 2>&1; then
                           exec battery-limit "$2"
                       else
                           err "battery-limit not installed — run with --with battery first"
                           exit 1
                       fi ;;
        --list)        printf 'default:  %s\n' "${DEFAULT_SECTIONS[*]}"
                       printf 'optional: %s\n' "${OPTIONAL_SECTIONS[*]}"; exit 0 ;;
        -h|--help)     usage; exit 0 ;;
        *)             err "Unknown option: $1"; exit 1 ;;
    esac
done

main() {
# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
# --only is an explicit selection; --skip and --with modify the defaults, so
# combining them is contradictory. Refuse rather than let --only win silently.
if [[ -n "$ONLY_SECTIONS" && ( -n "$SKIP_SECTIONS" || -n "$WITH_SECTIONS" ) ]]; then
    err "--only cannot be combined with --skip or --with"
    err "  use only --only a,b,c, or the default set with --skip/--with"
    exit 1
fi

validate_sections --only "$ONLY_SECTIONS"
validate_sections --skip "$SKIP_SECTIONS"
validate_sections --with "$WITH_SECTIONS"

require_root "${ORIGINAL_ARGS[@]}"
require_fedora
require_mutable_system
touch "$LOG_FILE"

# --dns is meaningless without the section that consumes it; say so instead of
# letting the flag disappear silently.
if [[ -n "$DNS_PROVIDER_SET" ]] && ! section_enabled privacy; then
    warn "--dns only applies to the privacy section; add --with privacy"
fi

# Same for a profile: it changes what agent-skills installs, nothing else.
if [[ "$AGENT_SKILLS_PROFILE" != "core" ]] && ! section_enabled agent-skills; then
    warn "--agent-skills-profile only applies to the agent-skills section; add --with agent-skills"
fi

header "Fedora post-install (v3) — log: $LOG_FILE"
log "User: $REAL_USER | GPU(s): $(lspci -nn | grep -Ei 'vga|3d' | sed 's/^[0-9a-f:.]* //' | paste -sd ' | ')"

# Interactive picker overrides section selection with exactly the checked set.
# No flags + a keyboard -> the picker opens by default (nothing pre-checked;
# mark what you want). A piped script still has a keyboard on
# /dev/tty; files, /dev/null and piped jobs without a controlling terminal run
# the defaults straight through so nothing hangs. Any explicit flag keeps the
# script non-interactive, exactly as before.
if [[ "$MENU_MODE" == "yes" ]] || [[ ${#ORIGINAL_ARGS[@]} -eq 0 ]]; then
    if open_menu_input; then
        run_menu
    elif [[ "$MENU_MODE" == "yes" ]]; then
        err "--menu needs an interactive terminal (stdin is not a TTY)"
        exit 1
    else
        log "No interactive keyboard; running the default sections."
    fi
fi

for s in "${DEFAULT_SECTIONS[@]}" "${OPTIONAL_SECTIONS[@]}"; do
    if section_enabled "$s"; then
        "section_$s"
    else
        log "Skipping section: $s - ${SECTION_DESC[$s]:-optional section}"
    fi
done

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
header "DONE"
if [[ ${#FAILED_STEPS[@]} -gt 0 ]]; then
    err "Some steps failed:"
    for f in "${FAILED_STEPS[@]}"; do err "  - $f"; done
    warn "Re-running the script is safe; it retries only what's needed."
else
    ok "All steps completed successfully."
fi

if has_nvidia_gpu && [[ "$FORCE_NVIDIA" != "no" ]] &&
   rpm -qa --qf '%{NAME}\n' 2>/dev/null | grep -Eq '^akmod-nvidia(-|$)'; then
    NVIDIA_BRANCH=$(nvidia_branch)
    if ! NVIDIA_KERNEL=$(newest_kernel); then
        warn "Could not identify the newest installed kernel — do not reboot until verified manually."
        REBOOT_BLOCKED=1
    else
        verify_nvidia_module "$NVIDIA_KERNEL" "$NVIDIA_BRANCH"
        warn "If Secure Boot: expect the MOK Manager screen on reboot"
    fi
fi
# Third-party repos are the usual reason `dnf system-upgrade` fails: a COPR or
# vendor repo with no chroot for the new release stops the transaction dead. The
# COPRs we enable get skip_if_unavailable, but vendor repos (Docker, VS Code,
# RPM Fusion) do not — so list everything non-Fedora while the user is looking.
header "THIRD-PARTY REPOSITORIES"
mapfile -t EXTRA_REPOS < <(dnf repolist --enabled 2>/dev/null |
    awk 'NR>1 && $1 !~ /^(fedora|updates|repo|Last)/ {print $1}')
if [[ ${#EXTRA_REPOS[@]} -gt 0 ]]; then
    warn "These are not Fedora repos. Before a 'dnf system-upgrade', disable any"
    warn "that has not published packages for the new release. The groups do not"
    warn "share the same upgrade risk:"
    warn "  RPM Fusion  — driver/codec packages, tracks Fedora & EPEL releases"
    warn "  COPR        — user/namespace builds, the most likely to go stale"
    warn "  Vendor      — upstream repos (Docker, VS Code), track their own cadence"
    for r in "${EXTRA_REPOS[@]}"; do
        case "$r" in
            rpmfusion*) label="RPM Fusion" ;;
            protonvpn-fedora-stable) label="Proton VPN (per-release)" ;;
            copr:*)     label="COPR" ;;
            *)          label="Vendor" ;;
        esac
        warn "  - [$label] $r"
    done
    warn "Disable one:  dnf config-manager setopt <repo-id>.enabled=0"
else
    ok "No third-party repositories enabled"
fi

if [[ -n "$REBOOT_BLOCKED" ]]; then
    warn "Do not reboot: the NVIDIA setup above did not finish cleanly. Fix it first."
else
    warn "Reboot recommended:  systemctl reboot"
fi
}

main "$@"
