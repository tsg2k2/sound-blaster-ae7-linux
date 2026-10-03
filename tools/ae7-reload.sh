#!/bin/bash
# ae7-reload.sh - reload the ca0132 driver for the Sound Blaster AE-7 without
# rebooting, e.g. after installing a new DKMS version. Run with sudo.
set -e
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }
DEV=""
for d in /sys/bus/pci/devices/*; do
	[ "$(cat $d/vendor 2>/dev/null)" = 0x1102 ] && [ "$(cat $d/subsystem_device 2>/dev/null)" = 0x0081 ] \
		&& [ "$(cat $d/class 2>/dev/null)" = 0x040300 ] && { DEV=$(basename $d); break; }
done
[ -n "$DEV" ] || { echo "Sound Blaster AE-7 not found"; exit 1; }

N=$(ls -d /sys/bus/pci/devices/$DEV/sound/card* 2>/dev/null | head -1 | sed 's/.*card//')
if [ -n "$N" ]; then
	# Removing the card waits until every open handle is closed. PipeWire
	# lets go by itself; anything else would make the unbind hang.
	holders=$(for f in /proc/[0-9]*/fd/*; do
		l=$(readlink "$f" 2>/dev/null) || continue
		case "$l" in /dev/snd/*C$N|/dev/snd/*C${N}D*)
			p=${f#/proc/}; p=${p%%/*}; c=$(cat /proc/$p/comm 2>/dev/null)
			case "$c" in pipewire*|wireplumber) ;; *) echo "$p $c";; esac;;
		esac
	done | sort -u)
	if [ -n "$holders" ]; then
		echo "These programs have the sound card open; close them first:"
		echo "$holders"
		exit 1
	fi
fi

echo "reloading driver for $DEV"
[ -e /sys/bus/pci/drivers/snd_hda_intel/$DEV ] && echo "$DEV" > /sys/bus/pci/drivers/snd_hda_intel/unbind
modprobe -r snd_hda_codec_ca0132 || true
modprobe snd_hda_codec_ca0132
echo "$DEV" > /sys/bus/pci/drivers/snd_hda_intel/bind
sleep 3
echo "loaded: $(modinfo -n snd_hda_codec_ca0132)"
echo "If the output moved to another device, restart PipeWire as your user:"
echo "  systemctl --user restart wireplumber pipewire pipewire-pulse"
