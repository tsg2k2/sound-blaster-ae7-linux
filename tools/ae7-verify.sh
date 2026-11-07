#!/bin/bash
# ae7-verify.sh - check the patched snd-hda-codec-ca0132 on the AE-7 (no root needed).
# Only changes settings temporarily and restores them. Plays nothing.
#
# Not testable here: speaker calibration, DAC volume and surround channel
# order act after the "What U Hear" tap, so they need a physical loopback
# cable (output jack -> mic/line-in) or ears.
set -u
CARD=""
for c in /sys/class/sound/card*; do
	d=$(readlink -f $c/device)
	[ "$(cat $d/vendor 2>/dev/null)" = 0x1102 ] && [ "$(cat $d/subsystem_device 2>/dev/null)" = 0x0081 ] && { CARD=${c##*card}; break; }
done
[ -n "$CARD" ] || { echo "Sound Blaster AE-7 not found"; exit 1; }
CODEC=$(ls /proc/asound/card$CARD/codec#* | head -1)
pass=0; fail=0
ok()   { echo "  PASS  $*"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $*"; fail=$((fail+1)); }
ctl()  { amixer -c "$CARD" "$@"; }
get()  { ctl cget name="$1" 2>/dev/null | awk -F= '/: values/{print $2}'; }
has()  { ctl cget name="$1" >/dev/null 2>&1; }
pinout() { awk -v n="Node $1" '$0 ~ "^"n" "{p=1} p&&/Pin-ctls:/{print ($0 ~ /OUT/)?"OUT":"off"; exit}' "$CODEC"; }
ampin()  { awk -v n="Node $1" '$0 ~ "^"n" "{p=1} p&&/Amp-In vals/{gsub(/.*\[|\].*/,""); print; exit}' "$CODEC"; }

echo "card=$CARD module=$(modinfo -n snd_hda_codec_ca0132)"
case "$(modinfo -n snd_hda_codec_ca0132)" in *updates/dkms*) ok "patched driver loaded";; *) bad "stock driver loaded";; esac

echo "== controls"
for n in 'AE-7: LED Switch' 'AE-7: Headphone Gain' 'AE-7: Sound Filter' 'AE-7: DAC Playback Volume' \
         'Speaker Calibration Playback Volume' 'Speaker Calibration Invert Playback Switch' \
         'Speaker Calibration Delay' 'Mic Boost Capture Volume'; do
	has "$n" && ok "$n = $(get "$n")" || bad "$n missing"
done
for n in 'AE-5: Headphone Gain' 'AE-5: Sound Filter' 'Mic Boost Capture Switch'; do
	has "$n" && bad "old control still present: $n" || ok "old control gone: $n"
done
n=$(ctl cget name='Input Source' | grep -c 'Item #'); [ "$n" = 2 ] && ok "Input Source has 2 items" || bad "Input Source has $n items"

echo "== headphone jack (expects headphones or the Audio Control Module in the rear headphone jack)"
hj=$(ctl cget iface=CARD,name='Headphone Jack' 2>/dev/null | awk -F= '/: values/{print $2}')
[ "$hj" = on ] && ok "Headphone Jack = on" || bad "Headphone Jack = '${hj:-missing}'"
ctl cget iface=CARD,name='Line Jack' >/dev/null 2>&1 && bad "'Line Jack' still present" || ok "'Line Jack' gone"
[ "$(get 'AE-7: Output Select')" = 1 ] && [ "$(pinout 0x11)" = OUT ] && [ "$(pinout 0x0b)" = off ] \
	&& ok "headphone output active (pin 0x11 OUT, line out off)" || bad "routing: outsel=$(get 'AE-7: Output Select') 0x11=$(pinout 0x11) 0x0b=$(pinout 0x0b)"
av=$(pw-dump 2>/dev/null | python3 -c "
import json,sys
for o in json.load(sys.stdin):
    p=o.get('info',{}).get('props',{})
    if o.get('type')=='PipeWire:Interface:Device' and str(p.get('api.alsa.card',''))=='$CARD':
        for r in o['info']['params'].get('EnumRoute',[]):
            if r.get('name')=='sound-blaster-ae7-output-headphones': print(r.get('available'))
")
[ "$av" = yes ] && ok "PipeWire headphones port available" || echo "  INFO  PipeWire headphones port availability: '${av:-no AE-7 profile}'"

echo "== mic boost (hardware amp on pin 0x12)"
if has 'Mic Boost Capture Volume'; then
	rng=$(ctl cget name='Mic Boost Capture Volume' | grep -o 'max=[0-9]*'); db=$(ctl cget name='Mic Boost Capture Volume' | grep -o 'dBscale-min=[^,]*,step=[^,]*')
	[ "$rng" = max=2 ] && ok "range 0..2 ($db)" || bad "range $rng ($db)"
	oldsrc=$(get 'Input Source'); oldb=$(get 'Mic Boost Capture Volume')
	ctl -q cset name='Input Source' 0
	for v in 0 1 2; do
		ctl -q cset name='Mic Boost Capture Volume' $v; a=$(ampin 0x12)
		[ "$a" = "0x0$v 0x0$v" ] && ok "boost $v -> amp [$a]" || bad "boost $v -> amp [$a]"
	done
	ctl -q cset name='Mic Boost Capture Volume' "$oldb"; ctl -q cset name='Input Source' "$oldsrc"
fi

echo "== S/PDIF input"
arecord -l | grep -q "card $CARD:.*device 1" && ok "capture device 1 listed" || bad "no capture device 1"
e=$(arecord -q -D "hw:$CARD,1" -f S16_LE -r 48000 -c 2 -d 1 /dev/null 2>&1)
case "$e" in
	"") ok "capture delivers data";;
	*"Input/output error"*) echo "  INFO  capture opens but no data (expected without an optical source; untested with signal)";;
	*) bad "capture: $e";;
esac

echo "== LED (look at the card)"
old=$(get 'AE-7: LED Switch'); ctl -q cset name='AE-7: LED Switch' off; sleep 1; ctl -q cset name='AE-7: LED Switch' "$old"
ok "toggled LED off for 1 s and back to $old"

echo "== result: $pass passed, $fail failed"
