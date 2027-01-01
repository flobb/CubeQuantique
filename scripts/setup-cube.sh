#!/bin/bash
# Finish the setup of the R136 cube after the first boot: SSH keys only, firewall,
# Debian kernel, read-only system, nightly updates, cube.local name and status LEDs.
# To run it again later, start "sudo cube-maintenance" first.
# Usage: sudo bash setup-cube.sh [hostname]
set -euo pipefail

die() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || die "run with sudo."
grep -qai 'orangepi zero plus2\|orange pi zero plus2' /proc/device-tree/model || die "this is not the cube's board."
NAME=${1:-cube}
[[ $NAME =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || die "invalid hostname: $NAME"
[ "$(findmnt -no FSTYPE /)" != overlay ] || die "the system is read-only. Run: sudo cube-maintenance"
grep -q 'cube.trial' /boot/boot.cmd || die "this card was patched by an older version. Write it again and use the current patch-sdcard.ps1."
[ "$(df --output=avail -m / | tail -1)" -gt 1500 ] || die "less than 1.5 GB free. If this is the first boot, reboot and try again."

DISK=/dev/$(lsblk -ndo PKNAME "$(findmnt -no SOURCE /)")
FIRST=$(lsblk -nrbo START "$DISK" | awk 'NF && (!m || $1 < m) { m = $1 } END { print m + 0 }')
[ "$FIRST" -ge 8192 ] || die "unexpected partition layout on $DISK."

# Without a working key, turning passwords off would lock the user out.
LOGIN=${SUDO_USER:-root}
[ "$LOGIN" != root ] || die "connect with your own user, not root, and use sudo."
KEYS=$(getent passwd "$LOGIN" | cut -d: -f6)/.ssh/authorized_keys
[ -f "$KEYS" ] && sed -i 's/\r$//' "$KEYS" && ssh-keygen -lf "$KEYS" > /dev/null 2>&1 ||
  die "no SSH key for $LOGIN. Install one first, see the guide: https://flobb.github.io/CubeQuantique/#cle-ssh"
chown "$LOGIN:" "$(dirname "$KEYS")" "$KEYS"
chmod 700 "$(dirname "$KEYS")"
chmod 600 "$KEYS"

WANTED=$(. /etc/default/locale 2>/dev/null; echo "${LANG:-C.UTF-8}")
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
APT=(apt-get -yq -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

echo "1/6 Packages"
# The bootloader, the Armbian kernel (last resort) and the Wi-Fi firmware stay as they are.
mapfile -t KEEP < <(dpkg-query -W -f '${db:Status-Status} ${Package}\n' | sed -nE 's/^installed ((linux-(image|dtb)-[a-z]+-sunxi64|linux-u-boot-.*|armbian-(bsp|firmware).*))$/\1/p')
[ ${#KEEP[@]} -eq 0 ] || apt-mark hold "${KEEP[@]}"
apt-get update -q
"${APT[@]}" upgrade --with-new-pkgs
"${APT[@]}" install locales avahi-daemon nftables u-boot-tools
[ -e /lib/firmware/regulatory.db ] || "${APT[@]}" install wireless-regdb

echo "2/6 Language and name"
if [[ $WANTED =~ ^[a-z]{2,3}_[A-Z]{2}\.UTF-8$ ]]; then
  grep -qx "$WANTED UTF-8" /etc/locale.gen || echo "$WANTED UTF-8" >> /etc/locale.gen
  locale-gen
fi
OLD=$(hostname)
hostnamectl set-hostname "$NAME"
if grep -q '^127\.0\.1\.1' /etc/hosts; then
  sed -i "s/^127\.0\.1\.1.*/127.0.1.1 $NAME/" /etc/hosts
else
  echo "127.0.1.1 $NAME" >> /etc/hosts
fi
# IPv4 only: the firewall refuses public IPv6 addresses, so do not announce them.
sed -i -E 's/^#?use-ipv6=.*/use-ipv6=no/; s/^#?publish-aaaa-on-ipv4=.*/publish-aaaa-on-ipv4=no/' /etc/avahi/avahi-daemon.conf
systemctl enable -q avahi-daemon
systemctl restart avahi-daemon

echo "3/6 Security"
cat > /etc/ssh/sshd_config.d/00-cube.conf <<'EOF'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
EOF
# Not "sshd -T | grep -q": grep stops reading early, sshd fails, and so does the test.
SSHD=$(sshd -T) || { rm /etc/ssh/sshd_config.d/00-cube.conf; die "the SSH settings are not valid."; }
grep -qx 'passwordauthentication no' <<< "$SSHD" || { rm /etc/ssh/sshd_config.d/00-cube.conf; die "the SSH settings were not applied."; }
systemctl reload ssh 2>/dev/null || systemctl restart ssh

cat > /etc/nftables.conf <<'EOF'
#!/usr/sbin/nft -f
# Only SSH and cube.local are reachable, from the local network.
# To open a port: sudo cube-maintenance, then add a line next to "dport 22".
flush ruleset
table inet cube {
  chain input {
    type filter hook input priority filter; policy drop;
    iifname "lo" accept
    ct state established,related accept
    ct state invalid drop
    meta l4proto ipv6-icmp accept
    udp dport 68 accept
    ip6 saddr fe80::/10 udp dport 546 accept
    ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 169.254.0.0/16 } jump lan
    ip6 saddr { fe80::/10, fc00::/7 } jump lan
  }
  chain lan {
    tcp dport 22 accept
    udp dport 5353 accept
    icmp type echo-request accept
  }
  chain forward {
    type filter hook forward priority filter; policy drop;
  }
}
EOF
nft -c -f /etc/nftables.conf
systemctl enable -q nftables
systemctl restart nftables

cat > /etc/sysctl.d/90-cube.conf <<'EOF'
kernel.dmesg_restrict = 1
kernel.kptr_restrict = 2
kernel.unprivileged_bpf_disabled = 1
net.ipv4.conf.all.accept_redirects = 0
net.ipv4.conf.default.accept_redirects = 0
net.ipv6.conf.all.accept_redirects = 0
net.ipv6.conf.default.accept_redirects = 0
EOF

echo "4/6 Fewer services"
printf 'blacklist %s\n' bluetooth btbcm hci_uart > /etc/modprobe.d/cube.conf
# The logs already live in memory, and cube-maintenance replaces the automatic apt jobs.
for unit in bluetooth.service armbian-ramlog.service rsyslog.service \
  apt-daily.timer apt-daily-upgrade.timer man-db.timer e2scrub_all.timer dpkg-db-backup.timer; do
  systemctl disable -q --now "$unit" 2>/dev/null || true
  systemctl mask -q "$unit" 2>/dev/null || true
done
mkdir -p /etc/systemd/journald.conf.d
cat > /etc/systemd/journald.conf.d/cube.conf <<'EOF'
[Journal]
Storage=volatile
RuntimeMaxUse=16M
EOF
if [ -f /etc/default/armbian-zram-config ]; then
  sed -i 's/^#\? *ENABLED=.*/ENABLED=true/' /etc/default/armbian-zram-config
fi

cat > /usr/local/sbin/cube-led <<'EOF'
#!/bin/bash
# Green blinking: booting. Green: network up. Red: network lost, or never up after 3 minutes.
GREEN=/sys/class/leds/orangepi:green:pwr
RED=/sys/class/leds/orangepi:red:status
echo none > $GREEN/trigger
echo none > $RED/trigger
led() { echo "$1" > $GREEN/brightness; echo "$2" > $RED/brightness; }
online() { [ -n "$(ip -4 route show default 2>/dev/null | grep -v linkdown)" ]; }

while ! online && [ $SECONDS -lt 180 ]; do
  led 1 0; sleep 0.5
  led 0 0; sleep 0.5
done
misses=0
online || misses=3
while true; do
  if online; then misses=0; else misses=$((misses + 1)); fi
  if [ $misses -lt 3 ]; then led 1 0; else led 0 1; fi
  sleep 5
done
EOF
chmod 755 /usr/local/sbin/cube-led
cat > /etc/systemd/system/cube-led.service <<'EOF'
[Unit]
Description=Status LEDs of the cube
ConditionPathExists=/sys/class/leds/orangepi:green:pwr

[Service]
ExecStart=/usr/local/sbin/cube-led
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

echo "5/6 Updates"
cat > /usr/local/sbin/cube-maintenance <<'EOF'
#!/bin/bash
# The cube runs read-only. This tool opens it for changes, updates it and tries new kernels.
# The requests are kept in one sector of the card, read and cleared by /boot/boot.cmd:
# "CUBE", active slot (a/b), slot to try (a/b/-), writable boot (m/u/-), tries (0 = nothing to try).
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8
SECTOR=6144
SLOTS=/boot/cube
VAR=/var/lib/cube
APT=(apt-get -yq -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

die() { echo "ERROR: $*" >&2; exit 1; }
readonly_root() { [ "$(findmnt -no FSTYPE /)" = overlay ]; }
arg() { tr ' ' '\n' < /proc/cmdline | sed -n "s/^$1=//p" | tail -1; }
online() { [ -n "$(ip -4 route show default 2>/dev/null | grep -v linkdown)" ]; }
wait_for() { # seconds, command
  local end=$((SECONDS + $1)); shift
  until "$@"; do [ $SECONDS -lt $end ] || return 1; sleep 5; done
}
clock_ok() { [ "$(timedatectl show -p NTPSynchronized --value)" = yes ]; }
version() { cat "$SLOTS/$1/version" 2>/dev/null || true; }
other() { if [ "$1" = a ]; then echo b; else echo a; fi; }

root_device() { findmnt -no SOURCE /media/root-ro 2>/dev/null || findmnt -no SOURCE /; }
DISK=/dev/$(lsblk -ndo PKNAME "$(root_device)")
load_state() {
  STATE=$(dd if="$DISK" bs=512 skip=$SECTOR count=1 status=none | head -c 8 | tr '\0' '.')
  [[ $STATE =~ ^CUBE[ab][ab-][mu-][0-2]$ ]] || return 1
  ACTIVE=${STATE:4:1} TRIES=${STATE:7:1}
}
save_state() { # active, try, maintenance, tries
  printf 'CUBE%s%s%s%s' "$1" "$2" "$3" "$4" | dd of="$DISK" bs=512 seek=$SECTOR conv=sync,fsync,notrunc status=none
}

fill_slot() { # slot, kernel version, device tree
  local dir=$SLOTS/$1
  rm -rf "$dir"
  mkdir -p "$dir"
  cp "/boot/vmlinuz-$2" "$dir/Image"
  cp "$3" "$dir/board.dtb"
  mkimage -A arm64 -O linux -T ramdisk -C none -n uInitrd -d "/boot/initrd.img-$2" "$dir/uInitrd" > /dev/null
  echo "$2" > "$dir/version"
  sync
}
newest_kernel() { find /boot -maxdepth 1 -name 'vmlinuz-*-arm64' -printf '%f\n' | sed 's/^vmlinuz-//' | sort -V | tail -1; }
new_kernel() { # is the newest Debian kernel missing from both slots?
  local v; v=$(newest_kernel)
  [ -n "$v" ] && [ "$v" != "$(version a)" ] && [ "$v" != "$(version b)" ]
}
fix_link() { # Debian's kernels take over this link, which belongs to the Armbian one
  local v; v=$(basename "$(readlink -f /boot/Image)"); v=${v#vmlinuz-}
  [ ! -f "/boot/uInitrd-$v" ] || ln -sfn "uInitrd-$v" /boot/uInitrd
}
stage_kernel() { # prepare the newest kernel for one trial boot, then drop the unused ones
  fix_link
  new_kernel || return 0
  local v slot pkg; v=$(newest_kernel); slot=$(other "$ACTIVE")
  echo "Kernel $v will be tried at the next boot."
  save_state "$ACTIVE" - - 0
  fill_slot "$slot" "$v" "/usr/lib/linux-image-$v/allwinner/sun50i-h5-orangepi-zero-plus2.dtb"
  save_state "$ACTIVE" "$slot" - 1
  for pkg in $(dpkg-query -W -f '${db:Status-Status} ${Package}\n' 'linux-image-[0-9]*-arm64' | sed -n 's/^installed //p'); do
    v=${pkg#linux-image-}
    [ "$v" = "$(version a)" ] || [ "$v" = "$(version b)" ] || "${APT[@]}" purge "$pkg" || true
  done
}

set_root() { # kernel options of a normal boot, written in the boot script
  local b=${BOOT:-/boot}
  sed "s/^\( *setenv root overlayroot=\).*/\1$1/" "$b/boot.cmd" > "$b/boot.cmd.new"
  [ "$(grep -c "^ *setenv root overlayroot=$1\$" "$b/boot.cmd.new")" = 1 ] || die "unexpected boot script, nothing was changed."
  mkimage -C none -A arm64 -T script -n cube -d "$b/boot.cmd.new" "$b/boot.scr.new" > /dev/null
  sync
  mv "$b/boot.cmd.new" "$b/boot.cmd"
  mv "$b/boot.scr.new" "$b/boot.scr"
  sync
}

pending() { { apt-get -s upgrade --with-new-pkgs || echo "Inst broken"; } 2>/dev/null | awk '/^Inst /{ print $2, $3, $4 }' | sort; }

check() { # every night, except in maintenance mode
  readonly_root || [ "$(arg cube.rw)" = 1 ] || exit 0
  [ "$(arg cube.trial)" != 1 ] || [ "$TRIES" = 0 ] || exit 0 # trial still running
  if [ "$TRIES" = 1 ]; then
    echo "The last kernel did not start well, trying it once more."
    save_state "$ACTIVE" "$(other "$ACTIVE")" - 2
    systemctl reboot; exit 0
  fi
  local list=
  if [ ! -e $VAR/unfinished ] && ! new_kernel; then
    wait_for 300 clock_ok || true
    apt-get update -q
    list=$(pending)
    rm -rf /var/lib/apt/lists/* # these files are in memory
    # What the last run could not install must not restart the cube every night.
    if [ -z "$list" ] || [ "$list" = "$(cat $VAR/skipped 2>/dev/null)" ]; then echo "Up to date."; exit 0; fi
  fi
  echo "Restarting to install updates. $list"
  save_state "$ACTIVE" - u "$TRIES"
  systemctl reboot
}

update() { # writable system, started by check
  trap 'sync; systemctl reboot' EXIT
  touch $VAR/unfinished; sync
  wait_for 300 online
  wait_for 300 clock_ok || true
  dpkg --configure -a || true
  "${APT[@]}" -f install || true
  apt-get update -q
  "${APT[@]}" upgrade --with-new-pkgs || true
  apt-get clean
  pending > $VAR/skipped
  stage_kernel
  date '+%F %H:%M' > $VAR/last-update
  rm -f $VAR/unfinished
}

trial() { # first boot of a new kernel: keep it only if the network and SSH work
  if wait_for 600 online && wait_for 60 systemctl is-active -q ssh; then
    save_state "$(arg cube.slot)" - - 0
    echo "Kernel $(uname -r) works, it is now the default."
  else
    echo "No network with kernel $(uname -r), going back to the previous one."
    systemctl reboot
  fi
}

status() {
  local mode="read-only, changes are lost at reboot"
  readonly_root || mode="WRITABLE"
  [ "$(arg cube.rw)" != 1 ] || mode="WRITABLE, changes are kept. To go back: sudo cube-maintenance readonly"
  [ "$(arg overlayroot)" != tmpfs ] || readonly_root || mode="WRITABLE, but it should be read-only. Run setup-cube.sh again"
  [ "$(arg cube.maint)" != manual ] || mode="MAINTENANCE, finish with: sudo cube-maintenance end"
  [ "$(arg cube.maint)" != auto ] || mode="UPDATING, do not unplug, it will restart by itself"
  echo "System : $mode"
  echo "Kernel : $(uname -r)$([ -z "$(arg cube.trial)" ] || echo ' (first boot of this version)')"
  echo "Updated: $(cat $VAR/last-update 2>/dev/null || echo never)"
}

[ "${1:-start}" != status ] || { status; exit 0; }
[ "$(id -u)" = 0 ] || die "run with sudo."
load_state || die "the boot settings are missing. Run setup-cube.sh again."
case ${1:-start} in
  start)
    readonly_root || die "the system is already writable. When you are done: sudo cube-maintenance end"
    save_state "$ACTIVE" - m "$TRIES"
    echo "Restarting in maintenance mode. Reconnect in a minute, make your changes, then run: sudo cube-maintenance end"
    systemctl reboot ;;
  end)
    ! readonly_root || die "the system is already read-only."
    stage_kernel
    echo "Restarting in normal mode."
    systemctl reboot ;;
  writable|readonly)
    ! readonly_root || die "the system is read-only. Run first: sudo cube-maintenance"
    if [ "$1" = writable ]; then set_root "disabled cube.rw=1"; else set_root tmpfs; fi
    stage_kernel
    echo "Restarting, the system will be $1."
    systemctl reboot ;;
  check) check ;;
  boot)
    if [ "$(arg cube.maint)" = auto ]; then update
    elif [ "$(arg cube.trial)" = 1 ]; then trial; fi ;;
  install) # called by setup-cube.sh, $2 is the Armbian kernel version
    fill_slot a "$2" /boot/dtb/allwinner/sun50i-h5-orangepi-zero-plus2.dtb ;;
  *) die "usage: cube-maintenance [start|end|status|writable|readonly]" ;;
esac
EOF
chmod 755 /usr/local/sbin/cube-maintenance
cat > /etc/systemd/system/cube-boot.service <<'EOF'
[Unit]
Description=Install updates or validate a new kernel
After=network.target ssh.service

[Service]
Type=exec
ExecStart=/usr/local/sbin/cube-maintenance boot

[Install]
WantedBy=multi-user.target
EOF
cat > /etc/systemd/system/cube-update.service <<'EOF'
[Unit]
Description=Look for updates

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/cube-maintenance check
EOF
cat > /etc/systemd/system/cube-update.timer <<'EOF'
[Unit]
Description=Look for updates every night

[Timer]
OnCalendar=*-*-* 03:30
RandomizedDelaySec=1h

[Install]
WantedBy=timers.target
EOF
printf '#!/bin/sh\necho\n/usr/local/sbin/cube-maintenance status\n' > /etc/update-motd.d/99-cube
chmod 755 /etc/update-motd.d/99-cube
# The read-only root cannot be remounted, and does not need to be: skip it instead of reporting a failure.
mkdir -p /etc/systemd/system/systemd-remount-fs.service.d
printf '[Unit]\nConditionPathIsMountPoint=!/media/root-ro\n' > /etc/systemd/system/systemd-remount-fs.service.d/cube.conf
systemctl daemon-reload
systemctl enable -q cube-led cube-boot.service cube-update.timer
systemctl restart cube-led

echo "6/6 Debian kernel and read-only system"
# What the Debian kernel needs to find the card and light the LEDs is built into Armbian's.
for module in sunxi-mmc mmc_block fixed gpio-regulator ext4 overlay leds-gpio; do
  grep -qx "$module" /etc/initramfs-tools/modules || echo "$module" >> /etc/initramfs-tools/modules
done
echo leds-gpio > /etc/modules-load.d/cube.conf
# overlayroot calls grep at boot without depending on it: without busybox, the system stays writable.
"${APT[@]}" install busybox
echo BUSYBOX=y > /etc/initramfs-tools/conf.d/cube
"${APT[@]}" install overlayroot linux-image-arm64
chmod -x /etc/update-motd.d/97-overlayroot
update-initramfs -u -k all

mkdir -p /var/lib/cube
date '+%F %H:%M' > /var/lib/cube/last-update
ARMBIAN=$(basename "$(readlink -f /boot/Image)" | sed 's/^vmlinuz-//')
[ -f "/boot/uInitrd-$ARMBIAN" ] && [ -f "/boot/initrd.img-$ARMBIAN" ] || die "the Armbian kernel files were not found."
if ! dd if="$DISK" bs=512 skip=6144 count=1 status=none | head -c 4 | grep -q CUBE; then
  [ -z "$(dd if="$DISK" bs=512 skip=6144 count=1 status=none | tr -d '\0')" ] || die "the space for the boot settings is in use."
  printf 'CUBEa--0' | dd of="$DISK" bs=512 seek=6144 conv=sync,fsync,notrunc status=none
fi
# Start from the Armbian kernel, with the boot image just made. "end" then tries the Debian one again.
cube-maintenance install "$ARMBIAN"
printf 'CUBEa--0' | dd of="$DISK" bs=512 seek=6144 conv=sync,fsync,notrunc status=none
rm -rf /boot/cube/b
apt-get clean

echo
echo "Done. The name was $OLD, it will be $NAME."
echo "From now on, passwords are refused by SSH and the system is read-only."
echo "Restart with: sudo cube-maintenance end"
echo "Then connect with: ssh $LOGIN@$NAME.local"
