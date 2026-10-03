#!/bin/bash
# uninstall.sh - remove the DKMS driver (and a PipeWire card profile installed by
# versions up to 7.2.6.17). Run with sudo.
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
cd "$(dirname "$0")"
PKG=$(sed -n 's/^PACKAGE_NAME="\(.*\)"/\1/p' dkms/dkms.conf)
for old in $(dkms status "$PKG" 2>/dev/null | sed -n "s|^$PKG/\([^,]*\),.*|\1|p" | sort -u); do
	dkms remove "$PKG/$old" --all || true
	rm -rf "/usr/src/$PKG-$old"
done
M=/usr/share/alsa-card-profile/mixer
rm -f $M/paths/sound-blaster-ae7-*.conf $M/profile-sets/sound-blaster-ae7.conf /etc/udev/rules.d/91-sound-blaster-ae7.rules
udevadm control --reload
udevadm trigger --subsystem-match=sound --action=change
echo "Removed. Reboot (or run tools/ae7-reload.sh) to go back to the stock driver,"
echo "and restart PipeWire as your user: systemctl --user restart wireplumber pipewire pipewire-pulse"
