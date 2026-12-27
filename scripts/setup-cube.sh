#!/bin/bash
# Finish the setup of the R136 cube after the first boot: language, cube.local
# name, automatic security updates and status LEDs. Safe to run again.
# Usage: sudo bash setup-cube.sh [hostname]
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Run with sudo."; exit 1; }
grep -qai 'orangepi zero plus2\|orange pi zero plus2' /proc/device-tree/model || { echo "This is not the cube's board."; exit 1; }
NAME=${1:-cube}
[[ $NAME =~ ^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?$ ]] || { echo "Invalid hostname: $NAME"; exit 1; }
WANTED=$(. /etc/default/locale 2>/dev/null; echo "${LANG:-C.UTF-8}")
export DEBIAN_FRONTEND=noninteractive LC_ALL=C.UTF-8

echo "1/4 Packages"
# Bootloader, kernel and board packages stay as they are: an update could undo the boot fix.
mapfile -t BOOT < <(dpkg-query -W -f '${db:Status-Status} ${Package}\n' | sed -nE 's/^installed ((linux-(image|dtb|u-boot)|armbian-bsp)-.*)/\1/p')
[ ${#BOOT[@]} -eq 0 ] || apt-mark hold "${BOOT[@]}"
apt-get update -q
apt-get install -yq locales avahi-daemon unattended-upgrades

echo "2/4 Language: $WANTED"
if [[ $WANTED =~ ^[a-z]{2,3}_[A-Z]{2}\.UTF-8$ ]]; then
  grep -qx "$WANTED UTF-8" /etc/locale.gen || echo "$WANTED UTF-8" >> /etc/locale.gen
  locale-gen
fi

echo "3/4 Name and updates"
OLD=$(hostname)
hostnamectl set-hostname "$NAME"
if grep -q '^127\.0\.1\.1' /etc/hosts; then
  sed -i "s/^127\.0\.1\.1.*/127.0.1.1 $NAME/" /etc/hosts
else
  echo "127.0.1.1 $NAME" >> /etc/hosts
fi
systemctl enable -q avahi-daemon
systemctl restart avahi-daemon
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'EOF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
EOF

echo "4/4 LEDs"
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
systemctl daemon-reload
systemctl enable -q cube-led
systemctl restart cube-led

echo
echo "Done. The name was $OLD, it is now $NAME."
echo "Reboot with: sudo reboot"
echo "Then connect with: ssh ${SUDO_USER:-cube}@$NAME.local"
