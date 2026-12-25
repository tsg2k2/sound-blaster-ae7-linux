#!/bin/bash
# install.sh - install the patched ca0132 driver (DKMS) for the Sound Blaster
# AE-7. Run with sudo. Since 7.2.6.18 PipeWire's stock profile handles the card;
# a card profile installed by older versions is removed.
#
#   sudo ./install.sh                 install, reload now
#   sudo ./install.sh --no-reload     load the new driver at next boot
#   sudo CC=gcc-14 ./install.sh       force the compiler used by DKMS
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
cd "$(dirname "$0")"
RELOAD=1
for a in "$@"; do
	case "$a" in
	--no-pipewire) ;;	# accepted for compatibility
	--no-reload) RELOAD=0;;
	*) echo "unknown option: $a"; exit 2;;
	esac
done

PKG=$(sed -n 's/^PACKAGE_NAME="\(.*\)"/\1/p' dkms/dkms.conf)
VER=$(sed -n 's/^PACKAGE_VERSION="\(.*\)"/\1/p' dkms/dkms.conf)
KVER=$(uname -r)

command -v dkms >/dev/null || { echo "dkms is not installed (e.g. apt install dkms)"; exit 1; }
[ -e /lib/modules/$KVER/build ] || { echo "kernel headers for $KVER are missing"; exit 1; }
case "$KVER" in 7.[234].*) ;; *) echo "note: this package only builds for 7.2.x, 7.3.x and 7.4.x kernels (running $KVER)";; esac

# Pick a compiler close to the one the kernel was built with.
if [ -z "${CC:-}" ]; then
	ktext=$(sed -n 's/^CONFIG_CC_VERSION_TEXT="\(.*\)"/\1/p' /lib/modules/$KVER/build/.config 2>/dev/null)
	kmaj=$(echo "$ktext" | grep -o 'gcc-[0-9]*' | head -1 | cut -d- -f2)
	[ -n "$kmaj" ] || kmaj=$(echo "$ktext" | grep -o ') [0-9]*' | head -1 | tr -dc 0-9)
	if [ -n "$kmaj" ] && command -v gcc-$kmaj >/dev/null; then
		CC=gcc-$kmaj
	elif [ -n "$kmaj" ]; then
		for v in $(ls /usr/bin | sed -n 's/^gcc-\([0-9][0-9]*\)$/\1/p' | sort -rn); do
			[ "$v" -le "$kmaj" ] && { CC=gcc-$v; break; }
		done
	fi
fi
echo "compiler: ${CC:-default gcc} (kernel built with: ${ktext:-unknown})"

# Replace any installed version.
for old in $(dkms status "$PKG" 2>/dev/null | sed -n "s|^$PKG/\([^,]*\),.*|\1|p" | sort -u); do
	dkms remove "$PKG/$old" --all || true
	rm -rf "/usr/src/$PKG-$old"
done
rm -rf "/usr/src/$PKG-$VER"
cp -r dkms "/usr/src/$PKG-$VER"
[ -n "${CC:-}" ] && sed -i "s|^MAKE\[0\]=\"make |MAKE[0]=\"make CC=$CC |" "/usr/src/$PKG-$VER/dkms.conf"
dkms install "$PKG/$VER"

# Remove the card profile of driver versions up to 7.2.6.17: it used the
# "Output Select" control, which is "AE-7: Output Select" now.
M=/usr/share/alsa-card-profile/mixer
if [ -e /etc/udev/rules.d/91-sound-blaster-ae7.rules ] || [ -e $M/profile-sets/sound-blaster-ae7.conf ]; then
	rm -f $M/paths/sound-blaster-ae7-*.conf $M/profile-sets/sound-blaster-ae7.conf /etc/udev/rules.d/91-sound-blaster-ae7.rules
	udevadm control --reload
	udevadm trigger --subsystem-match=sound --action=change
	echo "removed the old AE-7 PipeWire profile; restart PipeWire as your user:"
	echo "  systemctl --user restart wireplumber pipewire pipewire-pulse"
fi

if [ $RELOAD = 1 ]; then
	./tools/ae7-reload.sh || echo "reload failed; the new driver will be used after a reboot"
fi
echo "done"
