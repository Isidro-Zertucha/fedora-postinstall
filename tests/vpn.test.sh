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
assert_in() {
    grep -Fq -- "$2" <<<"$1" || fail "expected '$2' in text"
}

# Both VPN clients are opt-in catalog sections in the System step.
assert_contains "$SCRIPT" 'section_tailscale() {'
assert_contains "$SCRIPT" 'section_protonvpn() {'
assert_contains "$SCRIPT" '[tailscale]="'
assert_contains "$SCRIPT" '[protonvpn]="'
assert_contains "$SCRIPT" '"base codecs snapper virt tailscale protonvpn privacy net-merge kudu"'
if grep -Eq '^DEFAULT_SECTIONS=.*(tailscale|protonvpn)' "$SCRIPT"; then
    fail 'VPN sections must not be defaults'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*tailscale.*protonvpn' "$SCRIPT"; then
    fail 'VPN sections must be optional'
fi
assert_contains "$README" '| `tailscale`'
assert_contains "$README" '| `protonvpn`'
assert_contains "$README" 'Trayscale'
assert_contains "$README" '--hide-window'
assert_contains "$README" 'dev.deedles.Trayscale'
assert_contains "$README" 'Stealth'
assert_contains "$README" 'protonvpn-fedora-stable'

# Tailscale stays on Fedora's own package: no vendor repo, no curl-to-shell,
# no firewall changes, no root tray/GUI, and no automatic login. The full GUI
# is the upstream-verified Trayscale Flatpak (v0.22+); Fedora's 0.18.9 RPM and
# Tailscale's separate official systray are not used together with it.
ts_section=$(awk '/^section_tailscale\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$ts_section" ]] || fail 'could not extract section_tailscale'
for forbidden in 'pkgs.tailscale.com' 'curl -fsSL' 'sudo tailscale systray' 'firewall-cmd' \
                 'dnf -y install trayscale' 'tailscale configure systray'; do
    if grep -Fq -- "$forbidden" <<<"$ts_section"; then
        fail "section_tailscale must not use '$forbidden'"
    fi
done
assert_in "$ts_section" 'dnf -y install tailscale'
assert_in "$ts_section" 'systemctl enable --now tailscaled.service'
assert_in "$ts_section" 'ensure_flatpak'
assert_in "$ts_section" 'flatpak install -y --noninteractive flathub dev.deedles.Trayscale'
assert_in "$ts_section" 'tailscale set --operator='
assert_in "$ts_section" 'write_trayscale_autostart'
assert_contains "$SCRIPT" 'write_trayscale_autostart() {'
assert_contains "$SCRIPT" 'dev.deedles.Trayscale.desktop'
assert_contains "$SCRIPT" 'Exec=flatpak run dev.deedles.Trayscale --hide-window'
assert_contains "$SCRIPT" 'Icon=dev.deedles.Trayscale'
assert_not_contains "$SCRIPT" 'write_tailscale_systray_launcher'
assert_in "$ts_section" 'KDE Plasma'
assert_in "$ts_section" 'tailscale-systray.service'
# Old systray services and packages are only mentioned in warnings, never removed here.
if grep -Eq '^[[:space:]]*rm[[:space:]]' <<<"$ts_section"; then
    fail 'section_tailscale must not remove an old systray service automatically'
fi

# Proton uses its official per-release repo, not the Flatpak, and verifies the
# signing key before importing it. No pinned release RPM version or F45 URL.
pv_section=$(awk '/^section_protonvpn\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT")
[[ -n "$pv_section" ]] || fail 'could not extract section_protonvpn'
for forbidden in 'flatpak install' 'protonvpn-stable-release-1.0.5' 'curl -fsSL https://repo.protonvpn.com/fedora-45-stable/protonvpn-stable-release' '| bash'; do
    if grep -Fq -- "$forbidden" <<<"$pv_section"; then
        fail "section_protonvpn must not use '$forbidden'"
    fi
done
assert_in "$pv_section" 'fedora-${release}-stable'
assert_contains "$SCRIPT" 'write_protonvpn_repo() {'
assert_contains "$SCRIPT" 'skip_if_unavailable=1'
assert_in "$pv_section" '7BB2808996C47DC9EECDA475F7EB64B08C03490D'
assert_in "$pv_section" '6929133BDE1CE1CFA9EDB286D84176F6844830D4'
assert_in "$pv_section" 'D3AA11B3B1BFB96DF3CA26A2D59CE240EB3EE0B0'
assert_in "$pv_section" 'gpg --show-keys --with-colons'
assert_in "$pv_section" 'rpm --import'
assert_contains "$SCRIPT" 'dnf -y install proton-vpn-gnome-desktop'
assert_contains "$SCRIPT" 'install_protonvpn_packages() {'
assert_in "$pv_section" 'install_protonvpn_packages'
assert_in "$pv_section" 'Stealth'
assert_in "$pv_section" 'ensure_privacy_vpn_dns_compat'
assert_contains "$SCRIPT" 'protonvpn-fedora-stable) label="Proton VPN (per-release)"'

# Functional checks with stubbed commands.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
awk '/^write_trayscale_autostart\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/trayscale-autostart.sh"
awk '/^section_tailscale\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/tailscale.sh"
awk '/^section_protonvpn\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/protonvpn.sh"
[[ -s "$tmp/trayscale-autostart.sh" && -s "$tmp/tailscale.sh" && -s "$tmp/protonvpn.sh" ]] ||
    fail 'could not extract VPN sections'

mkdir -p "$tmp/home"
OUT_LOG="$tmp/out.log"
ACTION_LOG="$tmp/actions.log"
header() { printf '%s\n' "$*" >> "$OUT_LOG"; }
warn()   { printf 'WARN %s\n' "$*" >> "$OUT_LOG"; }
err()    { printf 'ERR %s\n' "$*" >> "$OUT_LOG"; }
log()    { printf 'LOG %s\n' "$*" >> "$OUT_LOG"; }
ok()     { printf 'OK %s\n' "$*" >> "$OUT_LOG"; }
step()   { printf 'STEP %s\n' "$*" >> "$ACTION_LOG"; }
id()     { printf '%s\n' "${FAKE_UID:-1000}"; }
rpm()    { [[ "${FAKE_RPM_TRAYSCALE:-0}" == 1 ]]; }

run_tailscale() {
    : > "$OUT_LOG"
    : > "$ACTION_LOG"
    (
        source "$tmp/tailscale.sh"
        REAL_USER="${FAKE_REAL_USER:-tester}" REAL_HOME="${FAKE_REAL_HOME:-$tmp/home}" \
            section_tailscale
    )
}

# Normal desktop user: daemon, operator, Trayscale Flatpak and hidden autostart.
run_tailscale
assert_contains "$ACTION_LOG" 'STEP Tailscale (Fedora package) dnf -y install tailscale'
assert_contains "$ACTION_LOG" 'STEP Flatpak + Flathub ensure_flatpak'
assert_contains "$ACTION_LOG" 'STEP Trayscale GUI (Flathub, upstream-verified) flatpak install -y --noninteractive flathub dev.deedles.Trayscale'
assert_contains "$ACTION_LOG" 'STEP Tailscale daemon systemctl enable --now tailscaled.service'
assert_contains "$ACTION_LOG" 'STEP Allow tester to manage Tailscale without sudo tailscale set --operator=tester'
assert_contains "$ACTION_LOG" 'STEP Trayscale autostart in the tray for tester write_trayscale_autostart'
assert_not_contains "$ACTION_LOG" 'tailscale up'
assert_not_contains "$ACTION_LOG" 'tailscale configure systray'
assert_not_contains "$ACTION_LOG" 'dnf -y install trayscale'
assert_not_contains "$OUT_LOG" 'ERR'

# Running as root must never configure an operator or GUI autostart for root.
FAKE_REAL_USER=root run_tailscale
assert_not_contains "$ACTION_LOG" 'tailscale set --operator'
assert_not_contains "$ACTION_LOG" 'write_trayscale_autostart'
assert_contains "$OUT_LOG" 'No desktop user session for root'

# An old Fedora trayscale RPM is detected and warned about, never removed.
FAKE_RPM_TRAYSCALE=1 run_tailscale
assert_contains "$OUT_LOG" 'sudo dnf remove trayscale'
assert_not_contains "$ACTION_LOG" 'dnf remove trayscale'

# An old official systray left over is detected and warned about, never removed.
mkdir -p "$tmp/home/.config/systemd/user/default.target.wants"
: > "$tmp/home/.config/systemd/user/default.target.wants/tailscale-systray.service"
run_tailscale
assert_contains "$OUT_LOG" 'systemctl --user disable --now tailscale-systray.service'
assert_contains "$OUT_LOG" 'rm -f ~/.config/systemd/user/tailscale-systray.service'
[[ -e "$tmp/home/.config/systemd/user/default.target.wants/tailscale-systray.service" ]] ||
    fail 'old systray service must not be removed automatically'
rm -rf "$tmp/home/.config/systemd/user"

# Real autostart helper: writes the XDG entry that starts Trayscale hidden.
REAL_USER="$(id -un)" REAL_HOME="$tmp/home" bash -c '
    source "$1"
    write_trayscale_autostart
' _ "$tmp/trayscale-autostart.sh"
autostart="$tmp/home/.config/autostart/dev.deedles.Trayscale.desktop"
[[ -f "$autostart" ]] || fail 'Trayscale autostart file was not written'
assert_contains "$autostart" 'Exec=flatpak run dev.deedles.Trayscale --hide-window'
assert_contains "$autostart" 'X-GNOME-Autostart-enabled=true'
assert_contains "$autostart" 'Icon=dev.deedles.Trayscale'

curl() {
    printf '%s\n' "$FAKE_KEY" > "${@: -1}"
    printf 'CURL %s\n' "$*" >> "$ACTION_LOG"
}
gpg() { printf 'fpr:::::::::%s:\n' "$FAKE_FPR"; }
write_protonvpn_repo() { printf 'WRITE %s\n' "$*" >> "$ACTION_LOG"; }
ensure_privacy_vpn_dns_compat() { printf 'COMPAT\n' >> "$ACTION_LOG"; }

run_protonvpn() {
    : > "$OUT_LOG"
    : > "$ACTION_LOG"
    (
        source "$tmp/protonvpn.sh"
        FEDORA_VER="$1" section_protonvpn || true
    )
}

# Supported release with the published key: import, write repo, install GUI.
FAKE_KEY='-----BEGIN PGP PUBLIC KEY BLOCK-----'
FAKE_FPR='D3AA11B3B1BFB96DF3CA26A2D59CE240EB3EE0B0'
run_protonvpn 45
assert_contains "$ACTION_LOG" 'rpm --import'
assert_contains "$ACTION_LOG" 'write_protonvpn_repo'
assert_contains "$ACTION_LOG" 'install_protonvpn_packages'
assert_contains "$ACTION_LOG" 'COMPAT'
assert_not_contains "$OUT_LOG" 'ERR'

# Unsupported release must stop before any change.
run_protonvpn 46
assert_contains "$OUT_LOG" 'Fedora 46'
if [[ -s "$ACTION_LOG" ]]; then
    fail "unsupported Fedora release must not run actions: $(cat "$ACTION_LOG")"
fi

# Wrong key must stop before import or package installation.
FAKE_FPR='0000000000000000000000000000000000000000'
run_protonvpn 45
assert_contains "$OUT_LOG" 'fingerprint mismatch'
assert_not_contains "$ACTION_LOG" 'rpm --import'
assert_not_contains "$ACTION_LOG" 'write_protonvpn_repo'
assert_not_contains "$ACTION_LOG" 'install_protonvpn_packages'
assert_not_contains "$ACTION_LOG" 'COMPAT'

# The dnf transaction can fail after every package was installed: the
# proton-vpn-daemon %posttrans scriptlet starts the split-tunneling unit, which
# exits 1 when the running kernel has no matching headers right after a kernel
# update. Packages being present is the real success signal.
awk '/^install_protonvpn_packages\(\) \{/ { p=1 } p { print } p && /^\}/ { exit }' "$SCRIPT" > "$tmp/proton-install.sh"
[[ -s "$tmp/proton-install.sh" ]] || fail 'could not extract install_protonvpn_packages'

run_proton_install() {
    : > "$OUT_LOG"
    : > "$ACTION_LOG"
    (
        source "$tmp/proton-install.sh"
        dnf() { printf 'dnf %s\n' "$*" >> "$ACTION_LOG"; return "${FAKE_DNF_RC:-0}"; }
        rpm() { printf 'rpm %s\n' "$*" >> "$ACTION_LOG"; return "${FAKE_RPM_RC:-0}"; }
        install_protonvpn_packages
    )
}

# Clean transaction: success, no warning.
FAKE_DNF_RC=0 FAKE_RPM_RC=0 run_proton_install || fail 'a clean install must succeed'
assert_contains "$ACTION_LOG" 'dnf -y install proton-vpn-gnome-desktop'
assert_not_contains "$OUT_LOG" 'WARN'

# Packages present despite the posttrans failure: success with guidance.
FAKE_DNF_RC=1 FAKE_RPM_RC=0 run_proton_install ||
    fail 'packages already installed must not fail the section'
assert_contains "$ACTION_LOG" 'rpm -q proton-vpn-gnome-desktop proton-vpn-cli proton-vpn-gtk-app'
assert_contains "$OUT_LOG" 'split_tunneling'

# Packages missing: the real failure must propagate.
if FAKE_DNF_RC=1 FAKE_RPM_RC=1 run_proton_install; then
    fail 'a transaction that installed nothing must fail'
fi

echo 'PASS: VPN sections use native Tailscale and digest-trusted Proton repo'
