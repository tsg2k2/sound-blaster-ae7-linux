#!/bin/bash
# ae7-dsp-distortion-test.sh [trials] - check for the DSP input misalignment (see README, Known issues).
# Plays a 1 kHz tone through the DSP path N times, records "What U Hear" during each
# and reports THD+N: clean is about -60 dB, the fault shows as about 0 dB with
# 64-frame blocks at wrong offsets; a rare single wrong sample shows as "click".
# No root needed; Direct Mode is switched off for the test and restored.
set -u
N=${1:-8}
. "$(dirname "$0")/ae7-common.sh"
T=$(mktemp -d)
old=$(amixer -c $CARD cget name="$DIRECT" | awk -F= '/: values/{print $2}')
trap 'amixer -c $CARD -q cset name="$DIRECT" $old; pw_restore; rm -rf $T' EXIT
pw_release
amixer -c $CARD -q cset name="$DIRECT" off
tone $T/t.wav 48000 2.5 -30
bad=0; clicks=0
for i in $(seq $N); do
	aplay -q -D hw:$CARD,0 $T/t.wav & p=$!; sleep 0.4
	arecord -q -D hw:$CARD,2 -f S16_LE -r 48000 -c 2 -d 2 $T/c.wav; wait $p
	r=$(python3 - $T/c.wav <<'PY'
import sys, numpy as np, wave
w = wave.open(sys.argv[1]); x = np.frombuffer(w.readframes(w.getnframes()), '<i2').reshape(-1, 2).astype(float) / 32768
x = x[4800:, 0]; f = np.abs(np.fft.rfft(x * np.hanning(len(x)))); hz = np.fft.rfftfreq(len(x), 1 / 48000)
k = np.argmax(f); fund = (f[max(k - 3, 0):k + 4] ** 2).sum(); thd = 10 * np.log10(max((f ** 2).sum() - fund, 1e-20) / fund)
# the misalignment is about 0 dB; -40..-20 dB is an isolated wrong sample (see README)
st = 'DISTORTED' if thd >= -20 or abs(hz[k] - 1000) >= 5 else 'click    ' if thd >= -40 else 'clean    '
print('%s THD+N %6.1f dB, strongest %5.0f Hz' % (st, thd, hz[k]))
PY
)
	echo "trial $i: $r"; case "$r" in DIST*) bad=$((bad+1));; click*) clicks=$((clicks+1));; esac
	sleep 0.3
done
echo "== $bad of $N distorted, $clicks with a click"
