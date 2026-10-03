#!/bin/bash
# ae7-direct-test.sh - listening test for Direct Mode (no root needed).
#   tools/ae7-direct-test.sh rates   show the rates/channels the PCM accepts with Direct Mode off and on
#   tools/ae7-direct-test.sh beeps   7 numbered 1 kHz beeps at -30 dBFS: 1 DSP, 2-6 Direct 48k 96k 44.1k 88.2k 192k, 7 DSP
# The card is taken from PipeWire during the test and given back afterwards;
# the Direct Mode switch is restored.
set -u
. "$(dirname "$0")/ae7-common.sh"
T=$(mktemp -d)
old=$(amixer -c $CARD cget name="$DIRECT" | awk -F= '/: values/{print $2}')
trap 'amixer -c $CARD -q cset name="$DIRECT" $old; pw_restore; rm -rf $T' EXIT
pw_release
case "${1:-}" in
rates)
	for m in off on; do
		amixer -c $CARD -q cset name="$DIRECT" $m; echo "== Direct Mode $m"
		aplay -D hw:$CARD,0 --dump-hw-params /dev/zero 2>&1 | grep -E '^(RATE|CHANNELS)'
	done;;
beeps)
	n=0
	for t in "off 48000" "on 48000" "on 96000" "on 44100" "on 88200" "on 192000" "off 48000"; do
		set -- $t; n=$((n+1))
		amixer -c $CARD -q cset name="$DIRECT" $1
		tone $T/t.wav $2 2 -30; aplay -q -D hw:$CARD,0 $T/t.wav
		echo "beep $n: Direct Mode $1, $2 Hz, aplay exit $?"; sleep 2
	done;;
*) sed -n 2,6p "$0"; exit 2;;
esac
