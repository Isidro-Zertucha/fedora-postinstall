# Advanced usage

Normal use needs **one command and no options** — see the [README](README.md) and the interactive,
category-by-category picker. This file is only for unattended runs, scripted selection and the
few settings that are easier to express as flags than on screen.

## Interactive picker and flags

- A terminal with **no arguments** opens the category picker. Defaults start checked, optional
  sections start unchecked, and the final screen reviews the selection before anything is installed.
- Adding any flag skips the picker. `--menu` forces it when you want the picker alongside other flags.
- The picker needs a real TTY. Use `bash -c "$(curl …)"`, not `curl … | bash`: with a pipe, stdin is
  the download stream, so the picker and the Secure Boot MOK prompt cannot read your input.
- Without a TTY (cron, a pipe, an unattended script), the default sections run without prompting.

## `fedora-postinstall.sh` flags

```
--menu                 Force the category picker (a TTY with no flags opens it anyway)
--nvidia               Force NVIDIA setup even if no card is detected
--no-nvidia            Skip NVIDIA even if a card is present
--only  a,b,c          Run ONLY these sections
--skip  a,b,c          Run the defaults EXCEPT these
--with  a,b,c          Add optional sections to the defaults
--parallel N           Force dnf parallel downloads (1-20); default: auto-probe the network
--dns PROVIDER         Encrypted DNS for the privacy section: quad9 (default)|cloudflare
--scx VERB             Gaming scheduler: on|off|status|boot-on|boot-off
--battery VERB         Charge cap: <40-100>|full|status|apply
--list                 Print section names only, and exit
-h, --help             Show usage (works both locally and via curl)
```

`--only` cannot be combined with `--skip` or `--with`; the script refuses contradictory selection
instead of letting one flag win silently.

Run section names with `--list` first if you need the exact identifiers. With the remote one-liner,
everything after `--` goes to the script:

```bash
sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/Isidro-Zertucha/fedora-postinstall/main/fedora-postinstall.sh)" -- --only codecs,gaming

sudo bash -c "$(curl -fsSL https://raw.githubusercontent.com/Isidro-Zertucha/fedora-postinstall/main/fedora-postinstall.sh)" -- --with privacy --dns cloudflare
```

Locally, the same flags go straight after the file name:

```bash
sudo ./fedora-postinstall.sh --with gametweaks,lutris
sudo ./fedora-postinstall.sh --no-nvidia
```

## Encrypted DNS provider

Selecting the `privacy` section in the picker uses **Quad9** (`9.9.9.9`, `149.112.112.112`, plus
IPv6): it blocks malware, phishing and fraud, validates DNSSEC, and does not log user IPs. For the
unfiltered alternative, use `--with privacy --dns cloudflare` (`1.1.1.1`, `1.0.0.1`, plus IPv6),
which is often a few milliseconds faster on cold lookups.

`DNSOverTLS=yes` is strict: a resolver that cannot complete the TLS handshake is not used, and
`FallbackDNS=` is emptied so resolved never silently falls back to plaintext. **If your network
blocks port 853, DNS stops working**; remove the drop-in to revert. The revert path and the
per-link NetworkManager caveat are documented in the [README](README.md#encrypted-dns-privacy-section).

## Idempotency and logs

Re-running only does what is still missing. A failed step (one bad repo, one missing package) is
logged and skipped instead of aborting the whole run. The full log is at
`/var/log/fedora-postinstall.log`.

## `kde-gnomify.sh` flags

The companion script needs no switches for a normal run. Its optional switches are:

```
--no-packages        Skip the dnf phase (then it never calls sudo at all)
--no-panels          Leave the current panel layout untouched
--wallpaper-accent   Accent colour follows the wallpaper
--yes                Don't ask before rebuilding panels
--restore            Restore the newest config backup and exit
-h, --help           Show usage
```

The panel phase is destructive and asks first. Backups go to
`~/.local/state/kde-gnomify/backups/`; `kde-gnomify.sh --restore` restores the newest one and
restarts plasmashell. Run the script inside the Plasma session you want to restyle, never from a
TTY or SSH session.
