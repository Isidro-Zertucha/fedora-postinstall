# fedora-postinstall

An opinionated, **idempotent** post-install script for **Fedora Workstation** (GNOME, KDE Plasma & COSMIC).
Codecs, hardware video acceleration, NVIDIA with Secure Boot signing, Flatpak, a gaming stack,
Btrfs snapshots, a dev environment, virtualization, and quality-of-life tooling — one command, safe to re-run.

Desktop-aware and GPU-aware: it detects your hardware and desktop and only installs what fits.

---

## Quick start

> Requires **Fedora Workstation** and a user with `sudo`. Nothing is installed until you run it.
> Image-based Fedora (Silverblue, Kinoite, **COSMIC Atomic**, Bazzite) is **not supported**: the
> script detects the ostree deployment and aborts instead of failing halfway through.

### Run it straight from GitHub (no download)

```bash
curl -fsSL https://raw.githubusercontent.com/Isidro-Zertucha/fedora-postinstall/main/fedora-postinstall.sh | sudo bash
```

That is all. With **no arguments**, the script opens a step-by-step picker: it walks through
seven categories — System, Hardware, Desktop & info, Development, Gaming,
Media & creativity and Productivity — one screen at a time. Nothing starts checked: you mark the sections to install, so
nothing runs unseen. Use `↑`/`↓` to move, `SPACE` to toggle (`x` = install, blank = skip),
`←`/`→` to change category, `a`/`n` to select or clear the current category, `d` to restore the
default set, and `ENTER` to advance. The last screen shows the
full selection before installing; `q` cancels at any point. You do not need to learn any options:
everything is chosen on screen. The picker reads the controlling terminal, so it still works when the
script arrives on stdin. Without a real terminal (an unattended script, for example) the defaults run
by themselves, so nothing ever hangs waiting for a prompt.

---

## What it installs

### Default sections (run in order)

| Section   | What it does |
|-----------|--------------|
| `base` | dnf tuning (auto-probed parallel downloads), full update, RPM Fusion (free + nonfree + tainted), firmware updates via LVFS, faster boot, **screen/keyboard backlight restore after suspend/hibernate**, an `update-all` helper |
| `codecs` | Full `ffmpeg`, GStreamer plugins, and per-GPU hardware video acceleration (AMD / Intel / NVIDIA) |
| `nvidia` | Proprietary driver (akmod) + CUDA/NVENC, **driver branch matched to the GPU** (legacy `580xx`/`470xx`/`390xx` for pre-Turing cards), **open kernel modules** (needed for RTX 50-series), and **Secure Boot module signing** (MOK enrollment) — *auto-detected* |
| `flatpak` | Flatpak + **Flathub** repository (unfiltered), ready for every other Flatpak section |
| `snapper` | Btrfs snapshots **around every dnf transaction** (dnf5 actions hook, verified at install time), **Btrfs Assistant** GUI, and a **GRUB snapshot submenu** (`grub-btrfs`) so a broken system can boot back into an older snapshot. Skipped if root isn't Btrfs. See [Snapshots and rollback](#snapshots-and-rollback-default-snapper-section) |
| `virt` | KVM/QEMU + virt-manager |

### Optional sections (choose them in the picker)

The picker groups these by theme. Each application or tool is its own checkbox;
only coherent packages, drivers and tweaks stay grouped. Default sections also
appear in their matching picker category below. The installer still runs them in
catalog order; the headings below only make the choices easier to scan.

#### System

| Section      | What it does |
|--------------|--------------|
| `privacy` | Encrypted DNS (**DNS-over-TLS**) via systemd-resolved. **Quad9** by default — malware/phishing blocking, DNSSEC validation, no user IP logging. Works with Proton VPN: only the encrypted tunnel link relaxes DoT (see below). Off unless you select it in the picker |
| `base` | dnf tuning (auto-probed parallel downloads), full update, RPM Fusion (free + nonfree + tainted), firmware updates via LVFS, faster boot, **screen/keyboard backlight restore after suspend/hibernate**, an `update-all` helper |
| `codecs` | Full `ffmpeg`, GStreamer plugins, and per-GPU hardware video acceleration (AMD / Intel / NVIDIA) |
| `snapper` | Btrfs snapshots **around every dnf transaction** (dnf5 actions hook, verified at install time), **Btrfs Assistant** GUI, and a **GRUB snapshot submenu** (`grub-btrfs`) so a broken system can boot back into an older snapshot. Skipped if root isn't Btrfs. See [Snapshots and rollback](#snapshots-and-rollback-default-snapper-section) |
| `virt` | KVM/QEMU + virt-manager |
| `tailscale` | **Tailscale** mesh VPN from Fedora's own repos, with the upstream-verified **Trayscale** GTK4 GUI (Flathub) and its tray icon autostarted for your desktop user. Login stays a manual browser flow. See [VPNs](#vpns-optional-tailscale-and-protonvpn-sections) |
| `protonvpn` | **Proton VPN** GUI + CLI from Proton's **official per-Fedora RPM repo**, with the signing-key fingerprint verified before import. Includes Stealth/Smart Protocol on Linux; adds a vendor repo that needs checking before a Fedora upgrade. See [VPNs](#vpns-optional-tailscale-and-protonvpn-sections) |
| `net-merge` | **net-merge** ([net-merge/net-merge](https://github.com/net-merge/net-merge), MIT) — uses several internet connections at once (Wi-Fi, Ethernet, USB tethering, phone hotspot) by assigning each new connection to a link. Installed from its signed Fedora repo at `pkg.net-merge.org` (GPG key fingerprint `0168 C7AB 7772 1656 9048 11AE 904F 61E7 F4F1 C2A1` verified before import; `repo_gpgcheck=1` enforced), so `dnf`/`update-all` keep it current. It is per-connection load balancing, **not** bonding: one single connection stays on one link, and it does not help if both links share one ISP/router. Needs `CAP_NET_ADMIN`/`CAP_NET_RAW` (setcap) and a TUN interface; it does nothing with a VPN app (ProtonVPN/Tailscale/WireGuard) on the same computer, websites may see different public IPs, and phone tethering uses mobile data. For a private LAN plus an extra internet connection, use NetworkManager's "Use this connection only for resources on its network" (`ipv4.never-default yes`) instead of net-merge |
| `kudu` | **Kudu** ([AdventDevInc/kudu](https://github.com/adventdevinc/kudu), MIT) — cross-platform maintenance suite: system/browser/app/game/AI-tool cache cleaner (preview + risk levels + exclusions + receipts, ~158 Linux rules), uninstaller with leftovers, disk analyzer, startup manager, network/privacy cleanup, software updater, performance monitor, YARA/heuristic malware scanner, CLI (`kudu --cli --json`) and optional Kudu Cloud (paid, **not configured here**). Installs the official x64 **AppImage** from GitHub Releases with SHA-256 verification from the release API into `~/AppImages/Kudu.AppImage`, FUSE 2, a `~/.local/bin/kudu` link and its desktop entry from the verified AppImage. Linux has no RPM/Flatpak; the AppImage self-updates from GitHub (`update-all` does not refresh it; re-running the section also updates it). Windows-only tools (registry cleaner, debloater, game mode, driver updates) do not apply. The GUI cannot elevate, so system caches/logs need `sudo ~/.local/bin/kudu --cli`; no scheduled auto-cleanup or daemon is enabled. Electron app (~160 MB, higher RAM than BleachBit); it is a cleaner/space tool, not a speed-up or a replacement for ClamAV or Fedora's `dnf`/`flatpak`/`journalctl` maintenance |

#### Hardware

| Section      | What it does |
|--------------|--------------|
| `nvidia` | Proprietary driver (akmod) + CUDA/NVENC, **driver branch matched to the GPU** (legacy `580xx`/`470xx`/`390xx` for pre-Turing cards), **open kernel modules** (needed for RTX 50-series), and **Secure Boot module signing** (MOK enrollment) — *auto-detected* |
| `automount` | Internal **labeled BTRFS/ext4** drives mounted at boot under `/run/media/system/<LABEL>` and shown in the file manager. Fedora-native adaptation of Bazzite's `ujust automounting`: a oneshot systemd unit with `nofail`, so a missing disk cannot break boot. Skips removable devices, unlabeled partitions, anything already mounted and anything already in `/etc/fstab` — that file is never edited. NTFS/exFAT and encrypted drives stay out of scope |
| `battery` | Charge threshold, default 80%, persisted across reboot **and** resume. Vendor-neutral: detected from the `power_supply` sysfs class, so Lenovo, ASUS, ThinkPad, Huawei and Framework are one code path. Installs the `battery-limit` tool |
| `legion` | Lenovo Legion power/fan control through the **native kernel** `platform_profile` (Fn+Q, `powerprofilesctl`, or the desktop power panel). It deliberately does **not** install the stale LenovoLegionLinux DKMS module: if the kernel lacks support it prints the manual build steps instead. It also installs the generic sleep hook, so the panel and keyboard backlight come back after suspend/hibernate |
| `asus` | asusctl + supergfxctl + **rog-control-center** (GUI for lighting and fan curves), all from the asus-linux.org COPR, plus the TUF/ROG **keyboard backlight**: the section turns it on, a udev rule restores it after every boot, and the sleep hook puts back the level you left after suspend/hibernate (`asusctl leds set off\|low\|med\|high` changes it live, `asusctl aura effect …` changes the TUF effect) |
| `solaar` | **Solaar** — Logitech HID++ pairing, battery and per-device settings from Fedora’s own repo (no out-of-tree module) |
| `piper` | **Piper + ratbagd** — gaming mice DPI, buttons and onboard-memory LEDs from Fedora’s own repo |
| `openrgb` | **OpenRGB** — RGB lighting control from Fedora’s own repo; some motherboard/RAM controllers may need `modprobe i2c-dev` |
| `input-remapper` | **input-remapper** — remap keys and mouse buttons, with its `input-remapper.service` enabled |
| `openmouse` | **OpenMouse Desktop**, a native GPUI/Rust configurator for 100+ gaming mice and keyboards (Logitech, Razer, plus ODM brands such as Ajazz, Attack Shark, VXE and ATK that Solaar/Piper do not reach). Latest Linux tarball from GitHub with SHA-256 verification, installed under `~/.local` so its in-app updater can replace it; a mouse-only `udev` rule opens the vendor `hidraw` collection without exposing a combo receiver's keyboard. It is not a driver, and it needs no Chromium/WebHID or Bridge. Opt-in only; autostart stays off by default |
| `printing` | **Printers and scanners with no vendor drivers.** CUPS + `ipp-usb` handle IPP Everywhere printers (USB and network), `sane-airscan` finds network scanners over eSCL/AirPrint, and mDNS discovery is enabled. A GUI per desktop: Plasma Print Manager + Skanlite on KDE, printer settings + Simple Scan elsewhere. No PPD, no proprietary driver, nothing to rebuild when CUPS moves |

#### Desktop & info

| Section      | What it does |
|--------------|--------------|
| `flatpak` | Flatpak + **Flathub** repository (unfiltered), ready for every other Flatpak section |
| `flatseal` | **Flatseal** — Flatpak permission manager (Flathub) |
| `warehouse` | **Warehouse** — Flatpak lifecycle: rollback, runtimes, pinning and leftover user data (Flathub) |
| `gearlever` | **Gear Lever** — AppImage integration and updates (Flathub) |
| `extension-manager` | **Extension Manager** — GNOME Shell extensions (Flathub; GNOME only) |
| `appearance` | **KDE-only polish.** A derived **Willow Light** theme (falls back to Papirus Light on a fresh install) keeps the pack for KDE/Plasma/system icons but restores the original vendor artwork for every application — Firefox, Steam, Discord, LibreOffice and the Orca IDE keep their own marks. Pack and derived theme are installed system-wide in `/usr/share/icons` so the login screen can read them, and the greeter's power/restart buttons use the same icons. Plus the **Darkly** application style and window decoration from its COPR (guarded: if the repo has no build for your Fedora release the section leaves the stock style alone), **Material-minimal window buttons** (minimise / maximise / close on the right, large, centred title, outlined close), **square maximised corners** with the title bar kept, and a **Dolphin** that matches the rest of the desktop (26 px Places icons, 22 px details, 48 px previews, hidden menu bar, translucent panes, calmer selection). A **subtle outlined frame** on floating windows keeps the border low-contrast while maximised windows stay square and borderless. Every key is written individually, so re-running preserves any other setting in the same file. Skipped on GNOME and COSMIC. The Caelestia shell itself is a separate installer — see [CAELESTIA.md](CAELESTIA.md) |
| `mycomputer` | **My Computer**, a drives/volumes panel for GNOME Files (Nautilus) from upstream's own COPR. Optional because it hooks Nautilus internals rather than the stable extension API, and the COPR only builds for Fedora 43+. GNOME-only: it does nothing if Nautilus is absent |
| `mousam` | **Mousam**, a weather desktop widget from verified Flathub (`io.github.amit9838.mousam`) |
| `gsconnect` | **GSConnect**, the KDE Connect implementation for GNOME — notifications, clipboard, file transfer, media and volume control with your phone. Installed from Fedora's own package (`gnome-shell-extension-gsconnect` + `nautilus-gsconnect`) and enabled for your user. GNOME only: Plasma already ships KDE Connect, and the two must not run together. Pairing needs the KDE Connect service allowed in your Wi-Fi firewall zone, for example `sudo firewall-cmd --permanent --zone=home --add-service=kdeconnect && sudo firewall-cmd --reload` |
| `aura` | **Aura** — live wallpapers via its upstream checksum-verified installer (GNOME support experimental) |
| `disk-usage` | Graphical disk usage viewer for the desktop: **Filelight** on KDE or **Baobab** on COSMIC |
| `gnome-tweaks` | **GNOME Tweaks** — shell, theme and font settings (GNOME only) |
| `archives` | Archive formats (`unzip`, `p7zip`, `p7zip-plugins`, `unrar`) plus the desktop archive GUI (file-roller or ark) |
| `fonts` | Open fonts — Noto Emoji/Sans, JetBrains Mono and Fira Code — plus metric-compatible Liberation/Carlito/Caladea substitutes and genuine **Microsoft core fonts** (downloaded and SHA-256 verified, with `cabextract`/fontconfig tooling) |
| `fastfetch` | **fastfetch** — system information display for the terminal |
| `tldr` | **tldr** — simplified man pages with community examples |
| `wl-clipboard` | **wl-clipboard** — Wayland clipboard CLI (`wl-copy`/`wl-paste`) |
| `mission-center` | **Mission Center** — graphical system monitor with per-process GPU, VRAM and encoder load (Flathub) |
| `openxplorer` | **OpenXplorer**, a Windows 11 File Explorer-style file manager for Linux (native GTK 4: tabs, split panes, SMB/SFTP/FTP/WebDAV/NFS, archives as folders, undo, search). Not on Flathub, so it is installed from the project's own signed Flatpak remote (`https://openxplorer.app/openxplorer.flatpakref`, app ID `io.winspace.Development`), which adds an update remote and pulls the GNOME runtime from Flathub; `update-all` keeps it current through `flatpak update`. It never changes your default file manager or other apps' Open/Save dialogs — enable those from its Settings. x86_64 only; upstream's RPM has no repo and only targets the newest Fedora release |

#### Development

| Section      | What it does |
|--------------|--------------|
| `cli-tools` | Core CLI/build tools: `git`, `gh` (GitHub CLI), `glab` (GitLab CLI), `make`, `gcc`, `gcc-c++`, `zsh`, `tmux`, `jq`, `ripgrep`, `fd-find`, `fzf`, and the `script` terminal recorder (`util-linux-script`) |
| `podman` | **Podman-as-Docker** — rootless `docker` alias, Docker Compose v2 static binary, per-user Podman socket and `DOCKER_HOST` — plus **Podman Desktop** (container GUI, Flathub); build with `podman build` and `up --no-build` |
| `distrobox` | Containerized dev environments (Podman-backed) + DistroShelf GUI |
| `nvm` | **nvm + Node.js LTS** — per-user Node version manager and the current LTS release |
| `uv` | **uv** — Python project/tool manager (Fedora package) |
| `go` | The **Go toolchain** (`golang`) |
| `rust` | **Rust via rustup** — stable toolchain with `rustc`, `cargo`, `rustfmt` and `clippy`, user-level in `~/.cargo` |
| `fvm` | **FVM** — Flutter Version Management: standalone binary from GitHub Releases, SHA-256 verified, linked into `~/.local/bin`; Flutter SDKs downloaded on demand into `~/fvm`. Adds `~/fvm/default/bin` (and `~/.local/bin`) to PATH for bash/zsh/fish, so after `fvm install stable && fvm global stable` the `flutter`/`dart` commands come from FVM. Use `fvm use <version>` per project (commit `.fvmrc`, ignore `.fvm/`); FVM is the single Flutter SDK manager — do not also install Flutter from snap/dnf or the VS Code installer |
| `javm` | **javm** — Java/JDK version manager: standalone static binary from GitHub Releases, SHA-256 verified, installed in `~/.local/bin/javm`, installs and uses the current **LTS** JDK by default, per-project `.java-version` without touching system Java, shell integration added for bash/zsh/fish |
| `android-sdk` | **Android SDK without Android Studio** (x86_64): Google's `cmdline-tools` zip pinned and SHA-256 verified (24.0), unpacked into `~/Android/Sdk/cmdline-tools/latest`; then `sdkmanager` accepts the licenses and installs `platform-tools`, `platforms;android-36` and `build-tools;36.0.0` as the user. Adds `ANDROID_HOME` and the SDK bins to PATH for bash/zsh/fish. Uses **javm** (current LTS JDK) and installs it if missing; works with **FVM** — no Android Studio or emulator required for building APKs |
| `kotlin` | **Kotlin** — official command-line compiler from JetBrains' latest GitHub release (API SHA-256 verified) unpacked into `~/.local/opt/kotlinc`, with `kotlinc`/`kotlin` linked into `~/.local/bin`; adds `~/.local/bin` to PATH when missing (bash/zsh/fish). Uses **javm**'s current LTS JDK and installs javm if missing. Gradle projects use their own wrapper (`./gradlew`), so no global Gradle is installed; pair with the official **Kotlin by JetBrains** VS Code extension or IntelliJ IDEA. Warns (without removing) if an older Kotlin RPM or SDKMAN directory is present and is updated by re-running the `kotlin` section |
| `deskdive` | **DeskDive** — native Rust AI desktop-control binary from the latest GitHub release (API SHA-256 verified), installed user-owned at `~/.local/bin/deskdive` with its MIT/Apache licenses under `~/.local/share/doc/deskdive`. Adds `~/.local/bin` to PATH when missing (bash/zsh/fish) and registers its own KDE KWin entry on Plasma. Does **not** configure model providers, API keys or coding-agent MCP entries automatically: connect explicitly with `deskdive connect opencode` (or `claude-code`, `codex`, `cursor`), and check readiness with `deskdive doctor` (optional ffmpeg/audio tools stay on demand). Re-running the `deskdive` section updates the binary; `update-all` does not replace it |
| `vscode` | **Visual Studio Code** from Microsoft’s signed repo |
| `dbeaver` | **DBeaver Community** — database IDE (Flathub) |
| `orca` | **Orca** — Stably’s Agent Development Environment for coding agents in parallel worktrees; its Linux CLI is `orca-ide`, so it never collides with the GNOME screen reader at `/usr/bin/orca`; latest `.rpm` from GitHub Releases, no vendor repo |
| `opencode` | **OpenCode 2** — terminal AI coding agent, installed per-user via the official V2 installer into `~/.opencode/bin` and wired into the shell rc |
| `claude` | **Claude Code CLI** — Anthropic's terminal coding agent, installed per-user with the official native installer (`curl -fsSL https://claude.ai/install.sh \| bash`) into `~/.local/bin/claude`; native installs self-update |
| `codex` | **Codex CLI** — OpenAI's terminal coding agent, installed per-user with the official standalone installer (`CODEX_NON_INTERACTIVE=1`) into `~/.local/bin/codex`; also installs the `bubblewrap` sandbox prerequisite |
| `cli-anything` | [CLI-Anything](https://github.com/HKUDS/CLI-Anything) via `uv tool install cli-anything-hub`: the **`cli-hub`** package manager for agent-native CLIs (browse, search, install, update). Each generated CLI drives the real app, so install that app too (GIMP, Blender, LibreOffice…). When OpenCode is present, also installs the upstream `/cli-anything`, `/cli-anything-refine`, `/cli-anything-test`, `/cli-anything-validate` and `/cli-anything-list` commands plus `HARNESS.md` into `~/.config/opencode/commands/` (or `command/` on older builds). Update with `uv tool upgrade cli-anything-hub` |
| `agent-skills` | Curated **Pocock** skills for **OpenCode 2, Codex CLI and Claude Code** — **core** (9), **extras** (15) or **full** (18) — pinned by commit and copied to `~/.config/opencode/skills/`, with compatibility links in `~/.agents/skills/` (Codex) and `~/.claude/skills/` (Claude Code). Opt-in, no plugin, never overwrites an existing skill. See [Agent skills](#agent-skills-optional-agent-skills-section) |
| `agent-pipeline` | The Pocock **spec → tickets → implement** workflow (`to-spec`, `to-tickets`, `implement`, `setup-matt-pocock-skills`) on top of `core`, installed for **OpenCode 2, Codex CLI and Claude Code**. Opt-in and single-workspace: one ticket at a time in the current checkout, no per-ticket worktrees. See [Pipeline](#pipeline-optional-agent-pipeline-section) |
| `agent-guardrails` | Proportionality, delegation and verification rules written for **OpenCode 2** (`~/.config/opencode/AGENTS.md`), **Codex CLI** (`~/.codex/AGENTS.md`) and **Claude Code** (`~/.claude/CLAUDE.md`), plus an OpenCode **secret deny-list** for the `read`/`edit` tools. Opt-in, never edits existing rules files or `opencode.json(c)`. See [Agent guardrails](#agent-guardrails-optional-agent-guardrails-section) |
| `engram` | **Engram**, persistent local memory for **OpenCode 2**: a pinned, SHA-256-verified binary plus the upstream plugin/MCP setup for OpenCode. Data stays in `~/.engram/engram.db`; opt-in. See [Engram](#engram-optional-engram-section) |
| `context7` | **Context7 MCP** — Upstash's hosted library documentation server for **OpenCode 2, Claude Code and Codex CLI**. Remote Streamable HTTP (`https://mcp.context7.com/mcp`), no Node/npm and no API key required; registers for every detected agent and leaves existing `context7` entries untouched. See [Context7](#context7-optional-context7-section) |
| `godot` | **Godot Engine** — the 2D/3D game engine and editor from Fedora's own repositories (`godot` package), so `dnf`/`update-all` keep it current with no vendor repo and no Flatpak sandbox between the editor and your project files. Export templates stay an opt-in download inside the editor (Editor → Manage Export Templates), not part of the post-install |

#### Gaming

| Section      | What it does |
|--------------|--------------|
| `steam` | **Steam + `steam-devices`** from RPM Fusion’s Steam repo |
| `gametweaks` | Gaming tools and tweaks: **gamescope**, **MangoHud** (64- and 32-bit overlay stack), **GOverlay**, **vkBasalt**, **GameMode**, **protontricks**, **ProtonPlus** (with Proton tool updates scheduled on boot), plus kernel tweaks (`scx_lavd` scheduler as a toggle, `split_lock_detect=off`, `vm.max_map_count` SteamOS value) |
| `heroic` | Heroic Games Launcher (Flathub) — GOG, Epic and Amazon libraries. GOG Galaxy still has no Linux client (announced July 2026, no release date), so this is how you get a GOG library on Fedora. |
| `aurora` | **Aurora**, a Steam-style game launcher, installed from the latest GitHub release with SHA-256 verification from the release API. **BETA — release candidate, not for daily use**; opt-in only, never part of the default set or the Steam stack. You accept the risk of whatever the latest beta tag ships |
| `heronite` | **Heronite**, a multi-store game library and launcher, installed from the latest Fedora RPM on GitHub Releases and verified against that release's `SHA256SUMS`. Opt-in only, not part of the Steam stack |
| `fastclient` | **FastClient**, a Minecraft launcher installed as `~/.local/opt/FastClient/FastClient.AppImage` from the official latest release at `https://files.fastclient.net/`. Its RPM build is a system package whose Tauri updater refuses to replace itself, so the user-owned AppImage is the self-updating channel. Upstream publishes a minisign signature but no SHA-256 digest; the launcher verifies the signed update feed itself |
| `fullsteam` | **Full Steam Ahead**, which imports games from other stores into Steam, from verified Flathub (`dev.creeperkatze.full-steam-ahead`) |
| `nexus` | **Nexus Launcher**, an unofficial Xodus-based client for **Microsoft Store / Xbox (PC Game Pass)** games. Latest GitHub release AppImage with SHA-256 verification, installed under `~/.local` so its in-app updater can replace it; the desktop entry and icon come from the verified AppImage. On first run it downloads the Nexus backend and its Wine-based runtime. Opt-in only, not part of the Steam stack; a valid Microsoft Store purchase or PC Game Pass subscription is required |
| `anvildroid` | **AnvilDroid** + Waydroid for Android games, including **COD Mobile**. Opt-in only: the installer adds Waydroid from Fedora's repos, enables its container service and installs the AnvilDroid controller from the latest GitHub release with SHA-256 verification. AMD + Mesa is the default; NVIDIA requires answering `s` to an interactive prompt. See [AnvilDroid / COD Mobile](#anvildroid--cod-mobile-optional-anvildroid-section) for the manual validation gates, GUI steps and account-risk warning |
| `gamypad` | **Gamypad** — use an Android phone as a **virtual Xbox 360 controller** over the local network. Installs the latest GitHub release Linux AppImage (SHA-256 verified from the release API) as `~/AppImages/Gamypad.AppImage`, links `~/.local/bin/gamypad`, adds a desktop entry, downloads the matching phone APK to `~/Downloads/Gamypad-Android.apk` (also SHA-256 verified) for sideloading, and adds a `/dev/uinput` udev rule so the desktop user can create the virtual gamepad without root. Phone and PC must be on the same LAN; virtual gamepads may be detected by anti-cheat systems. Re-running the section updates the AppImage/APK; `update-all` does not refresh them |

#### Media & creativity

| Section      | What it does |
|--------------|--------------|
| `vlc` | **VLC** — media player, installed from RPM Fusion free (the section enables the free repo automatically if needed) |
| `easyeffects` | **EasyEffects** — per-device EQ and mic noise reduction via RNNoise, a PipeWire effect chain (Flathub) |
| `aptx` | **aptX** Bluetooth audio — the patent-encumbered PipeWire codec from RPM Fusion |
| `streaming` | OBS Studio + virtual camera (`v4l2loopback`) — screen capture and streaming; native because the virtual camera is a host kernel module |
| `ytdlgui` | **Open Video Downloader** ([youtube-dl-gui](https://github.com/jely2002/youtube-dl-gui)), a desktop GUI for `yt-dlp` — video/audio, subtitles, playlists and quality choice. Latest GitHub release with SHA-256 verification from the release API; the GUI manages its own yt-dlp downloader |
| `limusic` | **limusic**, a music player installed as `~/AppImages/limusic.AppImage` from the latest GitHub release AppImage with SHA-256 verification from the release API. Its desktop entry and icon are taken from the verified AppImage and installed in the user's app menu; it is a self-updating AppImage that replaces itself in place, so no RPM Fusion or `mpv-libs` is needed. FUSE 2 is installed when needed |
| `gimp` | **GIMP** — raster image editor (Flathub) |
| `inkscape` | **Inkscape** — vector graphics editor (Flathub) |
| `krita` | **Krita** — tablet-first digital painting and animation (Flathub) |
| `filmcraft` | **FilmCraft** — open-source Premiere-style video editor ([storytold/filmcraft](https://github.com/storytold/filmcraft)) with a built-in MCP server for AI agents. Latest GitHub release RPM with SHA-256 verification from the release API; ships `filmcraft-cli` |
| `hyperframes` | **HyperFrames** ([heygen-com/hyperframes](https://github.com/heygen-com/hyperframes), Apache-2.0) — HTML-to-MP4 motion graphics rendered by headless Chrome + FFmpeg, with agent skills for Claude Code/Codex/OpenCode. Installs Node.js 22.19+ and npm if missing, full `ffmpeg`, the latest `hyperframes` CLI globally, and the core agent skills for the invoking user (`~/.agents/skills`, plus `~/.claude/skills` when present). Complements FilmCraft: agents author motion graphics as code, then import the MP4 into FilmCraft. First render downloads its headless Chrome shell (~300 MB); `update-all` does not refresh npm globals, so re-run the section or `npm install -g hyperframes && hyperframes skills update` to update |
| `drift` | **Drift** — quick-export Qt6/FFmpeg video editor for Reels/Shorts and game clips (Flathub) |
| `audacity` | **Audacity** — audio editor (Flathub) |
| `blender` | **Blender** — 3D creation suite (Flathub) |
| `drawio` | **draw.io Desktop** — offline diagrams, flowcharts and UML; stores diffable `.drawio` XML (Flathub) |
| `upscayl` | **Upscayl**, a free and open-source AI image upscaler, installed from Flathub (`org.upscayl.Upscayl`) |
| `photos` | **Ente Photos**, an end-to-end encrypted photo backup app, installed from verified Flathub (`io.ente.photos`) |
| `opencodesign` | **Open CoDesign**, a local-first AI design workbench for interactive HTML prototypes, slide decks and design systems (`open-codesign`). Fedora has no package and Flathub publication is deferred, so this installs the latest x86_64 `.rpm` from GitHub Releases with SHA-256 verification from the release API — no vendor repo. Upstream Linux installers are still unsigned and auto-update metadata is disabled; re-run the section or install the latest release to update (`update-all` does not refresh it) |
| `artcraft` | **ArtCraft Launcher** — installs **only the Launcher** (`ai.storyteller.artcraft-launcher`), not the 18-app Craft App Suite. From the Launcher you install/update on demand whichever Craft apps you want (PdfCraft, PhotoCraft, FilmCraft, VectorCraft, etc.) — no 4.9 GB suite download. ArtCraft is **not on Flathub**, so the Launcher comes from ArtCraft's own official signed Flatpak OCI remote (`https://getartcraft.com/artcraft-oci.flatpakrepo`, signing key fingerprint verified before the remote is added); `flatpak update`/`update-all` keep the Launcher current. FilmCraft also has its own native `filmcraft` section: whichever channel is already installed is kept and the duplicate is skipped. Opt-in; adds a non-Flathub Flatpak remote |
| `neutron` | **Neutron / Collider** (BETA) — run **your own licensed Adobe Creative Cloud apps** (Photoshop, Premiere Pro, After Effects, Lightroom Classic, Illustrator, InDesign, Audition, Media Encoder, Animate) and some other Windows creative apps on Linux through a patched Wine runtime. For colleagues who already pay for Adobe CC and need those exact apps/files; it includes **no Adobe software** and does not bypass licensing — you sign in with your own subscription. Requires a **Wayland** session (X11 experimental), a Vulkan GPU (NVIDIA/AMD/Intel), 32-bit libraries, Python 3 + `cabextract`, ~3 GB free disk plus your apps, and a display scale equal to a Windows step (100/125/150/175/200/225/250/300%). Installs the prerequisites and the official **Collider** launcher AppImage (`github.com/Nico-LaFoucate/Collider`, SHA-256 verified from the release API) into `~/AppImages/Collider.AppImage` with a `~/.local/bin/collider` link; on first launch click **Set up** to download Neutron's engine/Wine runtime, Mud Hut and Adobe's own installer, and then install apps from Adobe or from an existing Windows/offline copy. Beta 2 (Dec 2026) runs Premiere/Photoshop/After Effects/Lightroom/Media Encoder in paid work per upstream, but updates from Adobe can break it. Only download from `neutronproject.org` or `github.com/Nico-LaFoucate` (a fake GitHub copy distributes malware). `update-all` does not refresh it; update inside Collider (`Update Neutron`, app updates) or re-run the section |

#### Productivity

| Section      | What it does |
|--------------|--------------|
| `discord` | **Discord** from the official stable RPM. It is a bootstrapper that self-updates in the user session, so `update-all` does not need a special Discord step |
| `telegram` | **Telegram** from Flathub |
| `whatsapp` | **ZapFast**, a native WhatsApp companion client (Rust/egui, no browser engine). WhatsApp has no official Linux client; ZapFast links as a companion device. Installed from Plenty's signed Fedora repo (`pkgs.plenty.is`, key fingerprint verified before import) so it updates with `dnf` |
| `slack` | **Slack** (Flathub, official build). Slack's Linux app is x86_64/beta upstream; Flathub keeps it current via `flatpak update`/`update-all` with no vendor RPM repo to maintain |
| `quoth` | **Quoth**, offline private voice dictation for Linux: press a key, speak, and the text is pasted into the focused app. Installed from the signed upstream flatpakref (`dev.quoth.Quoth`), which adds Quoth's signed update remote; `update-all` keeps it current through `flatpak update`. Requires x86_64 and a Wayland session — X11 is not supported. The sandbox runs host commands for text insertion, so use it only from this trusted upstream source |
| `foliate` | **Foliate** PDF/EPUB reader (PDF, EPUB, MOBI, FB2, CBZ, dark mode, notes) with **natural narration**: Microsoft Edge neural voices through `speech-dispatcher` and eSpeak NG offline fallback; native for mounted drives |
| `newsflash` | **NewsFlash** — modern GTK RSS feed reader (Flathub) |
| `browser` | **Brave Origin** — Brave's standalone minimalist build: Shields, Chromium privacy/security patches, and none of Rewards/Wallet/VPN/Leo/News/etc. **Free on Linux.** Installed from Brave's official Fedora RPM repository (`brave-browser.repo`, `brave-origin`), so `dnf upgrade` and `update-all` keep it current. Adds a vendor repo; check its Fedora support before a system upgrade. Fedora's default browser stays Firefox; this only installs an alternative |
| `localsend` | **LocalSend** — AirDrop-style device-to-device LAN file transfer, no account (Flathub) |
| `freefilesync` | **FreeFileSync + RealTimeSync** — comparison-first folder synchronization (Flathub) |
| `syncthing` | **Syncthing** — continuous private sync across your own devices from Fedora’s repo, enabled per-user at boot (web UI at `localhost:8384`) |
| `alto` | **Alto**, the Celeste successor: a desktop GUI for **two-way folder sync** across Google Drive, Dropbox, OneDrive, Proton Drive, Nextcloud, ownCloud, Jottacloud and WebDAV. Built on rclone’s remote-control API with its own bundled rclone, and supports custom OAuth clients for Google Drive and Dropbox. Fedora has no official package or Flatpak yet and upstream’s Snap channel needs snapd, so this installs the latest x86_64 `.rpm` from GitHub Releases with SHA-256 verification from the release API — no vendor repo. Re-run the section or install the latest release to update; `update-all` does not refresh it. If an Alto Snap install is detected, the script prints the exact manual command (`sudo snap remove alto`) instead of removing it |
| `onlyoffice` | ONLYOFFICE Desktop Editors (Flathub) — OOXML-native office suite **and the single all-in-one PDF app**: edit PDF text/images, annotate/draw, fill forms, merge/split/compress/protect/redact and convert to/from Office formats, fully offline. See [Office suite: why ONLYOFFICE only](#office-suite-why-onlyoffice-only) |
| `morrow` | **Morrow**, a local-first notes/PKM workspace that replaces Obsidian and opens existing Obsidian vaults. Latest GitHub release AppImage with SHA-256 verification from the release API, installed as `~/AppImages/Morrow.AppImage` with a `~/.local/bin/morrow` shortcut and its own desktop entry/icon in your user directories. The AppImage updates itself in place from Settings → About, so it lives in a user-writable folder; FUSE 2 is installed when needed |
### AnvilDroid / COD Mobile (optional `anvildroid` section)

This section sets up the **host** for AnvilDroid, a GUI front-end for Waydroid. It installs Waydroid from Fedora's own repos, enables `waydroid-container.service`, and installs the AnvilDroid controller from the latest GitHub release with SHA-256 verification from the release API. It does **not** touch GRUB, kernel arguments, SELinux, `/etc/fstab`, or an existing Waydroid image, and it never pipes a remote script into a shell.

**AMD + Mesa is the supported default.** NVIDIA is experimental upstream (driver 535+, `nvidia-drm.modeset=1`, `/dev/udmabuf`, one GPU, matching Vulkan ICD). If an NVIDIA GPU is detected, the section asks `Allow experimental NVIDIA support? [s/N]` before installing anything. Answering `s` or `y` acknowledges the experimental path; Enter or any other key declines it. Without a keyboard (cron, pipes, non-interactive SSH) the answer is automatically "no".

No driver or kernel setting is changed by that confirmation — it only acknowledges the experimental path. The risk notice also appears on the picker's review screen before you confirm the selection.

**Manual steps in AnvilDroid's GUI** (the CLI cannot create devices or keymaps): use a Plasma **Wayland** session; download an official **GAPPS** image; create a device; select AMD/Mesa graphics; install **libndk_translation** for ARM-only apps; set **Desktop windows** display mode; install COD Mobile from Google Play; then `F2` to edit a WASD + mouse-look FPS keymap and `F3` to toggle it. The controller **Guide-button overlay** needs Wayland with `layer-shell`: it works on KDE Plasma, Hyprland and Sway, but not on GNOME or X11.

**Device identity spoofing is available in AnvilDroid's GUI but is not enabled or automated here.** It changes the reported Android model, not a hardware-backed Play Integrity verdict. It is an explicit, non-default choice with account risk. Nothing in this setup should be described as an anti-cheat bypass, and **no ban guarantee is made**. Input mappers — AnvilDroid's FPS controls, [Phantom](https://github.com/oliviermugishak/phantom) and XtMapper — are a real account-risk signal. Phantom is an independent fallback mapper if AnvilDroid's mouse look is not usable; XtMapper plus `cage-xtmapper` is the reference tutorial route. Verify any APK you download against the digest published in its release.

Validate before relying on it: (1) COD passes the Activision splash and reaches the lobby, (2) mouse aim works well enough to aim, (3) no spoofing or root-hiding is needed just to launch. If the second gate fails, keep AnvilDroid for Waydroid/ARM and add Phantom. If the third fails, document the block instead of automating evasion.

To revert: `sudo systemctl disable --now waydroid-container.service && sudo dnf remove waydroid anvildroid-controller`. AnvilDroid device data under `~/.local/share/anvildroid` is left untouched.

### CLI-Anything (optional `cli-anything` section)

Installs [CLI-Anything](https://github.com/HKUDS/CLI-Anything) as a per-user tool:

```bash
uv tool install cli-anything-hub
cli-hub list                 # browse the registry
cli-hub search image         # search by keyword
cli-hub install gimp         # install a generated CLI
cli-hub launch gimp          # run it
```

`cli-hub` puts the CLI wrapper in `~/.local/bin`; the wrapped application still has to be
installed separately. When OpenCode is installed, the section also copies the upstream slash
commands and `HARNESS.md` into `~/.config/opencode/commands/` (falling back to `command/` on
older builds), adding `/cli-anything`,
`/cli-anything-refine`, `/cli-anything-test`, `/cli-anything-validate` and
`/cli-anything-list`. The commands are plain Markdown, so removing those files removes the
commands. Update the package with `uv tool upgrade cli-anything-hub`.

### Agent skills (optional `agent-skills` section)

Installs curated skills from [mattpocock/skills](https://github.com/mattpocock/skills), pinned to
`v1.3.2` (`d1478fcb140db0b93c0c8df17bcfd311844749d0`), into `~/.config/opencode/skills/` (or
`$XDG_CONFIG_HOME/opencode/skills`). Each installed skill is also symlinked into
`~/.agents/skills/` for **Codex CLI** and `~/.claude/skills/` for **Claude Code** (existing
user-owned entries are left untouched), so the same skill set serves all three agents. When `agent-skills` is marked in the picker, a profile step
lets you choose `core` (9), `extras` (15) or `full` (18); `core` is the default. Unattended runs
can pass `--agent-skills-profile core|extras|full` (see [ADVANCED.md](ADVANCED.md)). Profiles are
cumulative, so `extras` already contains `core` and `full` contains both:

| Profile | Skills |
|---|---|
| `core` (default, 9) | `grilling`, `grill-with-docs`, `domain-modeling`, `codebase-design`, `tdd`, `diagnosing-bugs`, `code-review`, `handoff`, `writing-for-agents` |
| `extras` (15) | `core` plus `pr`, `research`, `prototype`, `retro`, `improve-codebase-architecture`, `wait-what` |
| `full` (18) | `extras` plus `to-questionnaire`, `wizard`, `grill-me` |

Installing a higher profile keeps the lower-profile skills already on disk; running with a lower
profile later does not delete anything, because the section never removes a directory it did not
just create. Uninstall deliberately (the manifest lists what is installed).

OpenCode 2 lists a skill to the model through its `description` unless the upstream frontmatter
sets `disable-model-invocation: true`. Those user-invoked skills stay available but the agent
must not trigger them by itself. In this pin the classification is:

- **Model-invoked.** `core`: `grilling`, `domain-modeling`, `codebase-design`, `tdd`,
  `diagnosing-bugs`, `code-review`, `writing-for-agents`. `extras`: `pr`, `research`,
  `prototype`. `full` adds `wizard`.
- **User-invoked.** `core`: `grill-with-docs` and `handoff`. `extras`: `retro`,
  `improve-codebase-architecture`, `wait-what`. `full` adds `to-questionnaire` and `grill-me`.

The complete skill directories are copied, auxiliary files included, because the skills read
each other: `tdd` builds on `codebase-design`; `grill-with-docs` builds on `grilling` and
`domain-modeling`; `retro` uses `writing-for-agents`; `improve-codebase-architecture` needs
`codebase-design`, `grilling` and `domain-modeling`; `implement` uses `tdd`
and `code-review`; `grill-me` uses `grilling`; and the pipeline skills call
`/setup-matt-pocock-skills`. Every target is in a lower or equal profile, so a cumulative profile
never leaves a dangling reference. `pr` also ships its `CREDITS.md`, `prototype` its `LOGIC.md`
and `UI.md`, `improve-codebase-architecture` its `HTML-REPORT.md`, `setup-matt-pocock-skills`
its tracker/domain templates, and `wizard` its `template.sh`. The Codex-only `agents/` metadata
directories are dropped; the skills themselves follow the open Agent Skills layout read by
OpenCode, Codex CLI and Claude Code. An existing directory is never
overwritten, and a locally edited skill is reported and left alone — including when a later
profile is installed around it.

`~/.config/opencode/agent-skills/manifest.json` records the tag, the commit and a SHA-256 per
file for **every skill installed so far**, not only the ones selected on the last run; each
installed skill also carries a `.installed-from` record with its source path.

**Description tokens.** The cost is the skill descriptions OpenCode puts in front of the model,
not the skill bodies, which load only when a skill is used. Measured with
`tiktoken 0.14.0` over the pinned `description:` frontmatter (`o200k_base`, with
`cl100k_base` for a second estimate); the model-visible column excludes skills whose frontmatter
sets `disable-model-invocation: true`:

| Profile | Skills | Model-invoked | All descriptions (o200k) | Model-visible (o200k) | All descriptions (cl100k) | Model-visible (cl100k) |
|---|---|---|---|---|---|---|
| `core` | 9 | 7 | 339 | 299 | 344 | 303 |
| `extras` | 15 | 10 | 477 | 390 | 483 | 394 |
| `full` | 18 | 11 | 560 | 446 | 569 | 452 |
| `pipeline` | 13 | 7 | 465 | 299 | 471 | 303 |

For comparison, the whole pinned repository (38 skills, 15 model-invoked) measures 1138/637
tokens (o200k, all/model-visible). The `pipeline` profile adds no model-visible tokens because
all four of its pipeline skills are user-invoked.

**What is deliberately not included.** `ask-matt` is a router that points at the complete
upstream set, including `triage`, `teach` and `wayfinder`; shipping it without those would leave
broken references, so it is excluded from every profile. `triage`, `teach`, `wayfinder`, `misc`
and `in-progress` are never installed. `research` stays in `extras` because OpenCode 2 documents
subagents as always running in the background, which is exactly what it asks for.

**Update is manual and deliberate.** Change `POCOCK_SKILLS_VERSION` and `POCOCK_SKILLS_COMMIT`,
delete the affected skill directory, and re-run the section. Re-running with the same pin is a
no-op. To uninstall, remove the installed skill directories and
`~/.config/opencode/agent-skills/`; the manifest lists them.

#### Pipeline (optional `agent-pipeline` section)

`to-spec`, `to-tickets`, `implement` and `setup-matt-pocock-skills` form the `pipeline` profile,
which also installs `core` (13 skills total). Select it in the picker (or with
`--with agent-pipeline` for unattended runs); it is not part of the defaults. `/to-spec` turns the current conversation into a spec,
`/to-tickets` cuts it into tracer-bullet tickets with blocking edges, and `/implement` resolves
one ticket at a time. Run each frontier ticket in order, in the current checkout, and commit
there; there is no automatic spec-to-merge loop.

**Why `implement-spec` is not installed.** Upstream `implement-spec` requires every implementer
subagent to run in **its own worktree on its own branch**, then merge each one into an integration
branch. OpenCode 2 cannot place a child session in a separate worktree: `POST /api/session`
creates a child "at the parent's location" and its `location` field is "ignored when `parentID`
is set", while the `subagent` tool has no worktree input. Worktrees and session moves exist, and
moving a session moves its subagents, but that puts parent and children in the **same** worktree,
not one each. The supported model is therefore one workspace and sequential tickets; installing
`implement-spec` would ship instructions the runtime cannot follow.

This is why there is no capability probe or `AGENT_PIPELINE_ENABLED` gate any more: the old probe
looked for a `worktree` input on `POST /api/session`, which the API design rules out for child
sessions, so it could never have opened.

The free tier is not blocked by a missing OpenCode feature: background subagents, worktrees and
session moves are client capabilities. Free models are temporary, OpenCode-client-only and
subject to daily request caps, so a full spec → tickets → implement run is impractical without a
paid model or your own key.

**Why not Superpowers / Gentle-AI / ECC.** [Superpowers](https://github.com/obra/superpowers) is
a plugin that injects a mandatory workflow into every request (around 1,300–1,500 tokens per
request) and duplicates TDD/review with its own skills. `gentle-ai` is a framework with a second
set of TDD/debug/review skills and a different licence; ECC is a much larger bundle. This section
takes one curated set from one MIT source, so there is exactly one owner per capability. None of
the three is installed by any section.

### Agent guardrails (optional `agent-guardrails` section)

Writes rules for the three coding agents and a deny-list for OpenCode:

1. `~/.config/opencode/AGENTS.md` (or `$XDG_CONFIG_HOME/opencode/AGENTS.md`) for **OpenCode**,
   `~/.codex/AGENTS.md` for **Codex CLI** and `~/.claude/CLAUDE.md` for **Claude Code**, with
   the rules each agent should follow: work inline by default; size a task by understanding and risk, never by
   file count; delegate a writer only for real parallelism, a context backstop, or independent
   verification of a high-risk change; use one `git worktree` per parallel writer; pass a spec by
   path; and quote the repository's verification output before claiming success.
2. An **OpenCode deny-list** in `opencode.json` (or `opencode.jsonc`) for the `read` and `edit` tools
   (the rules files above apply to all three agents):
   `.env`, `.env.local`, `.env.production`, `.env.staging`, `.env.development`, `*.pem`,
   `id_rsa*`, `id_ed25519*`, `.ssh/*`, `.aws/*`, `.gnupg/*`, `.kube/config`,
   `.docker/config.json` and `.config/gh/*`. `.env.example`, `.env.sample` and `.env.template`
   stay readable. Each pattern is listed for the root, nested and `~/` forms; there are no broad
   `*secret*`/`*credentials*` rules and no `shell` denies, which would break legitimate commands.

The rules list the `agent-skills` names, split into model-invoked (the agent may trigger them)
and user-invoked (suggest only), with the extras/optional/pipeline groups marked “only if
installed”. If you install a different skill set, edit that list before relying on it; the
section does not detect which skills exist.

**This is not a security boundary.** It reduces accidental reads through the `read` and `edit`
tools. `bash` (`cat .env`), `grep` and `glob` bypass it, and a prompt-injected agent can choose
any of them. Real isolation means running the agent where it cannot see `~/.ssh` or `~/.aws` —
for example a container with explicit mounts. A default Distrobox shares `$HOME` with the host,
so it is **not** a boundary unless you give it its own home and mount only the work tree.

The section never edits an existing file. If any rules file already exists it leaves it alone and
writes the matching snippet (`AGENTS.snippet.md`, `codex.AGENTS.snippet.md` or
`claude.CLAUDE.snippet.md`). For configuration it follows this
matrix, using the fact that OpenCode 2 loads and unions both `opencode.json` and `opencode.jsonc`:

| State | Action |
|---|---|
| neither file | create `opencode.json` |
| only `opencode.jsonc`, no policies | create `opencode.json` |
| only `opencode.json`, valid, no policies | create `opencode.jsonc` |
| existing policies | no edit; write `agent-guardrails/opencode.policies.snippet.json` |
| `opencode.json` invalid | no edit; write the snippet and warn |
| both files exist | no edit; write the snippet and warn |

The generated file is validated with `python3 -m json.tool`; an invalid result is removed instead
of left behind. To uninstall, delete the `AGENTS.md` rules you want to drop and the
`agent-guardrails/` directory, and remove the `policies` block from the config file.

### Engram (optional `engram` section)

Installs [Engram](https://github.com/Gentleman-Programming/engram), a local memory store for coding
agents (Go + SQLite/FTS5, MCP over stdio). It is pinned to `v3.7.2`: the section downloads the
Linux tarball for the host architecture and verifies its SHA-256 against the digest published in
that release's `checksums.txt` before installing only `/usr/local/bin/engram`. It configures
**OpenCode 2 only**, as the real user: `engram setup opencode` installs
`~/.config/opencode/plugins/engram.ts`, registers the `engram` MCP server (with `--tools=agent`)
and adds the sub-agent statusline to `tui.json(c)`.

The `setup` marker in `~/.config/opencode/engram-setup/` records the installed version and plugin
hash; a re-run with unchanged values skips setup and only runs `engram doctor`. Without OpenCode 2
the section does nothing: no binary, no configuration.

Earlier versions also configured Claude Code and Codex CLI. Those integrations are no longer
managed: if their old markers exist, the section only warns and prints the exact manual removal
commands (`claude mcp remove engram --scope user`, `claude plugin uninstall engram@engram --scope
user`, `codex mcp remove engram`, and the matching plugin/marketplace removals).

**Privacy.** Engram stores prompts, decisions and code context in `~/.engram/engram.db`. It is
local and its cloud is off by default, but it is sensitive history. Under an NDA, review what it
keeps with `engram tui`, `engram search` and `engram stats`; delete the database to start over.

**Cost.** This is not a low-context add-on: an MCP server with a memory protocol plus a plugin sits
in every session. The exact token cost depends on the model and the tools it exposes, so this
project does not quote a made-up number. Measure it on a test machine by comparing an empty session
with and without the section (`opencode stats`), and treat the difference as part of the price.

**Update is manual.** Change `ENGRAM_VERSION` and both `ENGRAM_SHA256_*` constants, then re-run the
section; the marker makes it redo `setup` once. The setup records the absolute binary path, so if the binary moves run the matching `engram setup`
command again.

To uninstall: `sudo rm -f /usr/local/bin/engram`, delete
`~/.config/opencode/plugins/engram.ts`, remove the `mcp.engram` entry and the statusline plugin
from `tui.json(c)`, and delete `~/.config/opencode/engram-setup/` and `~/.engram/`.

### Context7 (optional `context7` section)

Registers [Context7](https://context7.com), Upstash's hosted MCP server for up-to-date library
documentation, for every detected coding agent. It uses the remote **Streamable HTTP** endpoint
`https://mcp.context7.com/mcp`: no npm package, `npx`, Node runtime or local daemon is installed.
The free tier works without an API key; a free key from
[context7.com/dashboard](https://context7.com/dashboard) only raises rate limits and can be added
later with that agent's own MCP command. The server exposes `resolve-library-id` and `query-docs`,
so asking an agent to “use context7” makes it fetch current API docs before writing code.

- **OpenCode 2:** `opencode mcp add --global --url https://mcp.context7.com/mcp context7` (writes
  `mcp.servers.context7` to the global `opencode.json(c)`). The section first reads the config and
  leaves an existing `context7` entry untouched; invalid JSONC, or both `opencode.json` and
  `opencode.jsonc` together, are left alone with the manual command shown.
- **Claude Code:** `claude mcp add --scope user --transport http context7 https://mcp.context7.com/mcp`.
  An existing `context7` entry is checked with `claude mcp get context7` and left untouched (with a
  replace command warned) if it points elsewhere.
- **Codex CLI:** writes `[mcp_servers.context7]` with `url = "https://mcp.context7.com/mcp"` directly
  to `~/.codex/config.toml` and validates the result with Python's `tomllib`, because
  `codex mcp add --url` probes OAuth and starts an interactive browser login for Context7. Existing
  `context7` entries are left untouched, as are invalid TOML or a config that cannot take the table
  (the exact manual block is shown in the warning).

Without any of OpenCode 2, Claude Code or Codex CLI the section does nothing.

**Privacy.** Context7 is a third-party hosted service: the library queries and code questions your
agent sends to `query-docs` go to `mcp.context7.com` (Upstash), not to a local process. Do not paste
private code into a Context7 query if that matters for your project. The section itself installs no
package and writes no secrets.

**Update is manual.** The URL is stable upstream; to update or switch to an API key, edit the
`context7` entry using the agent's MCP command or config file. To uninstall: `opencode mcp` has no
remove subcommand, so delete `mcp.servers.context7` from `~/.config/opencode/opencode.json(c)`;
run `claude mcp remove context7 --scope user`; remove `[mcp_servers.context7]` from
`~/.codex/config.toml` (or run `codex mcp remove context7`).

### VPNs (optional `tailscale` and `protonvpn` sections)

Both sections are **opt-in** and install clients only. Neither logs in, connects, changes firewall zones, or touches DNS by itself. The one exception is coexistence with the `privacy` section: if its strict DNS-over-TLS drop-in is already present, the `protonvpn` section installs the small NetworkManager hook described in [Encrypted DNS](#encrypted-dns-privacy-section), because Proton's internal resolver cannot speak DoT.

**`tailscale`** uses Fedora's own `tailscale` package — no vendor repo — and enables `tailscaled.service`. It sets your desktop user as the Tailscale operator so the GUI can manage the daemon without `sudo`, then installs the upstream-verified **Trayscale** Flatpak (`dev.deedles.Trayscale`, currently v0.22+) from Flathub and writes a per-user XDG autostart entry. The entry runs `flatpak run dev.deedles.Trayscale --hide-window`, so the full GTK4/libadwaita window stays out of the way at login while the tray icon is available; clicking the tray icon or the app-menu entry opens the window. Fedora 45's `trayscale` RPM (0.18.9) is not used because it bundles an older Tailscale client library and crashes on startup against current `tailscaled`; if it is installed, or if an older run enabled Tailscale's own systray, the section warns with the exact removal command instead of removing anything automatically. KDE Plasma supports the tray icon natively through StatusNotifierItem; on GNOME you need `gnome-shell-extension-appindicator`. Authentication is a browser flow: run `sudo tailscale up` yourself after installation. To revert: `sudo systemctl disable --now tailscaled.service && sudo dnf remove tailscale`, as your desktop user run `flatpak uninstall dev.deedles.Trayscale` and remove `~/.config/autostart/dev.deedles.Trayscale.desktop`, and disable the systray service first if it was enabled earlier.

**`protonvpn`** uses Proton's **official per-Fedora RPM repo**, not the community Flatpak. The section downloads `public_key.asc` over HTTPS, checks its full fingerprint against a per-release allowlist, and only then imports it and writes `/etc/yum.repos.d/protonvpn-stable.repo` with repo id `protonvpn-fedora-stable`, `baseurl=https://repo.protonvpn.com/fedora-$releasever-stable` and `skip_if_unavailable=1`. Supported fingerprints: Fedora 43 `7BB2808996C47DC9EECDA475F7EB64B08C03490D`, Fedora 44 `6929133BDE1CE1CFA9EDB286D84176F6844830D4`, Fedora 45 `D3AA11B3B1BFB96DF3CA26A2D59CE240EB3EE0B0`. An unsupported Fedora release stops before any change; silently accepting a rotated key is not allowed.

This is a **vendor repo**, so it adds upgrade surface. Before `dnf system-upgrade`, confirm Proton has published the target release tree, for example:

```bash
curl -fsSI "https://repo.protonvpn.com/fedora-$(( $(rpm -E %fedora) + 1 ))-stable/repodata/repomd.xml"
```

A 404 does not abort the upgrade because `skip_if_unavailable=1` is set, but the Proton app stays on its previous build until the repo catches up. The script's third-party repository summary also labels this repo explicitly. The GUI and CLI cannot run at the same time; sign in through the GUI. Stealth wraps traffic in an obfuscated TLS tunnel over TCP so it resembles HTTPS, which helps on networks that block VPNs; Smart Protocol cycles through protocols automatically. On Linux both require Proton Protocols, which is being rolled out in the official app. They are anti-censorship features, not stronger anonymity against Proton. The Flathub build is maintained by third parties and lacks Proton Protocols, split tunneling, and Proton's support. A `dnf` scriptlet error for `proton-vpn-daemon` right after a kernel update is non-fatal: every package is installed and split tunneling starts on the next boot, so the section reports success. To revert: `sudo dnf remove proton-vpn-gnome-desktop && sudo rm -f /etc/yum.repos.d/protonvpn-stable.repo`. The imported signing key remains in the RPM database.

### Snapshots and rollback (default `snapper` section)

This is the only thing in the script that undoes a bad update, so it is a default
section rather than an opt-in. It does four things:

1. Creates a snapper config for `/` (plus `/home` when that is its own Btrfs subvolume).
2. Enables `snapper-timeline.timer` **and** `snapper-cleanup.timer`. Fedora ships the
   first enabled and the second disabled, so snapshots accumulate with nothing pruning them.
3. Snapshots **every `dnf` transaction** through the dnf5 actions plugin
   (`/etc/dnf/libdnf5-plugins/actions.d/snapper.actions` plus two small hooks in
   `/usr/local/bin`). The dnf4 plugin `python3-dnf-plugin-snapper` is deliberately not
   used: it installs cleanly on Fedora 43+, dnf5 never loads it, and it produces zero
   snapshots while looking installed.
4. Adds a **snapshot submenu to GRUB** with `grub-btrfs` (COPR `kylegospo/grub-btrfs` —
   the package is not in Fedora's own repos) and unhides the boot menu, which Fedora
   hides after a successful boot.

The section then **verifies the hook**: it runs the pre/post pair once and requires a
linked snapshot to appear. A rollback plan that was never exercised is a guess.

**Recovery means booting a snapshot, not `snapper rollback`:**

- Choose the snapshot in the GRUB *snapshots* submenu, confirm it boots, then swap the
  `root` subvolume from inside that session.
- `snapper rollback` **does nothing on Fedora.** It cannot detect the boot layout
  (`root`/`home` subvolumes named on the kernel command line), and `--ambit classic`
  reports success while changing nothing after a reboot.
- **`/boot` is a separate ext4 partition**, so kernels and initramfs are *not* in the
  snapshot. A snapshot cannot undo a broken kernel — boot an older one instead (Fedora
  keeps three plus the rescue kernel by default, `installonly_limit=3`).
- `/var` sits inside `root` on a stock Workstation, so a root rollback also reverts
  journals, container images and VM disks.

These are rollback points on the same disk, not backups. Pair them with an off-machine
copy of `/home`.

Revert:

```bash
sudo rm -f /etc/dnf/libdnf5-plugins/actions.d/snapper.actions \
           /usr/local/bin/dnf-snapper-pre /usr/local/bin/dnf-snapper-post
sudo systemctl disable --now grub-btrfs-watch.path
sudo dnf copr remove kylegospo/grub-btrfs && sudo dnf -y remove grub-btrfs
```

### Encrypted DNS (`privacy` section)

The `privacy` section is **off by default**; select it in the picker. It enables
`systemd-resolved` and writes `/etc/systemd/resolved.conf.d/99-privacy.conf`, sending every
DNS query over **DNS-over-TLS (port 853)** to **Quad9** — malware/phishing/fraud blocking,
DNSSEC validation, no user IP logging (Swiss foundation). The unfiltered Cloudflare alternative
is described in [Advanced usage](ADVANCED.md).

`DNSOverTLS=yes` is strict — a resolver that cannot complete the TLS handshake is not
used — and `FallbackDNS=` is emptied so resolved never silently falls back to plaintext.
**If your network blocks port 853, DNS stops working**; remove the drop-in to revert.

A drop-in alone would not be enough. NetworkManager hands the DHCP resolvers to
`systemd-resolved` as **per-link** servers, and resolved queries those *in parallel* with
the global `DNS=` list, preferring the link for routed domains — so your router would still
receive plaintext queries. The section therefore also sets `ipv4.ignore-auto-dns` and
`ipv6.ignore-auto-dns` on every Ethernet and Wi-Fi profile, leaving the drop-in as the only
upstream. Profiles are re-applied in place (no link drop). A profile that carries its own
static `ipv4.dns` is reported but not rewritten — remove it if you want everything to go
through the drop-in.

**Proton VPN compatibility.** Proton VPN (both its WireGuard and OpenVPN backends) creates a
NetworkManager link named `proton0` and points it at its own internal resolver, `10.2.0.1`
and `2a07:b944::2:1`. That resolver does not speak DNS-over-TLS, so strict `DNSOverTLS=yes`
would make every lookup fail while the VPN is connected. The section therefore installs:

- `/etc/NetworkManager/conf.d/99-privacy-dns.conf`, which matches `interface-name:proton0` and
  sets `connection.dns-over-tls=1` (`opportunistic`) for that connection only. NetworkManager
  re-sends per-link DNS settings on every DNS update — including Proton's IPv6 killswitch link
  coming up a couple of seconds after `proton0` — so a one-shot `resolvectl` override gets
  reset to the strict global default. Keeping the exception in NetworkManager's own connection
  defaults makes it survive those updates.
- `/etc/NetworkManager/dispatcher.d/90-privacy-vpn-dns`, which applies the same
  `DNSOverTLS=opportunistic` override immediately on `proton0` up and detects a renamed link by
  its Proton resolver address.

Queries to the internal resolver still travel inside the encrypted VPN tunnel, so they are not
exposed to the network, while ordinary traffic keeps strict DoT to Quad9 or Cloudflare. Both
hooks also run immediately if Proton is already connected when the section is applied, and the
`protonvpn` section installs them when the privacy drop-in is already present. Proton's own
**Custom DNS** setting remains compatible: `opportunistic` keeps DoT when the chosen resolver
supports it.

Revert:

```bash
sudo rm -f /etc/systemd/resolved.conf.d/99-privacy.conf
sudo rm -f /etc/NetworkManager/dispatcher.d/90-privacy-vpn-dns
sudo rm -f /etc/NetworkManager/conf.d/99-privacy-dns.conf
sudo systemctl disable --now systemd-resolved
sudo ln -sfn ../run/NetworkManager/resolv.conf /etc/resolv.conf
# Restore the per-connection DNS values the script changed, then re-apply them:
bash /var/lib/fedora-postinstall/privacy-dns-revert.sh
sudo systemctl restart NetworkManager
# If the script backed up a regular resolv.conf, restore it instead of the symlink:
# sudo mv /etc/resolv.conf.pre-privacy /etc/resolv.conf
```

The script backs up a regular `/etc/resolv.conf` to `/etc/resolv.conf.pre-privacy` before
replacing it with the resolved stub symlink. It also generates
`/var/lib/fedora-postinstall/privacy-dns-revert.sh`, one `nmcli connection modify` line per
profile with the **exact** values that profile had before the run, so reverting does not
clobber a per-connection DNS setup you had configured by hand.

### Office suite: why ONLYOFFICE only

Fedora Workstation already ships **LibreOffice**, so a second suite has to earn its disk space.
ONLYOFFICE is the only extra suite offered here because it earns it on the one thing LibreOffice
cannot do cleanly: OOXML is its **native** format. `.docx`, `.xlsx` and `.pptx` files are read and
written directly instead of being converted to ODF on open and back out on save — the round-trip
where tracked changes, form fields and pivot-table layout get mangled in files that came from
Microsoft Office. Its ribbon UI is also the shortest retraining path off Office 365, and it is the
single all-in-one PDF app here: edit PDF text/images, annotate/draw, fill forms,
merge/split/compress/protect/redact and convert, all offline. That is why the script does not ship
a bundle of separate PDF utilities such as PDF Arranger, Xournal++ or OCRmyPDF; the lightweight
reader is the desktop's built-in viewer (Okular on KDE), and ONLYOFFICE covers the rest.

The section stays opt-in and warns when Fedora's LibreOffice is already installed so you can set
the default application per file type. A LibreOffice-derived second suite was considered and
dropped: next to the LibreOffice Fedora already ships, it would mostly duplicate it while adding
another set of file associations.

**It is installed from Flathub, not the vendor RPM repository, deliberately.** That repo is a
single channel with no per-Fedora chroots, so it keeps resolving after Fedora branches and then
stops the next `dnf system-upgrade` dead — exactly the failure the *third-party repositories*
summary at the end of the run exists to warn about. The Flathub build comes from the same upstream
and updates with everything else via `update-all`.

---

## Advanced usage

The picker above is the normal path. For unattended runs, scripted section selection, constants
like the DNS provider, and the complete flag reference, see [ADVANCED.md](ADVANCED.md).

Everything is **idempotent** — re-running only does what's still missing, and a failed step (one bad
repo, one missing package) is logged and skipped instead of aborting the whole run. Full log at
`/var/log/fedora-postinstall.log`.

---

## Runtime toggle: gaming scheduler

Installing `gametweaks` sets up `scx_lavd` (a latency-oriented `sched_ext` scheduler on Fedora's
stock kernel) **as a switch, not a default** — it helps games and hurts long compiles, so you flip
it per session:

```bash
scx-toggle on          # this session only (game session)
scx-toggle off         # back to the default scheduler (compile session)
scx-toggle boot-on     # persist across reboots
scx-toggle status      # show current state
```

Games launched with `gamemoderun %command%` flip it on/off **automatically** via GameMode hooks.

---

## Runtime toggle: battery charge cap

Installing `battery` caps charging at 80% and keeps it there across reboots, suspend/resume and
AC re-plugs:

```bash
sudo battery-limit 80      # stop charging at 80% (persisted)
sudo battery-limit full    # charge to 100% before travelling
battery-limit status       # current cap, interface in use, boot state
```

**Why a cap and not "fewer charges".** A charge cycle is not one plug-in — it is 100% of capacity
moved in total, however it accumulates. Two days of 80% → 30% is *one* cycle. So counting how often
you plug in optimises nothing. What actually kills the cell is time spent at a high state of charge,
and heat — which is why this matters more on a gaming laptop, where the pack sits next to a heatsink
dumping 100 W+. Shallow cycles help too: laboratory data puts 100% depth-of-discharge at roughly
300–500 cycles versus ~1200–1500 at 50%.

**How the detection works.** Lenovo (`ideapad_laptop`, `thinkpad_acpi`), ASUS (`asus-wmi`), Huawei,
System76 and Framework all register the same kernel attributes, so there is no per-vendor code —
only three interfaces, probed at runtime:

| Interface      | What the firmware exposes | Typical driver |
|----------------|---------------------------|----------------|
| `range`        | Start *and* stop thresholds, any value | `thinkpad_acpi` |
| `end`          | Stop threshold only | `asus-wmi`, many Legions |
| `conservation` | On/off; firmware picks ~55–60%, your number is ignored | `ideapad_acpi` |

Every write is read back and verified — some firmware accepts only fixed steps (often 60/80/100)
and rejects anything else with `EINVAL`, which otherwise looks exactly like success while the
battery keeps charging to 100%.

**Deliberately not TLP.** TLP is the usual forum answer for charge thresholds and it is the wrong
one on Fedora: it conflicts with `power-profiles-daemon`, which backs the GNOME/KDE power panels and
the `platform_profile` modes the `legion` section points at. A oneshot systemd unit sets the same
threshold without trading those away.

**Recalibrate now and then.** A permanently capped battery decalibrates its gauge — the percentage
readout drifts because it never observes a full charge. Every few months run `sudo battery-limit
full`, charge to 100%, then set the cap back.

> If GNOME's **Settings → Power → Battery charge limit** is also on, set the limit in one place
> only — both write the same sysfs attribute. Same for `asusctl -c` if `asusctl` is installed.

---

## Suspend and hibernate: screen and keyboard backlight

Some laptop firmware — ASUS TUF/ROG among them — resets the panel and the keyboard backlight to
their defaults on resume: the screen comes back at minimum and the keyboard light at 0 (off).
`systemd-backlight` only saves at shutdown, and the desktop power daemon does not put the screen
back on every resume, so the levels you had before sleeping are simply lost.

The installer drops `/usr/lib/systemd/system-sleep/50-backlight-restore`. Before any sleep state it
records the current value of every `/sys/class/backlight/*` device and every `*kbd_backlight*` LED
in `/run/fedora-postinstall/backlight`; after resume it writes those same values back. It covers
suspend, hibernate, hybrid-sleep and suspend-then-hibernate, skips machines with no backlight, and
never touches non-keyboard LEDs (caps lock, LAN, Wi-Fi).

Set the brightness you want **once after installing** and then suspend normally: the hook saves the
live value on the way down, so the first sleep after installation is the one that establishes it.
If a resume still comes back dark, check that the hook is present and executable:

```bash
ls -l /usr/lib/systemd/system-sleep/50-backlight-restore
```

---

### Dual-boot with Windows: ASUS keyboard backlight

The ASUS embedded controller (EC) stores the keyboard backlight and Aura effect. Both
`asusd`/`asusctl` on Linux and Armoury Crate on Windows write that same EC register, so the
last OS to boot wins. If the keyboard comes back dark in Windows after a Fedora session:

- **Disable Windows Fast Startup** (Control Panel → Power Options → "Choose what the power
  buttons do" → uncheck "Turn on fast startup"). Fast Startup hibernates the kernel and skips
  the EC re-initialization that Armoury Crate needs to re-apply its profile.
- **Force a cold boot when switching OSes**: shut down fully, unplug the charger, hold the
  power button for ~30 s to drain the EC, then boot the OS you want. This clears whatever the
  other OS left in the EC.
- **Boot order matters**: the last OS to start owns the EC until the next cold boot, so the
  keyboard reflects whichever OS ran most recently.

---

## After it finishes

If you have an NVIDIA GPU with the proprietary driver installed, the installer
runs the readiness check before it prints the final summary, and `update-all`
repeats it before Flatpak or firmware. You can also run it manually:

```bash
kernel=$(rpm -q --qf '%{VERSION}-%{RELEASE}.%{ARCH}\n' kernel-core | sort -V | tail -n1)
modinfo -k "$kernel" -F version nvidia    # must print a version number
```

- Check the **target kernel**, not just `modinfo -F version nvidia`: without
  `-k`, `modinfo` reports the module for the currently running kernel, which
  may be older than the one Fedora just installed.
- The version must belong to the branch your card needs. Driver **595** dropped
  Maxwell, Pascal and Volta (GTX 900 / 10-series, Quadro P), so those cards get
  the legacy `580xx` packages instead. The script picks the branch by GPU, but
  the check is worth doing: a module from the wrong branch builds and loads
  metadata fine, then leaves you on a black screen.
- With **Secure Boot** enabled, the updater also checks that the target module
  is signed and that its akmods key is enrolled. If that exact key is queued for
  enrollment, the next reboot opens **MOK Manager**: choose *Enroll MOK →
  Continue → Yes*, enter the password you set, then reboot. If the module is
  unsigned or the key is neither enrolled nor pending, **do not reboot**; fix
  the build/signing issue first.
- Then reboot: `systemctl reboot`

Update everything later with the installed helper:

```bash
update-all               # RPM + NVIDIA readiness + Flatpak + firmware
```

The phases are deliberate: an RPM transaction failure stops the run; an NVIDIA
readiness failure tells you not to reboot and stops before Flatpak/firmware;
Flatpak and firmware failures are reported and produce a non-zero exit status.
The helper does not roll back RPM changes automatically. The currently running
kernel remains active until reboot; if a reboot has already happened, choose the
previous kernel from GRUB. Re-running the post-install script refreshes the
managed `update-all` helper on existing installations.

Discord is deliberately different: its official RPM is a small bootstrapper, and
**Discord updates itself** from the user session, so `update-all` does not need a
special Discord step. `limusic`, `morrow` and `fastclient` are installed as
self-updating AppImages in the user's app folder, and Open Video Downloader
updates itself too.
limusic also publishes an RPM, but that package does not update itself and only
a community COPR provides a repository, so the AppImage is the better-maintained
channel; Morrow publishes no RPM or Flatpak for Linux.
`ytdlgui`, `alto`, `opencodesign`, AnvilDroid and Aurora come from local RPM files or AppImages
without a repository, so `dnf upgrade` cannot refresh them. `update-all` deliberately does
not refresh them either: install the latest release from each project's GitHub
releases page in the browser. `gamypad` is also installed from a latest-release AppImage and APK;
re-run the `gamypad` section to refresh both. `godot` uses Fedora's package, so it updates with `dnf`/`update-all`.
The ArtCraft Launcher installs from ArtCraft's official signed Flatpak remote, so `flatpak update`
(and therefore `update-all`) keeps the Launcher current; apps installed inside it are managed by
the Launcher. Morrow checks for updates when enabled in Settings
→ About, and the limusic AppImage updates itself in place; AnvilDroid checks them
in Settings → Updates. Aurora is explicitly opt-in and BETA; its latest-tag risk
is accepted by the user when installed.

The installer's release lookup uses GitHub's unauthenticated API by default. A
403/429 response reports the rate limit and asks you to retry in an hour instead
of failing with a generic download error. If you already have a GitHub personal
access token, you can pass it as `GITHUB_TOKEN`, for example
`sudo GITHUB_TOKEN=<token> ./fedora-postinstall.sh`. The token is sent only to
`api.github.com`, never to asset URLs.

---

## Companion: `CAELESTIA.md`

Caelestia is a separate desktop shell for Plasma 6 (Quickshell, Matugen colours, its own bar, dock,
launcher and wallpaper pipeline). It is **not** part of the post-install run: it has its own
installer, and `caelestia update` replaces the shell tree, so its patches have to be re-applied on
every update.

The `appearance` section above covers the KDE half (icons, Darkly, window buttons, Dolphin).
[CAELESTIA.md](CAELESTIA.md) documents the other half end to end: the installer, Matugen 4.2.0, the
shell config (`shell.json`) with the built-in launcher-at-OS-logo setting, the logo/dock-size,
keyboard-icon and brightness-button patches, the hover-free OSD setup, turning off the power bar
entry, the video-wallpaper fix, the Orca dock icon, and the restart/update workflow after
`caelestia update`.

---

## Requirements & notes

- **Fedora Workstation** (the script aborts on non-Fedora systems).
- **Package-based Fedora only.** On an ostree deployment (Silverblue, Kinoite, COSMIC Atomic,
  Bazzite) `/usr` is read-only and packages are layered with `rpm-ostree`, so the script refuses
  to run: `/etc/os-release` still says *fedora*, but every `dnf` transaction would fail while the
  steps that write `/etc`, sudoers and kernel args still land.
- **Desktop-aware.** GNOME gets Extension Manager, Tweaks and file-roller; KDE gets ark and
  filelight; COSMIC gets file-roller and baobab (`cosmic-settings` covers the rest). Everything
  else — codecs, drivers, gaming, dev, virt — is identical on all three.
- Run with `sudo`; user-level bits (Flatpak, nvm, rustup, FVM, javm, Android SDK, Kotlin, DeskDive, OpenCode) are installed for the invoking user, not root.
- Some pieces (NVIDIA kmod, `v4l2loopback` virtual camera) build against your kernel and become
  active **after the next reboot**.

## License

[MIT](LICENSE).
