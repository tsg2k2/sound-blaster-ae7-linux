# Shared helpers for the AE-7 test tools (sourced, not run).
# Sets CARD (ALSA card number), PWCARD (PipeWire card name) and PWSINK.
CARD=""
for c in /sys/class/sound/card*; do
	d=$(readlink -f $c/device)
	[ "$(cat $d/vendor 2>/dev/null)" = 0x1102 ] && [ "$(cat $d/subsystem_device 2>/dev/null)" = 0x0081 ] \
		&& { CARD=${c##*card}; break; }
done
[ -n "$CARD" ] || { echo "Sound Blaster AE-7 not found"; exit 1; }
PWCARD=$(pactl list cards 2>/dev/null | awk -v n="\"$CARD\"" '/^\tName: /{name=$2} /alsa.card = /{if ($3 == n) {print name; exit}}')
DIRECT='AE-7: Direct Mode Playback Switch'
PROFILE_SAVE=""

# Take the card away from PipeWire so the tools can use hw:$CARD,*.
pw_release() {
	[ -n "$PWCARD" ] || return 0
	PROFILE_SAVE=$(pactl list cards | awk -v c="Name: $PWCARD" '$0 ~ c {p=1} p && /Active Profile/ {sub(/.*Active Profile: /, ""); print; exit}')
	pactl set-card-profile "$PWCARD" off; sleep 0.5
}
pw_restore() {
	[ -n "$PWCARD" ] && [ -n "$PROFILE_SAVE" ] || return 0
	pactl set-card-profile "$PWCARD" "$PROFILE_SAVE"
}
# tone <file> <rate> <seconds> <dBFS>: stereo 16-bit 1 kHz sine with short fades
tone() {
	python3 - "$@" <<'PY'
import sys, numpy as np, wave
f, r, sec, db = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
n = int(r * sec); t = np.arange(n) / r
a = 10 ** (db / 20) * np.sin(2 * np.pi * 1000 * t) * np.minimum(1, np.minimum(np.arange(n), n - np.arange(n)) / (r / 100))
w = wave.open(f, 'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(r)
w.writeframes((np.stack([a, a], 1) * 32767).astype('<i2').tobytes()); w.close()
PY
}
