# Caelestia on KDE Plasma 6 — a reproducible setup

This is the companion to the `appearance` section in `fedora-postinstall.sh`. That section covers
the KDE half of the desktop (icons, Darkly, window buttons, Dolphin). This file covers the
**Caelestia shell**: installation, Matugen, the shell configuration, the local patches, the
video-wallpaper fix, the Orca dock icon, and what to do after every update.

Caelestia is not installed by the post-install script. It has its own installer, writes outside
`~/.config` and replaces its shell tree on update, so it is documented separately on purpose.

Tested on **Fedora 45**, **Plasma 6.8.4 Wayland**, **Caelestia v2.7.6**, **Dolphin 26.08.3** and
**Matugen 4.2.0**. Paths below use `$HOME`; the one place that needs an absolute path (the systemd
drop-in) says so explicitly.

---

## Contents

1. [What you get](#1-what-you-get)
2. [Requirements](#2-requirements)
3. [Install Caelestia](#3-install-caelestia)
4. [Matugen 4.2.0 and the colour pipeline](#4-matugen-420-and-the-colour-pipeline)
5. [KDE integration: Darkly, square maximised corners, local plugin](#5-kde-integration-darkly-square-maximised-corners-local-plugin)
6. [Shell configuration (`shell.json`)](#6-shell-configuration-shelljson)
7. [Patch: launcher on the left](#7-patch-launcher-on-the-left)
8. [Patch: logo sized like the bar](#8-patch-logo-sized-like-the-bar)
9. [Patch: brightness button in the bar](#9-patch-brightness-button-in-the-bar)
10. [Fix: video wallpapers that change the palette but not the backdrop](#10-fix-video-wallpapers-that-change-the-palette-but-not-the-backdrop)
11. [Orca dock icon](#11-orca-dock-icon)
12. [Restart and update workflow](#12-restart-and-update-workflow)
13. [Verification checklist](#13-verification-checklist)
14. [Revert / uninstall](#14-revert--uninstall)
15. [Patch scripts (full source)](#15-patch-scripts-full-source)

---

## 1. What you get

| Piece | Result |
|-------|--------|
| **Caelestia shell** | Quickshell bar, dock, launcher, dashboard, sidebar, overview and wallpaper picker, replacing the stock Plasma panels |
| **Matugen 4.2.0** | Dynamic Material You palette from the wallpaper, written to KDE/Qt/GTK/Kvantum/Konsole and the shell |
| **Darkly** | Qt application style and KWin decoration used by the shell, with Material-minimal window buttons |
| **Icon theme** | Willow Light for KDE/Plasma/system icons; original vendor marks for third-party apps (Orca, Firefox, Steam, …), on the desktop and the login screen |
| **Square maximised/full-screen corners** | Floating windows keep the 8 px radius; a maximised or full-screen window loses the rounded corners on the edges it touches (a maximised window keeps the title bar) |
| **Left launcher** | `Meta` opens the launcher on the left edge; it fades/scales in place instead of sliding from the centre |
| **Bar-sized logo** | The Caelestia mark is sized off the bar thickness, the same visual weight as the workspace and dock glyphs |
| **Power entry off** | The power button is disabled in the bar but remains available in the Nexus widget library |
| **Keyboard layout switcher** | A keyboard glyph aligned with the other bottom-right status icons; click it or press `Win+Space` to switch between Spanish and English (US), Windows-style |
| **Brightness control** | A sun status icon next to the speaker opens a per-display brightness popout; `Fn+Up`/`Fn+Down` adjust brightness through Caelestia's brightness actions |
| **No hover OSD drawer** | The right-edge OSD drawer no longer opens on hover, leaving window scrollbars free; the bar button, bar scroll and hardware keys still work |
| **Video wallpapers** | Picking a video from Nexus changes both the palette and the real backdrop |
| **Orca dock icon** | The dock shows the Orca mark instead of the accessibility icon |

---

## 2. Requirements

- Fedora 45 with **KDE Plasma 6 on Wayland** and **Qt 6.9+**.
- A normal user with `sudo`. Caelestia's installer asks for the privileged steps itself.
- `git`, `curl`, `dnf`.
- The KDE appearance from the post-install script (recommended, not required for the shell itself):

  ```bash
  sudo ./fedora-postinstall.sh --with appearance
  ```

  Or run the script with no flags and tick **Appearance** under **Desktop & info** in the picker.
  On GNOME/COSMIC the section skips itself.

The shell reads `~/.config/caelestia/shell.json`. The shell tree lives in
`~/.config/quickshell/caelestia`. The CLI is `caelestia`; the colour/wallpaper helper is
`caelestia-color`, deployed to `~/.local/bin`.

---

## 3. Install Caelestia

Use the upstream installer. It handles the Fedora package groups, the shell build, the KDE deploy
step and the user services:

```bash
curl -fsSL https://raw.githubusercontent.com/caelestia-kde/caelestia/main/install.sh | sh
```

The script clones the checkout to `~/caelestia` and runs `scripts/setup.sh` from there. In the
installer TUI choose the **Install** path (not Update) and accept the package step. When it asks
about the KDE session, leave the defaults: it deploys the shell, applies the Darkly theme and writes
the user units.

From an existing checkout the equivalent is:

```bash
bash ~/caelestia/scripts/setup.sh
```

What the installer leaves behind:

| Path | Purpose |
|------|---------|
| `~/caelestia` | Source checkout; `src/bin/caelestia-color` is the source copy of the CLI |
| `~/.config/quickshell/caelestia` | Deployed shell tree (QML, assets, services) |
| `~/.local/lib/caelestia` | Runtime library: version file, Matugen templates, helper scripts |
| `~/.local/bin/caelestia` | CLI (v2.7.6 in this setup) |
| `~/.local/bin/caelestia-color` | Palette/wallpaper helper (also contains the `caelestia wallpaper` command) |
| `~/.config/caelestia/shell.json` | User settings; hot-reloads |
| `~/.config/environment.d/caelestia.conf` | `QML2_IMPORT_PATH`, `CAELESTIA_LIB_DIR`, `CAELESTIA_BIN_DIR` |
| `~/.config/systemd/user/caelestia-shell.service` | Runs `caelestia-autostart.sh` |

Start or restart the shell at any time:

```bash
systemctl --user restart caelestia-shell.service
# or, when the unit is not in use:
caelestia shell -d
```

Check the version and the IPC surface:

```bash
caelestia --version
caelestia shell -s
```

> **Do not** run the post-install `appearance` section as the same step as a live Caelestia install
> if you are testing window decorations; finish one, log out, then run the other. Both write
> `kwinrc`/`darklyrc`, and seeing which one won is easier with a clean session.

---

## 4. Matugen 4.2.0 and the colour pipeline

Caelestia needs **Matugen 4.2.0**. Fedora 45 ships 3.1.0, which is too old for the current templates,
so Caelestia's installer fetches the pinned 4.2.0 release into `~/.local/bin`:

```bash
~/.local/bin/matugen --version     # matugen 4.2.0
command -v matugen                 # /home/<you>/.local/bin/matugen
```

Make sure `~/.local/bin` comes before `/usr/bin` in the session `PATH`. The installer normally
handles this; if `command -v matugen` prints `/usr/bin/matugen`, fix the ordering in your shell rc
or log out and back in.

How a wallpaper becomes a palette:

1. The wallpaper is applied through Caelestia (`caelestia wallpaper -f <file>`), not through the
   stock KDE wallpaper dialog. The stock dialog does not drive the colour scheme.
2. `caelestia-color` writes `~/.local/state/caelestia/matugen/config.toml` and runs Matugen over the
   templates in `~/.local/lib/caelestia/matugen/templates/`.
3. The same run writes the KDE/Qt/GTK/Kvantum/Konsole outputs and the shell colours. The KDE
   palette appears as **Matugen Alt** in `kdeglobals [General] ColorScheme`.
4. `skwd-walld` owns the actual backdrop (images and videos); the palette is derived from it.

Useful commands:

```bash
caelestia scheme get                 # JSON: name, flavour, mode, variant, colours
caelestia scheme set -n dynamic      # re-derive from the current wallpaper
caelestia wallpaper -f ~/Pictures/Wallpapers/example.jpg
skwd-helm current                    # per-output current wallpaper (image or video)
```

The generated config is disposable: it is rewritten on every colour change. Do not hand-edit
`~/.local/state/caelestia/matugen/config.toml`; edit the templates in
`~/.local/lib/caelestia/matugen/templates/` if you need a different output.

The KDE-specific template used by the `skwd-wall-v2` path lives at
`~/.config/skwd-wall-v2/matugen/templates/kde-colors.colors`; it is what keeps Dolphin, Kvantum and
the rest of Qt on the same palette as the shell.

---

## 5. KDE integration: Darkly, square maximised corners, local plugin

Caelestia's deploy step (`scripts/04-deploy-kde.sh`) selects Darkly, then the `appearance` section of
`fedora-postinstall.sh` installs it (guarded COPR) and writes the look:

| File | Keys |
|------|------|
| `~/.config/kdeglobals` | `[KDE] widgetStyle=darkly`, `[Icons] Theme=willow-brand` (derived from Willow Light) |
| `~/.config/plasmarc` | `[Theme] name=darkly` |
| `~/.config/kwinrc` | `[org.kde.kdecoration2] library=org.kde.darkly`, `theme=@darkly`, `ButtonsOnRight=IAX`, `ButtonsOnLeft=` |
| `~/.config/darklyrc` | `[Common]`, `[Windeco]`, `[Style]` values below |
| `~/.config/dolphinrc` | `[PlacesPanel] IconSize=26`, `[DetailsMode] IconSize=22`, `PreviewSize=48`, `[MainWindow] MenuBar=Disabled` |

The complete Darkly block used here:

```ini
[Common]
CornerRadius=8
FloatingTitlebar=true
OutlineCloseButton=true
ShadowStrength=60

[Style]
DisableDolphinUrlNavigatorBackground=true
DolphinAltRowOpacity=100
DolphinSidebarOpacity=78
DolphinViewOpacity=92
NewDolphinSelectionStyle=true
OpaqueInactiveWindows=true
ToolBarOpacity=90

[Windeco]
ButtonSize=ButtonLarge
DrawBorderOnMaximizedWindows=false
DrawHighlight=true
MatchInactiveTitleBar=true
RoundedCorners=true
TitleAlignment=AlignCenter
```

### Icon theme: pack artwork for KDE, original marks for apps

The pack is **Willow Light** (`~/.local/share/icons/willow-icons-light`). Papirus Light is the
packaged fallback, used automatically when Willow is not installed. Both inherit
`Papirus-Light,breeze`, so they cover KDE/Plasma/system icons but not every third-party logo.

Papirus stays installed even when Willow is present: Willow only ships part of the artwork and
declares `Papirus-Light` as its parent, which fills the gaps the overlay does not carry (Kate, Ark
and other names Willow omits). It is a dependency of the look, never the active theme.

The section builds a small derived theme, `willow-brand`, that inherits the pack and adds the exact
icon names of application desktop entries — including pinned `NoDisplay` entries such as Orca —
copied from the hicolor roots (`/usr/share/icons/hicolor`, the user's icon directory and the Flatpak
exports). The original artwork wins even when the pack ships its own restyled version of that name,
so Firefox, Discord, Steam or LibreOffice keep their vendor mark. KDE/Plasma/system names
(`org.kde.*`, `system-*`, `preferences-*`, `utilities-*`, …) and icons owned by system packages are
never added: Dolphin, Kate, Ark and System Settings keep the pack's style.

Why an exact entry matters: KIconLoader fuzzy-matches before falling back to `hicolor`. With the
pack alone, `orca-ide` is stripped to `orca` inside Papirus Light and the Orca IDE tile shows the
GNOME screen-reader icon. An exact `orca-ide` file in the active theme ends the search there.

Both themes are installed system-wide because the greeter runs as the unprivileged `plasmalogin`
user and a pack under a `0700` home is unreadable to it:

```bash
ls /usr/share/icons/willow-icons-light/index.theme   # base pack
ls /usr/share/icons/willow-brand/index.theme         # derived theme
sed -n '1,8p' /usr/share/icons/willow-brand/index.theme   # Inherits + Directories

# The same theme key the Plasma Login KCM writes when synchronising settings:
kreadconfig6 --file /var/lib/plasmalogin/.config/kdeglobals --group Icons --key Theme
```

Check the resolution from the user's session (the login screen uses the same key from its own
`kdeglobals`):

```bash
QT_QPA_PLATFORM=offscreen kiconfinder6 orca-ide    # willow-brand/…/orca-ide.png
QT_QPA_PLATFORM=offscreen kiconfinder6 firefox     # willow-brand/…/firefox.png
QT_QPA_PLATFORM=offscreen kiconfinder6 system-shutdown  # willow-icons-light/…/system-shutdown.svg
QT_QPA_PLATFORM=offscreen kiconfinder6 kate        # pack's kate icon
```

The section is idempotent: it refreshes the system copy when the user's pack is newer and rebuilds
`willow-brand` from the current desktop entries on every run. A non-root run writes to
`~/.local/share/icons` instead and skips the greeter key. A root run keeps the authoritative copy in
`/usr/share/icons`.

### Square when maximised or full-screen, rounded when floating

`RoundedCorners=true` keeps the 8 px radius on floating windows. With
`DrawBorderOnMaximizedWindows=false`, Darkly treats the screen edges as borderless; on KWin 6.6+
(KDecoration 6.6 border-radius API) it then reports a zero radius for the edges a maximised window
touches. A fully maximised window is square, and the title bar is still drawn. A full-screen window
has no decoration, so it is square as well. No separate "maximized corner" switch is involved.

Verify with a maximised Dolphin: the four screen corners should be square and the title bar text
should still be there. If the corners stay rounded, the packaged Darkly is older than the KWin
border-radius API; use the local build below.

### Optional: a newer Darkly in the user plugin path

The Fedora package (0.5.49 here) is normally enough. This setup also runs a current Darkly build from
`~/.local`, which is what lets the decoration be updated without waiting for the COPR; it is only
required when the packaged build leaves maximised corners rounded. In that case build current Darkly
into `~/.local` and force KWin to load it. This is the same approach Caelestia's deploy script
recognises when it looks for a user-local decoration plugin.

```bash
sudo dnf install cmake gcc-c++ extra-cmake-modules \
    qt6-qtbase-devel kf6-kconfig-devel kf6-kcoreaddons-devel \
    kf6-kguiaddons-devel kf6-kwindowsystem-devel kf6-ki18n-devel \
    kdecoration-devel

git clone https://github.com/Bali10050/Darkly.git ~/darkly-src
cmake -S ~/darkly-src -B ~/darkly-src/build \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX="$HOME/.local"
cmake --build ~/darkly-src/build -j"$(nproc)"
cmake --install ~/darkly-src/build
```

The plugin normally lands in one of:

```
~/.local/lib64/qt6/plugins/org.kde.kdecoration3/org.kde.darkly.so
~/.local/lib/qt6/plugins/org.kde.kdecoration3/org.kde.darkly.so
```

Use the directory that actually exists in the next two files.

**KWin shim** — `~/.local/bin/kwin_wayland` (executable):

```sh
#!/bin/sh
# Load the locally patched Darkly decoration plugin, which draws square
# corners for maximized windows while keeping the title bar.
if [ -d "$HOME/.local/lib64/qt6/plugins/org.kde.kdecoration3" ]; then
    QT_PLUGIN_PATH="$HOME/.local/lib64/qt6/plugins${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
    export QT_PLUGIN_PATH
fi
exec /usr/bin/kwin_wayland "$@"
```

```bash
chmod +x ~/.local/bin/kwin_wayland
```

**systemd drop-in** — `~/.config/systemd/user/plasma-kwin_wayland.service.d/90-darkly-user-plugin.conf`:

```ini
[Service]
Environment=QT_PLUGIN_PATH=/home/REPLACE_ME/.local/lib64/qt6/plugins
```

Replace `/home/REPLACE_ME` with your real home directory. systemd's `Environment=` does not expand
`$HOME` here, so an absolute path is required. Then:

```bash
systemctl --user daemon-reload
```

Log out and back in; do not restart KWin mid-session on Wayland unless you intend to close every
window.

> **Note:** `border.rounding=0` and `border.thickness=0` in `shell.json` are Caelestia's own screen
> edge border, not the KDE window decoration. The 8 px window radius and the maximised-corner rule
> come from Darkly.

---

## 6. Shell configuration (`shell.json`)

The file is `~/.config/caelestia/shell.json`. It is JSON, not a KConfig file: never point
`kwriteconfig6` at it. Most changes are easier in **Nexus** (`Meta`, then the settings icon); the
snippets here are for a reproducible setup or for scripting.

The relevant keys are:

```json
{
  "background": {
    "disableQuickshellDesktop": false,
    "videoWallpaperPaused": false,
    "wallpaperEnabled": false
  },
  "bar": {
    "dock": {
      "iconSize": 40,
      "pinnedApps": [
        "com.brave.Browser",
        "org.kde.dolphin",
        "steam",
        "com.rtosta.zapzap",
        "discord",
        "Morrow"
      ]
    },
    "entries": [
      { "enabled": true,  "id": "logo",            "zone": "left"   },
      { "enabled": true,  "id": "workspaces",      "zone": "left"   },
      { "enabled": true,  "id": "greeter",         "zone": "left"   },
      { "enabled": true,  "id": "dock",            "zone": "middle" },
      { "enabled": true,  "id": "tray",            "zone": "right"  },
      { "enabled": true,  "id": "updateIndicator", "zone": "right"  },
      { "enabled": true,  "id": "clock",           "zone": "right"  },
      { "enabled": true,  "id": "statusIcons",     "zone": "right"  },
      { "enabled": false, "id": "power",           "zone": "right"  }
    ],
    "statusIcons": [
      { "enabled": true, "id": "lockStatus" },
      { "enabled": true, "id": "privacy" },
      { "enabled": true, "id": "kbLayout" },
      { "enabled": true, "id": "network" },
      { "enabled": true, "id": "brightness" },
      { "enabled": true, "id": "audio" },
      { "enabled": true, "id": "battery" },
      { "enabled": true, "id": "nightlight" },
      { "enabled": true, "id": "notifications" }
    ],
    "islands": false,
    "popouts": { "greeter": false },
    "position": "bottom",
    "showOnHover": true
  },
  "border": {
    "rounding": 0,
    "thickness": 0
  },
  "dockPanel": { "enabled": false, "position": "bottom" },
  "general": { "logo": "caelestia" },
  "launcher": {
    "favouriteApps": ["firefox"],
    "showOnHover": false
  },
  "osd": { "showOnHover": false },
  "sidebar": { "pinned": false }
}
```

What each bit does:

- **`bar.position: "bottom"`** — bar at the bottom; the dock is an entry in the middle zone.
- **`bar.dock.iconSize: 40`** — dock icons are slightly larger than the stock size, so the bottom
  row reads at a glance. Pinned apps are the entries in `pinnedApps`; pin more from the dock's
  context menu.
- **`bar.entries`** — order is left-to-right. `logo` is the bottom-left start button, `greeter` is
  the greeting island, `workspaces` the workspace pills.
- **`id: "power"`** — the entry stays in the list with `enabled: false`. Removing it from the list
  also removes it from the bar, but keeping the disabled entry is what leaves the widget available in
  the **Nexus → Panels** widget library, ready to re-enable without rebuilding the list.
- **`bar.statusIcons` → `id: "kbLayout"`** — the keyboard layout switcher. A keyboard glyph sits in
  the bottom-right status icons; a left click opens the **Keyboard Layouts** popout with Spanish and
  English (US) to choose from, and the active layout is marked there. Without this row the bar gives
  no way in: the separate `kbLayoutIndicator` entry is only a readout (right click opens
  *Elements & Modules*), not the switcher. The popout only offers a choice when KDE knows more than
  one layout (`kxkbrc` `LayoutList=es,us`). The glyph alignment needs the patch below.
- **`bar.statusIcons` → `id: "brightness"`** — the dedicated brightness button next to the speaker
  icon. The glyph follows the current level and a left click opens the brightness popout with a
  slider (and wheel support) for every brightness-capable display. It needs the brightness patch in
  [§9](#9-patch-brightness-button-in-the-bar); without it the entry has no glyph or popout.
- **`osd.showOnHover: false`** — stops the right-edge OSD drawer from opening when the pointer reaches
  the screen edge, so scrollbars along the right side stay usable. Hardware-key feedback and volume
  or brightness changes still work; set `osd.enabled: false` as well if you want no OSD overlay at
  all.
- **`general.logo`** — `"caelestia"` draws the Caelestia mark. A distro icon name (for example
  `"fedora"`) or an absolute path draws that instead; for a custom/distro logo, Nexus → Launcher
  exposes **Logo size (%)** (`customLogoSize`, 50–200). The size patch below applies to the
  Caelestia mark; distro/custom logos keep the font-sized box unless you change that percentage.
- **`bar.islands: false`** — one continuous bar instead of separated islands. Set `true` for the
  floating-island look; the launcher-left patch below uses the same 28 px spacing either way.
- **`bar.popouts.greeter: false`** — the greeting opens on hover, not as a stuck popout.
- **`background.wallpaperEnabled: false`** — leave it false when `skwd-walld` owns the wallpaper.
  `true` adds the Quickshell wallpaper layer on top; that layer covers the skwd backdrop (including
  videos) and hides desktop widgets behind it.
- **`background.disableQuickshellDesktop: false`** — keep the Quickshell desktop/context menu.
- **`border.rounding: 0`, `border.thickness: 0`** — no coloured outline around the screen edges.
- **`sidebar.pinned: false`** — the notification sidebar opens on demand.
- **`launcher.showOnHover: false`** — `Meta`/click opens the launcher; it does not pop out from the
  screen edge on hover.

### Keyboard layout switcher (ES / EN)

If there is no way to move between Spanish and English in the bottom bar, check both halves:

```bash
# 1. The switcher row must be enabled (shell.json hot-reloads on save).
python3 -c 'import json,pathlib; c=json.loads((pathlib.Path.home()/".config/caelestia/shell.json").read_text()); print([i for i in c["bar"]["statusIcons"] if i["id"] == "kbLayout"])'

# 2. KDE must know both layouts; with only one, the popout has nothing to switch to.
grep '^LayoutList=' ~/.config/kxkbrc                                  # LayoutList=es,us
qdbus6 --literal org.kde.keyboard /Layouts org.kde.KeyboardLayouts.getLayoutsList
```

Left-click the keyboard icon on the right of the bottom bar: the popout lists **ES - Spanish** and
**EN - English (US)**, with the active layout marked at the bottom. `Win+Space` (the rebound KDE
*Switch to Next Keyboard Layout*) cycles layouts like Windows; `Meta+Alt+K` still works too. The
separate `kbLayoutIndicator` bar entry is only
a readout of the current code — its right click opens **Elements & Modules**, not the layout list.

### Patch: keyboard-layout icon alignment

**Problem.** Upstream draws this one status icon as a mono text item (`es`/`us`) while every other
status icon is a `MaterialIcon` glyph. Text and icon fonts have different line metrics, so the code
sits lower than its neighbours and takes a narrower slot.

**File.** `~/.config/quickshell/caelestia/modules/bar/components/StatusIcon.qml`

**Patch.** Replace the `kblayoutComp` `StyledText` with the `keyboard` glyph `BarIconMeta` already
declares for `kbLayout`, using the same `fontScale` and colour as the other status icons. The click
still opens the layout popout; the full script is in [§15](#15-patch-scripts-full-source).

```bash
python3 ~/.local/share/caelestia-patches/apply-kb-layout-icon.py
systemctl --user restart caelestia-shell.service
```

Verify the marker landed:

```bash
grep -n 'Keyboard-layout alignment' \
  ~/.config/quickshell/caelestia/modules/bar/components/StatusIcon.qml
```

Idempotent: a second run prints `already patched`. Re-run it after `caelestia update`, which
replaces the shell tree.

### Win+Space cycles the keyboard layout

Plasma already has a *Switch to Next Keyboard Layout* action; it is bound to `Meta+Alt+K` by default.
Rebind it to `Meta+Space` so it behaves like Windows. Caelestia must first release that chord: set
`"launcher": "Meta"` in `~/.config/caelestia/keybinds.json` (its default is `Meta+Space; Meta`) and
let the shell hot-reload.

```bash
# Live grab: Qt key 268435488 = Meta+Space (268435504 is Meta+0, workspace 10).
gdbus call --session \
  --dest org.kde.kglobalaccel --object-path /kglobalaccel \
  --method org.kde.KGlobalAccel.setForeignShortcut \
  "['KDE Keyboard Layout Switcher', 'Switch to Next Keyboard Layout', 'default', 'Default Context']" \
  "[int32 268435488]"

# Persist it for the next login.
kwriteconfig6 --file kglobalshortcutsrc \
  --group 'KDE Keyboard Layout Switcher' \
  --key 'Switch to Next Keyboard Layout' \
  'Meta+Space,Meta+Alt+K,Switch to Next Keyboard Layout' --notify
```

`Meta+Alt+K` keeps working too. Check that only the layout action owns `Meta+Space` and that the
launcher still owns `Meta`:

```bash
gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
  --method org.kde.KGlobalAccel.getGlobalShortcutsByKey "int32 268435488"
grep -n 'caelestia-shortcut-launcher' ~/.config/kglobalshortcutsrc
```

### Custom keybinds (`keybinds.json`)

`~/.config/caelestia/keybinds.json` overrides the shell shortcuts and hot-reloads with the rest of
the config. Deliberate values here: the launcher is `Meta` alone (so `Meta+Space` can switch keyboard
layouts), the screenshot key uses **Print Screen** alone instead of the default combination while
keeping the Caelestia screenshot overlay, and the laptop brightness keys (`Fn+Up`/`Fn+Down`, which
emit `Monitor Brightness Up`/`Monitor Brightness Down`) drive Caelestia's brightness actions.

```json
{
  "brightnessDown": "Monitor Brightness Down",
  "brightnessUp": "Monitor Brightness Up",
  "launcher": "Meta",
  "screenshot": "Meta+Shift+S; Print"
}
```

The launcher is deliberately `Meta` alone: `Meta+Space` belongs to Plasma's keyboard-layout switcher
(Windows-style cycling), so Caelestia must not grab it. `Meta+0` still goes to workspace 10. The
brightness actions (`brightnessUp`/`brightnessDown` in `services/Brightness.qml`) are unbound by
default; binding them makes Caelestia take those two keys from `org_kde_powerdevil` while the shell
runs (recorded in `stolen-shortcuts.json` and restored on exit), so they use the same brightness
service as the bar button and keep working with the OSD when it is enabled. If you prefer
PowerDevil to keep them, remove those two lines; the keys still work through PowerDevil. Verify:

```bash
python3 -c 'import json,pathlib; k=json.loads((pathlib.Path.home()/".config/caelestia/keybinds.json").read_text()); print(k.get("brightnessUp"), k.get("brightnessDown"))'
grep 'caelestia-shortcut-brightness' ~/.config/kglobalshortcutsrc
```

The file also carries the rest of the personal shortcut map (clipboard, overview, session, workspace
switching, etc.). Edit it through **Nexus → Shortcuts** or by hand; keep it valid JSON.

### Apply the values from a script

`shell.json` hot-reloads on save. This snippet is idempotent: it merges the keys and leaves
everything else (calendar URL, weather location, extra entries) alone.

```bash
python3 - <<'PY'
import json
from pathlib import Path

path = Path.home() / ".config/caelestia/shell.json"
cfg = json.loads(path.read_text())

bg = cfg.setdefault("background", {})
bg["disableQuickshellDesktop"] = False
bg["videoWallpaperPaused"] = False
bg["wallpaperEnabled"] = False

bar = cfg.setdefault("bar", {})
bar["position"] = "bottom"
bar["islands"] = False
bar["showOnHover"] = True
bar.setdefault("dock", {})["iconSize"] = 40
bar.setdefault("popouts", {})["greeter"] = False

for entry in bar.setdefault("entries", []):
    if entry.get("id") == "power":
        entry["enabled"] = False

icons = bar.setdefault("statusIcons", [])
for icon in icons:
    if icon.get("id") == "kbLayout":
        icon["enabled"] = True
        break
else:
    icons.append({"id": "kbLayout", "enabled": True})

if not any(icon.get("id") == "brightness" for icon in icons):
    audio = next((i for i, icon in enumerate(icons) if icon.get("id") == "audio"), len(icons))
    icons.insert(audio, {"id": "brightness", "enabled": True})

cfg.setdefault("border", {})["rounding"] = 0
cfg.setdefault("border", {})["thickness"] = 0
cfg.setdefault("general", {})["logo"] = "caelestia"
cfg.setdefault("osd", {})["showOnHover"] = False
cfg.setdefault("sidebar", {})["pinned"] = False

path.write_text(json.dumps(cfg, indent=4) + "\n")
print(f"updated {path}")
PY
```

To start over with the shipped defaults, move the file aside and restart the shell; Caelestia
recreates it on the next start:

```bash
mv ~/.config/caelestia/shell.json ~/.config/caelestia/shell.json.bak
systemctl --user restart caelestia-shell.service
```

---

## 7. Patch: launcher on the left

**Problem.** The launcher is a card anchored to the bottom centre. While it opens it morphs out of
the bottom dock/bar, so it appears to fly in from the centre of the screen. Anchoring it to the left
for the whole transition makes it fade and scale in place on the left edge.

**File.** `~/.config/quickshell/caelestia/modules/launcher/Wrapper.qml`

**Patch.** Add a `leftAlignMargin`/`restingCenterOffset` pair after the `lampScaleX` line and replace
the animated `horizontalCenterOffset` binding with the resting offset. The full script is in
[§15](#15-patch-scripts-full-source); the installed copy is
`~/.local/share/caelestia-patches/apply-launcher-left.py`.

```bash
python3 ~/.local/share/caelestia-patches/apply-launcher-left.py
systemctl --user restart caelestia-shell.service
```

Verify the marker landed:

```bash
grep -n 'restingCenterOffset' \
  ~/.config/quickshell/caelestia/modules/launcher/Wrapper.qml
```

The patch is idempotent: a second run prints `already patched`. Re-run it after `caelestia update`,
which replaces the shell tree.

The margin is `Tokens.spacing.extraLarge` (28 px), the same spacing the bar islands use on top of
the panel margin. If you change the bar's panel margin, adjust `leftAlignMargin` to match.

---

## 8. Patch: logo sized like the bar

**Problem.** `OsIcon.qml` sizes every logo from a font metric: `1.2` body-large points for a
distro/custom icon and `1.6` for the Caelestia mark. The Caelestia mark is not square —
`Logo.qml` draws it at `128 × 90.4` — so a 26 px box leaves the visible swoosh only about 18 px tall,
next to ~24 px icon glyphs and a 32 px active workspace. It reads as a small sticker in the corner
of the bar.

**File.** `~/.config/quickshell/caelestia/modules/bar/components/OsIcon.qml`

**Patch.** Size the mark off the bar thickness (`bar.thickness × 0.9`, the same basis the greeter and
workspaces use), give the layout the same box so spacing stays even, and keep the old font-sized
behaviour for distro/custom logos.

```bash
python3 ~/.local/share/caelestia-patches/apply-logo-size.py
# or resize the already-patched mark, e.g. 0.8 or 1.0:
python3 ~/.local/share/caelestia-patches/apply-logo-size.py 0.8
systemctl --user restart caelestia-shell.service
```

Verify:

```bash
grep -n 'Caelestia-mark size' \
  ~/.config/quickshell/caelestia/modules/bar/components/OsIcon.qml
```

On the default 40 px bar, `0.9` gives a 36 px box and a ~25 px mark — the same visual weight as the
other glyphs. The patch only touches `SysInfo.isDefaultLogo` (the Caelestia mark); a distro or
custom logo stays font-sized, and its size is the **Logo size (%)** control in Nexus.

Idempotent; re-run after `caelestia update`.

---

## 9. Patch: brightness button in the bar

**Problem.** Caelestia's only brightness control is the `default` OSD edge drawer on the right edge,
which also opens when the pointer reaches that edge. The drawer gets in the way of window scrollbars,
and the bar has a speaker status icon for volume but no brightness equivalent. Setting
`osd.showOnHover: false` in `shell.json` stops the hover drawer; the brightness control itself still
needs a home in the bar.

**Files.**

- `~/.config/quickshell/caelestia/services/BarIconMeta.qml`
- `~/.config/quickshell/caelestia/modules/bar/BarWidgets.qml`
- `~/.config/quickshell/caelestia/modules/bar/components/StatusIcon.qml`
- `~/.config/quickshell/caelestia/modules/bar/popouts/Content.qml`
- new: `~/.config/quickshell/caelestia/modules/bar/popouts/Brightness.qml`

**Patch.** Adds a `brightness` status icon whose sun glyph follows the current level, and a
`brightness` popout registered next to `audio`. The popout has one card per brightness-capable
display with a slider and mouse-wheel support; its width is explicit so the cards cannot overflow
the popout background. Enable the icon in `shell.json` (`statusIcons` row before `audio`) and turn
off the hover drawer with `osd.showOnHover: false`, as in the config snippet above. The full script
is in [§15](#15-patch-scripts-full-source); the installed copy is
`~/.local/share/caelestia-patches/apply-brightness-control.py`.

```bash
python3 ~/.local/share/caelestia-patches/apply-brightness-control.py
systemctl --user restart caelestia-shell.service
```

Verify the markers landed:

```bash
grep -n 'Brightness button' \
  ~/.config/quickshell/caelestia/modules/bar/components/StatusIcon.qml \
  ~/.config/quickshell/caelestia/modules/bar/popouts/Brightness.qml
```

Click the sun icon next to the speaker: the brightness popout opens with the slider (wheel over it
also steps brightness). `Fn+Up`/`Fn+Down` work through the `keybinds.json` entries above. The patch
is idempotent; re-run it after `caelestia update`.

---

## 10. Fix: video wallpapers that change the palette but not the backdrop

**Symptom.** Picking a video in Nexus changes the colours (the palette is regenerated from the first
frame) but the real wallpaper never changes. Picking the same video from the skwd widget works.

**Cause.** `caelestia-color wallpaper` skips the final `skwd-helm apply` when it believes it was
called back by `skwd-walld` (the post-processing hook), to avoid an infinite loop. That check also
returned true whenever an apply path (`-a`/`--apply-path`) was passed, which is exactly what Nexus'
wallpaper picker does for videos:

```bash
caelestia wallpaper -f <first-frame.png> --apply-path <video.mp4>
```

The palette was regenerated from the frame while the real backdrop was skipped. The skwd widget path
set `SKWD_WALLD=1` instead, which is why it worked.

**Fix.** Drop the apply-path shortcut. The ancestor-process scan and `SKWD_WALLD` already detect the
re-entrant call; `--apply-path` is only a hint about which file is the wallpaper and says nothing
about who invoked the command.

**Targets.** The script patches both copies:

- `~/.local/bin/caelestia-color` (deployed CLI)
- `~/caelestia/src/bin/caelestia-color` (source checkout, so a later deploy keeps the fix)

```bash
python3 ~/.local/share/caelestia-patches/apply-cli-apply-path.py
systemctl --user restart caelestia-shell.service
```

Verify the marker:

```bash
grep -n 'An apply path' ~/.local/bin/caelestia-color
```

Then pick a video in Nexus → Appearance → Wallpaper and confirm:

```bash
skwd-helm current          # must show the .mp4 path, not the old image
caelestia scheme get       # colours must change with the video
```

The patch is idempotent; `caelestia update` redeploys `src/bin` and overwrites
`~/.local/bin/caelestia-color`, so **re-run it after every update**.

---

## 11. Orca dock icon

The Orca IDE tile can show the GNOME accessibility icon even though the application ships its own
mark. This is not a missing icon: KIconLoader fuzzy-matches `orca-ide` down to `orca` and finds the
screen-reader icon in the pack before it ever falls back to `hicolor`. The derived `willow-brand`
theme (section 5) fixes it by providing the exact `orca-ide` name, which ends the search.

Keep the desktop entry as well: it pins the tile and groups the running window. Create or fix the
entry in the user application directory:

`~/.local/share/applications/orca.desktop`

```ini
[Desktop Entry]
Type=Application
Name=Orca IDE
GenericName=IDE
Comment=Next-gen IDE for parallel agentic development
Exec=/opt/Orca/orca-ide %U
Icon=orca-ide
Terminal=false
StartupWMClass=orca
Keywords=IDE;agent;agents;AI;coding;terminal;git;worktree;
MimeType=text/markdown;text/csv;text/tab-separated-values;x-scheme-handler/orca;
Categories=Development;IDE;
NoDisplay=true
```

Why these fields:

- `Icon=orca-ide` is the name Orca ships. `willow-brand` now carries that exact name, so the
  accessibility fallback cannot win.
- `StartupWMClass=orca` groups the running window under the same entry as the launcher.
- `NoDisplay=true` keeps it out of the application grid; it is still pinnable from the dock.
- `Exec` must match the installed path. Verify with `command -v orca-ide` or
  `ls /opt/Orca/orca-ide`.

Confirm the name resolves to the brand artwork, then refresh the desktop database and restart the
shell so the dock reloads the icon:

```bash
QT_QPA_PLATFORM=offscreen kiconfinder6 orca-ide   # must be willow-brand/…/orca-ide.png
update-desktop-database ~/.local/share/applications
systemctl --user restart caelestia-shell.service
```

If the dock still shows the old icon, remove the pinned tile and pin it again from the launcher.

---

## 12. Restart and update workflow

### After a QML/config change

- `shell.json` **hot-reloads**. No restart is needed after editing it.
- QML patches (launcher, logo, `OsIcon.qml`, `Wrapper.qml`, any file under
  `~/.config/quickshell/caelestia`) need the shell restarted:

  ```bash
  systemctl --user restart caelestia-shell.service
  ```

- Darkly/KWin keys need the application restarted (Dolphin) or a log out / log in (window
  decorations and the compositor).

- Logs:

  ```bash
  caelestia shell -l
  journalctl --user -u caelestia-shell.service -f
  ```

### After `caelestia update`

`caelestia update [REF]` (or `bash ~/caelestia/update.sh`) stashes uncommitted changes, updates the
checkout, redeploys the shell tree and `src/bin`, and replaces the generated files. The user settings
in `shell.json` survive; the local patches do **not**. After every update:

```bash
# 1. Re-apply the five patches.
python3 ~/.local/share/caelestia-patches/apply-launcher-left.py
python3 ~/.local/share/caelestia-patches/apply-logo-size.py
python3 ~/.local/share/caelestia-patches/apply-cli-apply-path.py
python3 ~/.local/share/caelestia-patches/apply-kb-layout-icon.py
python3 ~/.local/share/caelestia-patches/apply-brightness-control.py

# 2. Re-check shell.json (a migration may have added keys).
python3 -m json.tool ~/.config/caelestia/shell.json >/dev/null && echo 'shell.json is valid'

# 3. Restart the shell.
systemctl --user restart caelestia-shell.service

# 4. Verify the wallpapers and colours still work.
skwd-helm current
caelestia scheme get | head -c 200; echo
```

If update stashed something you meant to keep, recover it with `git -C ~/caelestia stash list` and
`git -C ~/caelestia stash pop`. The patch scripts are deliberately separate from the checkout, so
they are never stashed.

---

## 13. Verification checklist

```bash
# Caelestia and its CLI
caelestia --version                 # v2.7.6 (or newer)
caelestia shell -s                  # lists IPC commands

# Matugen
~/.local/bin/matugen --version      # matugen 4.2.0
command -v matugen                  # ~/.local/bin/matugen

# Shell patches
grep -n 'restingCenterOffset' ~/.config/quickshell/caelestia/modules/launcher/Wrapper.qml
grep -n 'Caelestia-mark size'  ~/.config/quickshell/caelestia/modules/bar/components/OsIcon.qml
grep -n 'Keyboard-layout alignment' ~/.config/quickshell/caelestia/modules/bar/components/StatusIcon.qml
grep -n 'Brightness button' ~/.config/quickshell/caelestia/modules/bar/components/StatusIcon.qml
grep -n 'Brightness button' ~/.config/quickshell/caelestia/modules/bar/popouts/Content.qml
grep -n 'An apply path'        ~/.local/bin/caelestia-color

# Keyboard layout switcher
python3 -c 'import json,pathlib; c=json.loads((pathlib.Path.home()/".config/caelestia/shell.json").read_text()); print([i for i in c["bar"]["statusIcons"] if i["id"] == "kbLayout"])'  # enabled: True
grep '^LayoutList=' ~/.config/kxkbrc                       # LayoutList=es,us
grep 'Switch to Next Keyboard Layout' ~/.config/kglobalshortcutsrc  # Meta+Space,...
python3 -c 'import json,pathlib; print(json.loads((pathlib.Path.home()/".config/caelestia/keybinds.json").read_text())["launcher"])'  # Meta

# Brightness and OSD
python3 -c 'import json,pathlib; c=json.loads((pathlib.Path.home()/".config/caelestia/shell.json").read_text()); print([i for i in c["bar"]["statusIcons"] if i["id"] == "brightness"], c.get("osd"))'  # enabled: True, showOnHover: False
python3 -c 'import json,pathlib; k=json.loads((pathlib.Path.home()/".config/caelestia/keybinds.json").read_text()); print(k.get("brightnessUp"), k.get("brightnessDown"))'  # Monitor Brightness Up / Down
grep 'caelestia-shortcut-brightness' ~/.config/kglobalshortcutsrc  # Monitor Brightness Up/Down

# Wallpaper and palette
skwd-helm current                   # path to the current image/video
caelestia scheme get | head -c 200; echo

# KDE half (from the appearance section)
kreadconfig6 --file kdeglobals --group Icons --key Theme              # willow-brand
sudo kreadconfig6 --file /var/lib/plasmalogin/.config/kdeglobals \
    --group Icons --key Theme                                         # willow-brand (greeter)
QT_QPA_PLATFORM=offscreen kiconfinder6 orca-ide                       # brand icon, not "orca"
kreadconfig6 --file kdeglobals --group KDE   --key widgetStyle        # darkly
kreadconfig6 --file kwinrc --group org.kde.kdecoration2 --key library # org.kde.darkly
kreadconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight # IAX
kreadconfig6 --file darklyrc --group Windeco --key ButtonSize         # ButtonLarge
kreadconfig6 --file darklyrc --group Windeco --key TitleAlignment     # AlignCenter
kreadconfig6 --file darklyrc --group Windeco --key DrawBorderOnMaximizedWindows # false
```

Visual checks:

- `Meta` opens the launcher on the **left** and it fades/scales in place.
- The bar logo has the same visual weight as the workspace pills and dock glyphs.
- The power button is absent from the bar; it is still listed in Nexus → Panels.
- The keyboard glyph sits level with the other bottom-right status icons; clicking opens the list with Spanish and English (US).
- The sun icon sits next to the speaker; clicking it opens the brightness popout with the slider, and the popout fits its card without clipping.
- `Fn+Up`/`Fn+Down` change screen brightness; hovering the right screen edge no longer opens the OSD drawer, so right-edge scrollbars work.
- `Win+Space` cycles ES/EN, `Meta` still opens the launcher on the left, and `Meta+0` still goes to workspace 10.
- A video picked from Nexus changes both the backdrop and the palette.
- A maximised Dolphin is square at the screen corners and keeps its title bar; a full-screen window is square too.
- `Print Screen` opens the Caelestia screenshot overlay (per `~/.config/caelestia/keybinds.json`).
- The Orca tile in the dock shows the Orca mark.

---

## 14. Revert / uninstall

**Remove Caelestia:**

```bash
# Settings -> About -> Uninstall Caelestia, or:
bash ~/caelestia/uninstall.sh
```

The uninstaller asks for confirmation and restores the theme backup the installer took. If you only
want to stop the shell without removing files:

```bash
systemctl --user disable --now caelestia-shell.service
```

**Restore the KDE look:** the `appearance` section writes individual keys into existing files, so
the clean rollback is the backup your desktop took before the change, or by hand:

```bash
kwriteconfig6 --file kdeglobals --group Icons --key Theme breeze-dark
kwriteconfig6 --file kdeglobals --group KDE   --key widgetStyle breeze
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.breeze
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme Breeze
systemctl --user restart plasma-kwin_wayland.service   # or log out and back in
```

**Remove the local Darkly plugin:** delete `~/.local/lib64/qt6/plugins/org.kde.kdecoration3/`,
`~/.local/bin/kwin_wayland`, and the `plasma-kwin_wayland.service.d/90-darkly-user-plugin.conf`
drop-in, then `systemctl --user daemon-reload`. The packaged Darkly stays installed and is used
again.

**Remove the patches:** `caelestia update` redeploys the shell tree from upstream, which is the
cleanest way to get back to stock QML. If you want to keep the update but drop one patch, revert the
specific file from the checkout:

```bash
cp ~/caelestia/src/quickshell/... ~/.config/quickshell/caelestia/...   # if you have the upstream copy
# or simply reinstall the shell:
caelestia update main
```

---

## 15. Patch scripts (full source)

These are the files installed under `~/.local/share/caelestia-patches/`. Keep them outside the
checkout: `caelestia update` stashes and redeploys the checkout, but never touches this directory.
Re-run all five after every update.

### `apply-launcher-left.py`

```python
#!/usr/bin/env python3
"""Keep the Caelestia launcher on the left instead of centred.

The launcher is a card anchored to the bottom centre and, while it opens, it
morphs out of the bottom dock/bar. This patch pins its horizontal position to
the left for the whole transition, so it fades/scales in place instead of
sliding across from the centre.

Idempotent: re-run after `caelestia update`, which replaces the shell tree.
"""
from pathlib import Path
import sys

path = Path.home() / ".config/quickshell/caelestia/modules/launcher/Wrapper.qml"

lamp_line = (
    "    readonly property real lampScaleX: "
    "(isLampActive && implicitWidth > 0) ? (width / implicitWidth) : 1\n"
)

block = (
    "    // Open, the card settles against the left edge instead of the centre.\n"
    "    // Anchoring it there for the whole transition keeps it in place while it\n"
    "    // fades and grows, instead of sliding across from the centred dock.\n"
    "    // 28px matches the spacing the bar islands use, on top of the panel margin.\n"
    "    readonly property real leftAlignMargin: Tokens.spacing.extraLarge\n"
    "    readonly property real restingCenterOffset: {\n"
    "        const parentWidth = root.parent ? root.parent.width : screen.width;\n"
    "        return root.leftAlignMargin + root.width / 2 - parentWidth / 2;\n"
    "    }\n"
)

old_bindings = (
    "    anchors.horizontalCenterOffset: isLampActive ? ((edgePanelCenterX - screenCenterX) * offsetScale) : 0\n",
    "    anchors.horizontalCenterOffset: (isLampActive ? ((edgePanelCenterX - screenCenterX) * offsetScale) : 0) + root.restingCenterOffset * (1 - offsetScale)\n",
)

new_binding = "    anchors.horizontalCenterOffset: root.restingCenterOffset\n"

if not path.exists():
    sys.exit(f"not found: {path}")

text = path.read_text()
if new_binding in text and "restingCenterOffset: {" in text:
    print("already patched")
    sys.exit(0)

if lamp_line not in text:
    sys.exit("could not find the lampScaleX anchor")

text = text.replace(lamp_line, lamp_line + block)

for old in old_bindings:
    if old in text:
        text = text.replace(old, new_binding)
        break
else:
    sys.exit("could not find the horizontalCenterOffset binding")

path.write_text(text)
print("patched", path)
```

### `apply-logo-size.py`

```python
#!/usr/bin/env python3
"""Size the bar's Caelestia logo like the rest of the bar glyphs.

OsIcon.qml sizes every logo from a font metric: 1.2 body-large points for the
distro/custom icon and 1.6 for the Caelestia mark. The Caelestia mark is not a
square icon, though: Logo.qml draws it at 128 x 90.4, so a 26 px box leaves the
visible swoosh only ~18 px tall, next to ~24 px icon glyphs and a 32 px active
workspace. It reads as a small sticker in the corner of the bar.

This patch sizes the mark off the bar thickness (the same basis the greeter and
workspaces use), gives the layout the same box so spacing stays even, and keeps
the old font-sized behaviour for distro and custom logos.

Idempotent: re-run after `caelestia update`, which replaces the shell tree.
"""
from pathlib import Path
import re
import sys

# Fraction of the bar thickness used as the logo box. 0.9 gives a 36 px box on
# the default 40 px bar: a ~25 px mark, the same weight as the other glyphs.
DEFAULT_FACTOR = 0.9
factor = float(sys.argv[1]) if len(sys.argv) > 1 else None

path = Path.home() / ".config/quickshell/caelestia/modules/bar/components/OsIcon.qml"
marker = "// Caelestia-mark size:"

old_root = (
    "    implicitWidth: Math.round(Tokens.font.body.large.pointSize * 1.2)\n"
    "    implicitHeight: Math.round(Tokens.font.body.large.pointSize * 1.2)\n"
)
new_root = (
    "    // Caelestia-mark size: the bar's own thickness, scaled a little down so\n"
    "    // the mark's stroke weight sits with the workspace and dock glyphs. A\n"
    "    // distro/custom icon stays font-sized, as before.\n"
    f"    readonly property real logoBox: Math.round((root.bar?.thickness ?? Tokens.sizes.bar.innerWidth) * {DEFAULT_FACTOR if factor is None else factor:g})\n"
    "    implicitWidth: SysInfo.isDefaultLogo ? root.logoBox : Math.round(Tokens.font.body.large.pointSize * 1.2)\n"
    "    implicitHeight: SysInfo.isDefaultLogo ? root.logoBox : Math.round(Tokens.font.body.large.pointSize * 1.2)\n"
)

old_logo = (
    "        Logo {\n"
    "            implicitWidth: Math.round(Tokens.font.body.large.pointSize * 1.6)\n"
    "            implicitHeight: Math.round(Tokens.font.body.large.pointSize * 1.6)\n"
    "        }\n"
)
new_logo = (
    "        Logo {\n"
    "            implicitWidth: root.logoBox\n"
    "            implicitHeight: root.logoBox\n"
    "        }\n"
)

if not path.exists():
    sys.exit(f"not found: {path}")

def update_factor(current: str, new: float) -> tuple[str, int]:
    pattern = re.compile(
        r"(readonly property real logoBox: Math\.round\(\(root\.bar\?\.thickness \?\? "
        r"Tokens\.sizes\.bar\.innerWidth\) \* )[0-9.]+(\))"
    )
    return pattern.subn(rf"\g<1>{new:g}\g<2>", current, count=1)


text = path.read_text()
if marker in text:
    if factor is None:
        print("already patched (pass a factor to resize, e.g. apply-logo-size.py 0.8)")
        sys.exit(0)
    text, count = update_factor(text, factor)
    if count != 1:
        sys.exit("could not update the logoBox factor")
    path.write_text(text)
    print(f"logo factor set to {factor:g}")
    sys.exit(0)

if old_root not in text:
    sys.exit("could not find the root implicitWidth/implicitHeight block")
if old_logo not in text:
    sys.exit("could not find the caelestiaLogo implicit size block")

text = text.replace(old_root, new_root, 1)
text = text.replace(old_logo, new_logo, 1)
path.write_text(text)
print("patched", path)
```

### `apply-cli-apply-path.py`

```python
#!/usr/bin/env python3
"""Let Caelestia's own wallpaper picker actually apply video wallpapers.

`caelestia-color wallpaper` skips the final `skwd-helm apply` when it believes it
was called back by skwd-walld (the post-processing hook), to avoid an infinite
loop. That check also returned true whenever an apply path (-a/--apply-path) was
passed, which is exactly what Nexus' wallpaper picker does for videos:

    caelestia wallpaper -f <first-frame.png> --apply-path <video.mp4>

The palette was therefore regenerated from the frame while the real backdrop
never changed. Picking the same video from the skwd widget worked because that
path sets SKWD_WALLD=1 instead.

The ancestor-process scan and SKWD_WALLD already detect the re-entrant call, so
drop the apply-path shortcut. `--apply-path` is only a hint about which file is
the wallpaper; it says nothing about who invoked us.

Idempotent: re-run after `caelestia update`, which re-deploys the CLI from
src/bin and overwrites ~/.local/bin/caelestia-color.
"""
from pathlib import Path

OLD = (
    "# Return 0 (true) if any ancestor process in the current process tree is skwd-walld,\n"
    "# if SKWD_WALLD is set in the environment, or if an apply path (-a) was passed from skwd-wall.\n"
    "# This detects the re-entrant call skwd-walld -> caelestia-color and is used to skip\n"
    "# the skwd-helm apply that would feed back into skwd-walld, creating an infinite loop.\n"
    "_called_from_skwd_walld() {\n"
    '    [[ -n "${SKWD_WALLD:-}" ]] && return 0\n'
    '    [[ -n "${apply_file:-}" ]] && return 0\n'
)

NEW = (
    "# Return 0 (true) if any ancestor process in the current process tree is skwd-walld\n"
    "# or if SKWD_WALLD is set in the environment.\n"
    "# This detects the re-entrant call skwd-walld -> caelestia-color and is used to skip\n"
    "# the skwd-helm apply that would feed back into skwd-walld, creating an infinite loop.\n"
    "# An apply path (-a) alone must not count: the Caelestia UI passes --apply-path for\n"
    "# videos, and treating that as a re-entrant call left the real backdrop unchanged.\n"
    "_called_from_skwd_walld() {\n"
    '    [[ -n "${SKWD_WALLD:-}" ]] && return 0\n'
)

TARGETS = [
    Path.home() / ".local/bin/caelestia-color",
    Path.home() / "caelestia/src/bin/caelestia-color",
]

for path in TARGETS:
    if not path.is_file():
        print(f"skip (missing): {path}")
        continue

    text = path.read_text(encoding="utf-8")
    if NEW in text and OLD not in text:
        print(f"already patched: {path}")
        continue
    if OLD not in text:
        print(f"skip (pattern not found, upstream changed?): {path}")
        continue

    path.write_text(text.replace(OLD, NEW), encoding="utf-8")
    path.chmod(0o755)
    print(f"patched: {path}")
```

### `apply-kb-layout-icon.py`

```python
#!/usr/bin/env python3
"""Align the keyboard-layout status icon with the rest of the Caelestia bar.

StatusIcon.qml draws every status icon as a MaterialIcon glyph except kbLayout,
which uses a mono StyledText with the active layout code. Text and icon fonts
have different line metrics, so that item sits lower in the bar and takes a
narrower slot than the icons around it.

This patch draws the keyboard glyph BarIconMeta already advertises for
kbLayout, at the same fontScale and colour as the other status icons. A left
click still opens the Keyboard Layouts popout with ES and EN to choose from;
the active layout is shown there and in the change toast.

Idempotent: re-run after `caelestia update`, which replaces the shell tree.
"""
from pathlib import Path
import sys

path = Path.home() / ".config/quickshell/caelestia/modules/bar/components/StatusIcon.qml"
marker = "// Keyboard-layout alignment:"

old = (
    "    Component {\n"
    "        id: kblayoutComp\n"
    "\n"
    "        StyledText {\n"
    "            animate: true\n"
    "            text: Kwin.kbLayout\n"
    "            color: root.colour\n"
    "            font: Tokens.font.mono.builders.medium.scale(root.iconScale).build()\n"
    "        }\n"
    "    }\n"
)
new = (
    "    Component {\n"
    "        id: kblayoutComp\n"
    "\n"
    "        // Keyboard-layout alignment: draw the same glyph the other status\n"
    "        // icons use, so the baseline and slot match instead of floating a\n"
    "        // mono text item between MaterialIcon glyphs. The click still opens\n"
    "        // the Keyboard Layouts popout where ES and EN can be chosen.\n"
    "        MaterialIcon {\n"
    "            animate: true\n"
    "            text: BarIconMeta.iconOf(root.iconId)\n"
    "            fontScale: root.iconScale\n"
    "            color: root.colour\n"
    "        }\n"
    "    }\n"
)

if not path.exists():
    sys.exit(f"not found: {path}")

text = path.read_text()
if marker in text:
    print("already patched")
    sys.exit(0)
if old not in text:
    sys.exit("could not find the kblayoutComp StyledText block")

path.write_text(text.replace(old, new, 1))
print("patched", path)
```

### `apply-brightness-control.py`

```python
#!/usr/bin/env python3
"""Add a dedicated brightness button to Caelestia's bottom bar.

Caelestia's only brightness control is the right-edge OSD drawer, which also
opens on hover and gets in the way of window scrollbars. This patch adds a
brightness status icon next to the audio icon: clicking it opens a popout with
a slider (and wheel support) for every brightness-capable monitor. The existing
brightnessUp/brightnessDown shortcuts and the bar scroll action keep working.

The patch touches four deployed files and writes one new popout component:

  services/BarIconMeta.qml
  modules/bar/BarWidgets.qml
  modules/bar/components/StatusIcon.qml
  modules/bar/popouts/Content.qml
  modules/bar/popouts/Brightness.qml

The brightness icon itself is enabled in ~/.config/caelestia/shell.json; see
CAELESTIA.md for the config snippet and keybinds.json entries.

Idempotent: re-run after `caelestia update`, which replaces the shell tree.
"""
from pathlib import Path
import sys

root = Path.home() / ".config/quickshell/caelestia"
marker = "// Brightness button:"


def patch_contains(path: Path, old: str, new: str, label: str) -> bool:
    if not path.exists():
        sys.exit(f"not found: {path}")
    text = path.read_text(encoding="utf-8")
    if marker in text:
        return False
    if old not in text:
        sys.exit(f"could not find {label} in {path}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")
    return True


# 1. Name and glyph for the new status icon (tooltip and Nexus status-icon list).
icon_meta = root / "services/BarIconMeta.qml"
icon_meta_old = (
    '            kbLayout: { name: qsTr("Keyboard layout"), icon: "keyboard" },\n'
    '            audio: { name: qsTr("Speakers"), icon: "volume_up" },\n'
)
icon_meta_new = (
    '            kbLayout: { name: qsTr("Keyboard layout"), icon: "keyboard" },\n'
    "            // Brightness button: the dedicated status icon for display brightness.\n"
    '            brightness: { name: qsTr("Brightness"), icon: "brightness_6" },\n'
    '            audio: { name: qsTr("Speakers"), icon: "volume_up" },\n'
)

# 2. Keep the icon visible whenever it is listed in shell.json.
bar_widgets = root / "modules/bar/BarWidgets.qml"
bar_widgets_old = (
    '        case "audio":\n'
    '        case "microphone":\n'
    '        case "bluetooth":\n'
)
bar_widgets_new = (
    '        case "audio":\n'
    "        // Brightness button: show whenever the bar config includes the icon.\n"
    '        case "brightness":\n'
    '        case "microphone":\n'
    '        case "bluetooth":\n'
)

# 3. Draw the sun glyph and add the component to StatusIcon's lookup.
status_icon = root / "modules/bar/components/StatusIcon.qml"
status_case_old = (
    '        case "audio":\n'
    '            return audioComp;\n'
    '        case "microphone":\n'
)
status_case_new = (
    '        case "audio":\n'
    '            return audioComp;\n'
    "        // Brightness button: render the sun glyph next to the speaker icon.\n"
    '        case "brightness":\n'
    '            return brightnessComp;\n'
    '        case "microphone":\n'
)
status_comp_old = (
    "    Component {\n"
    "        id: microphoneComp\n"
)
status_comp_new = (
    "    Component {\n"
    "        id: brightnessComp\n"
    "\n"
    "        // Brightness button: mirror the OSD's sun glyph so the icon follows\n"
    "        // the current level. In the tray overflow there is no bar to ask for\n"
    "        // a screen, so fall back to the active monitor.\n"
    "        MaterialIcon {\n"
    "            animate: true\n"
    "            text: {\n"
    '                const monitor = root.bar ? Brightness.getMonitorForScreen(root.bar.screen) : Brightness.getMonitor("active");\n'
    "                const value = monitor ? monitor.effectiveBrightness : 0.5;\n"
    "                return `brightness_${Math.round(value * 6) + 1}`;\n"
    "            }\n"
    "            fontScale: root.iconScale\n"
    "            color: root.colour\n"
    "        }\n"
    "    }\n"
    "\n"
    "    Component {\n"
    "        id: microphoneComp\n"
)

# 4. Register the new brightness popout next to the audio popout.
popouts_content = root / "modules/bar/popouts/Content.qml"
content_old = (
    "        Popout {\n"
    '            name: "audio"\n'
    "            minScale: 0.9\n"
    "            sourceComponent: Audio {\n"
    "                popouts: root.popouts\n"
    "            }\n"
    "        }\n"
)
content_new = (
    content_old
    + "\n"
    + "        Popout {\n"
    + "            // Brightness button: the dedicated brightness popout.\n"
    + '            name: "brightness"\n'
    + "            sourceComponent: Brightness {\n"
    + "                popouts: root.popouts\n"
    + "            }\n"
    + "        }\n"
)

# 5. The popout itself: one card per brightness-capable monitor with a slider
#    and wheel support, following the same card style as the audio popout.
brightness_path = root / "modules/bar/popouts/Brightness.qml"
brightness_qml = '''pragma ComponentBehavior: Bound

// Brightness button: popout with a slider for each brightness-capable display.
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    required property PopoutState popouts

    property real scaleOffset: 1.0
    property real fontScale: 1.0
    property bool _isSidebarOpen: false

    // Like Audio.qml, give the popout an explicit width so the cards cannot
    // overflow the background; 340 px keeps the label and percentage row roomy.
    width: Math.max(340 * scaleOffset, _isSidebarOpen ? (Visibilities.sidebarWidthFor(Tokens.sizes.sidebar.width) * scaleOffset) - Tokens.padding.extraLargeIncreased : 0)
    implicitWidth: width
    spacing: Tokens.spacing.medium * root.scaleOffset

    StyledText {
        Layout.topMargin: Tokens.padding.medium * root.scaleOffset
        Layout.leftMargin: Tokens.padding.small * root.scaleOffset
        text: qsTr("Brightness")
        font.weight: 500
        font.pointSize: Tokens.font.body.medium.pointSize * root.fontScale
    }

    StyledText {
        Layout.fillWidth: true
        visible: Brightness.monitors.length === 0
        Layout.leftMargin: Tokens.padding.small * root.scaleOffset
        text: qsTr("No brightness-capable display found")
        color: Colours.palette.m3onSurfaceVariant
        font.pointSize: Tokens.font.body.small.pointSize * root.fontScale
    }

    Repeater {
        model: Brightness.monitors

        StyledRect {
            id: card

            required property var modelData

            Layout.fillWidth: true
            implicitWidth: cardLayout.implicitWidth + Tokens.padding.medium * 2 * root.scaleOffset
            implicitHeight: cardLayout.implicitHeight + Tokens.padding.medium * 2 * root.scaleOffset
            radius: Tokens.rounding.medium * root.scaleOffset
            color: Colours.tPalette.m3surfaceContainer
            clip: true

            ColumnLayout {
                id: cardLayout

                width: parent.width - Tokens.padding.medium * 2 * root.scaleOffset
                x: Tokens.padding.medium * root.scaleOffset
                y: Tokens.padding.medium * root.scaleOffset
                spacing: Tokens.spacing.small * root.scaleOffset

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium * root.scaleOffset

                    MaterialIcon {
                        // Brightness button: same sun glyph scale as the OSD.
                        text: `brightness_${Math.round((card.modelData?.effectiveBrightness ?? 0) * 6) + 1}`
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle.pointSize: Tokens.font.icon.medium.pointSize * root.fontScale
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        elide: Text.ElideRight
                        text: card.modelData?.modelData?.name ?? qsTr("Display")
                        color: Colours.palette.m3onSurfaceVariant
                        font.pointSize: Tokens.font.body.small.pointSize * root.fontScale
                    }

                    StyledText {
                        text: Math.round((card.modelData?.effectiveBrightness ?? 0) * 100) + "%"
                        color: Colours.palette.m3onSurface
                        font.pointSize: Tokens.font.title.small.pointSize * root.fontScale
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                    }
                }

                CustomMouseArea {
                    Layout.fillWidth: true
                    implicitHeight: Tokens.padding.medium * 3 * root.scaleOffset

                    function onWheel(event: WheelEvent): void {
                        const step = GlobalConfig.services.brightnessIncrement;
                        if (event.angleDelta.y > 0)
                            card.modelData.stepBrightness(step);
                        else if (event.angleDelta.y < 0)
                            card.modelData.stepBrightness(-step);
                    }

                    StyledSlider {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        implicitHeight: Tokens.padding.medium * 3 * root.scaleOffset

                        value: card.modelData?.effectiveBrightness ?? 0
                        onInteraction: v => card.modelData?.setBrightness(v)
                    }
                }
            }
        }
    }
}
'''


def write_brightness(path: Path) -> bool:
    if path.exists() and marker in path.read_text(encoding="utf-8"):
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(brightness_qml, encoding="utf-8")
    return True


changed = []
if patch_contains(icon_meta, icon_meta_old, icon_meta_new, "status icons map"):
    changed.append(str(icon_meta))
if patch_contains(bar_widgets, bar_widgets_old, bar_widgets_new, "status icon active switch"):
    changed.append(str(bar_widgets))

if not status_icon.exists():
    sys.exit(f"not found: {status_icon}")
status_text = status_icon.read_text(encoding="utf-8")
if marker not in status_text:
    if status_case_old not in status_text:
        sys.exit(f"could not find glyphComponent switch in {status_icon}")
    if status_comp_old not in status_text:
        sys.exit(f"could not find microphoneComp block in {status_icon}")
    status_text = status_text.replace(status_case_old, status_case_new, 1)
    status_text = status_text.replace(status_comp_old, status_comp_new, 1)
    status_icon.write_text(status_text, encoding="utf-8")
    changed.append(str(status_icon))

if patch_contains(popouts_content, content_old, content_new, "audio popout block"):
    changed.append(str(popouts_content))
if write_brightness(brightness_path):
    changed.append(str(brightness_path))

if changed:
    for path in changed:
        print(f"patched {path}")
else:
    print("already patched")
```
