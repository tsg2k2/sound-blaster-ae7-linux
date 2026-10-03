#!/bin/bash
# ae7-dsp-mic-crosscheck.sh [trials] [dBFS] - is the "DSP input misalignment" real, or an
# artifact of the What U Hear capture used to measure it?
#
# Plays a 1 kHz tone N times in Direct Mode (known clean: the control) and N times through
# the DSP. Each trial records the microphone (hw:N,0, the ACM mic with the headphones on it)
# and, in DSP mode, also "What U Hear" (hw:N,2). The DSP fault repeats every 192 frames, so it
# shows as a comb of lines at multiples of 250 Hz; the metric is the energy in those lines
# (250..5000 Hz, 1000 Hz excluded) relative to the 1 kHz tone, which ignores broadband noise.
#   DSP-mode mic comb about the same as Direct-mode mic comb -> the DAC output is clean, the
#     fault is in the What U Hear path only
#   DSP-mode mic comb far above the Direct-mode control    -> real playback distortion
# No root needed. Direct Mode, Input Source and Mic Boost are restored afterwards.
# Default level -35 dBFS with 20 dB mic boost (keep it low at night).
set -u
N=${1:-8}
DB=${2:--35}
. "$(dirname "$0")/ae7-common.sh"
T=$(mktemp -d)
ctl() { amixer -c "$CARD" "$@"; }
getv() { ctl cget name="$1" | awk -F= '/: values/{print $2}'; }
old=$(getv "$DIRECT"); oldsrc=$(getv 'Input Source'); oldboost=$(getv 'Mic Boost Capture Volume')
trap 'ctl -q cset name="$DIRECT" "$old"; ctl -q cset name="Input Source" "$oldsrc"; ctl -q cset name="Mic Boost Capture Volume" "$oldboost"; pw_restore; rm -rf "$T"' EXIT
pw_release
ctl -q cset name='Input Source' Microphone
ctl -q cset name='Mic Boost Capture Volume' 2
tone "$T/t.wav" 48000 3 "$DB"

measure() {  # measure <wav> <label>
	python3 - "$1" "$2" <<'PY'
import sys, numpy as np, wave
w = wave.open(sys.argv[1]); x = np.frombuffer(w.readframes(w.getnframes()), '<i2').reshape(-1, 2).astype(float) / 32768
x = x[9600:, 0]; n = len(x); f = np.abs(np.fft.rfft(x * np.hanning(n))) / n * 4; hz = np.fft.rfftfreq(n, 1 / 48000)
res = 48000 / n
def line(fr):
    k = int(round(fr / res)); return (f[k - 2:k + 3] ** 2).sum()
fund = line(1000)
comb = sum(line(k * 250) for k in range(1, 21) if k != 4)
floor = np.median(f[(hz > 200) & (hz < 5000)] ** 2) * 5 * 19   # same bandwidth as the comb, from the noise floor
dB = lambda v: 10 * np.log10(max(v, 1e-20))
print('%-4s tone %6.1f dBFS, comb %6.1f dB re tone, floor %6.1f dB re tone' % (sys.argv[2], dB(fund) / 1 if False else 20 * np.log10(max(np.sqrt(fund), 1e-9)), dB(comb) - dB(fund), dB(floor) - dB(fund)))
PY
}

run_trials() {  # run_trials <mode-label> <also-wuh:0/1>
	for i in $(seq "$N"); do
		aplay -q -D "hw:$CARD,0" "$T/t.wav" & p=$!; sleep 0.5
		if [ "$2" = 1 ]; then arecord -q -D "hw:$CARD,2" -f S16_LE -r 48000 -c 2 -d 2 "$T/wuh.wav" & q=$!; fi
		arecord -q -D "hw:$CARD,0" -f S16_LE -r 48000 -c 2 -d 2 "$T/mic.wav"
		[ "$2" = 1 ] && wait $q; wait $p
		printf '%s trial %2d: %s\n' "$1" "$i" "$(measure "$T/mic.wav" mic)"
		[ "$2" = 1 ] && printf '%s           %s\n' "$1" "$(measure "$T/wuh.wav" WUH)"
		sleep 0.3
	done
}

if [ -z "${NOCTRL:-}" ]; then
echo "== control: Direct Mode (clean playback), mic only"
ctl -q cset name="$DIRECT" on
run_trials direct 0
fi
echo "== test: DSP mode, mic and What U Hear"
ctl -q cset name="$DIRECT" off
run_trials dsp 1
exit 0
