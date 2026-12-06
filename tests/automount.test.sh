#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/fedora-postinstall.sh"
README="$ROOT/README.md"

fail() { echo "FAIL: $*" >&2; exit 1; }
assert_contains() {
    grep -Fq -- "$2" "$1" || fail "expected '$2' in $1"
}

# automount is an opt-in catalog section, wired into the picker and README.
assert_contains "$SCRIPT" 'section_automount() {'
assert_contains "$SCRIPT" '[automount]="'
if grep -Eq '^DEFAULT_SECTIONS=.*automount' "$SCRIPT"; then
    fail 'automount must not be a default section'
fi
if ! grep -Eq '^OPTIONAL_SECTIONS=.*automount' "$SCRIPT"; then
    fail 'automount must be an optional section'
fi
assert_contains "$SCRIPT" '"privacy base codecs nvidia snapper virt automount battery legion asus peripherals openmouse gametweaks tailscale protonvpn"'
assert_contains "$README" '| `automount`'

# The Fedora adaptation keeps Bazzite's safety filters but never edits fstab.
assert_contains "$SCRIPT" 'systemd-mount --collect --no-block'
assert_contains "$SCRIPT" 'x-gvfs-show'
assert_contains "$SCRIPT" 'nofail'
assert_contains "$SCRIPT" '/etc/systemd/system/fedora-automount.service'
assert_contains "$SCRIPT" 'systemctl enable --now fedora-automount.service'

# Functional check: extract the generated helper and run it against fake lsblk
# output. Only labelled, internal, unmounted btrfs/ext4 partitions absent from
# fstab may be mounted; everything else must be left alone.
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

awk '
  /^[[:space:]]*cat > \/usr\/local\/bin\/fedora-automount <<.FEDORA_AUTOMOUNT./ { p=1; next }
  /^FEDORA_AUTOMOUNT$/ { p=0 }
  p
' "$SCRIPT" > "$tmp/fedora-automount"

[[ -s "$tmp/fedora-automount" ]] || fail 'could not extract fedora-automount helper'

cat > "$tmp/bin/lsblk" <<'EOF'
#!/usr/bin/env bash
cat <<'ROWS'
NAME="/dev/sda1" FSTYPE="ext4" TYPE="part" HOTPLUG="0" MOUNTPOINTS="" LABEL="Games" PARTLABEL="" PARTUUID="1111-aaaa"
NAME="/dev/nvme0n1p2" FSTYPE="btrfs" TYPE="part" HOTPLUG="0" MOUNTPOINTS="" LABEL="" PARTLABEL="Media" PARTUUID="2222-bbbb"
NAME="/dev/sdb1" FSTYPE="ext4" TYPE="part" HOTPLUG="1" MOUNTPOINTS="" LABEL="USB" PARTLABEL="" PARTUUID="3333-cccc"
NAME="/dev/sdc1" FSTYPE="ext4" TYPE="part" HOTPLUG="0" MOUNTPOINTS="" LABEL="" PARTLABEL="" PARTUUID="4444-dddd"
NAME="/dev/sdd1" FSTYPE="ext4" TYPE="part" HOTPLUG="0" MOUNTPOINTS="" LABEL="FstabDisk" PARTLABEL="" PARTUUID="5555-eeee"
NAME="/dev/sde1" FSTYPE="ntfs" TYPE="part" HOTPLUG="0" MOUNTPOINTS="" LABEL="Windows" PARTLABEL="" PARTUUID="6666-ffff"
NAME="/dev/sdf" FSTYPE="ext4" TYPE="disk" HOTPLUG="0" MOUNTPOINTS="" LABEL="Disk" PARTLABEL="" PARTUUID="7777-0000"
NAME="/dev/sdg1" FSTYPE="ext4" TYPE="part" HOTPLUG="0" MOUNTPOINTS="/mnt/old" LABEL="Already" PARTLABEL="" PARTUUID="8888-1111"
ROWS
EOF

cat > "$tmp/bin/findmnt" <<'EOF'
echo "5555-eeee"
EOF

cat > "$tmp/bin/systemd-mount" <<'EOF'
printf '%s\n' "$*" >> "$MOUNT_LOG"
EOF

chmod +x "$tmp/bin/lsblk" "$tmp/bin/findmnt" "$tmp/bin/systemd-mount"
MOUNT_LOG="$tmp/mounts"
export MOUNT_LOG
PATH="$tmp/bin:$PATH" bash "$tmp/fedora-automount"

assert_contains "$MOUNT_LOG" '/dev/sda1'
assert_contains "$MOUNT_LOG" '/dev/nvme0n1p2'
for skipped in '/dev/sdb1' '/dev/sdc1' '/dev/sdd1' '/dev/sde1' '/dev/sdf' '/dev/sdg1'; do
    if grep -Fq -- "$skipped" "$MOUNT_LOG"; then
        fail "automount must skip $skipped"
    fi
done

echo 'PASS: automount section and Fedora-base mount filters are wired'
