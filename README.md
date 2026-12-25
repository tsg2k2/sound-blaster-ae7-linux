# Sound Blaster AE-7 on Linux

Improved Linux support for the **Creative Sound Blaster AE-7** (PCI `1102:0010`,
subsystem `1102:0081`, CA0132 codec): a patched `snd-hda-codec-ca0132` driver
packaged for DKMS. Since 7.2.6.18 PipeWire/PulseAudio's stock profile handles
the card; no extra profile is needed.

Builds for Linux 7.2.x, 7.3.x and 7.4.x; tested on an AE-7 with Linux 7.2.6, 7.3.9 and
7.4.0.

## What you get

**Driver (DKMS, `dkms/`, patches in `patches/`, all CA0132 cards unless noted)**

| Change | Control / effect |
|---|---|
| On-card LED on/off (white LEDs, CA0113 GPIO 1) | `AE-7: LED Switch` |
| AE-7 names for the AE-5 style controls | `AE-7: Headphone Gain`, `AE-7: Sound Filter` |
| Hardware DAC attenuator, -89.5 to 0 dB in 0.5 dB steps (default -2 dB, as before) | `AE-7: DAC Playback Volume` |
| Speaker calibration per channel (FL FR C LFE RL RR) | `Speaker Calibration Playback Volume` (-20..+20 dB), `Speaker Calibration Invert Playback Switch`, `Speaker Calibration Delay` (0-15000) |
| Rear headphone jack reported as a headphone jack | `Headphone Jack` (was `Line Jack`) |
| Mic boost as a dB volume, limited to what the amplifier has (0-20 dB), both channels | `Mic Boost Capture Volume` (was a 0-30 dB enum `Mic Boost Capture Switch`) |
| The rear Mic-in/Line-in jack's **line mode** works: `Input Source` = `Line` turns the mic bias off and switches the DSP to line input (the old `Line In` item kept the jack in mic mode) | `Input Source` |
| Optical S/PDIF input capture | capture on the `CA0132 Digital` PCM (device 1) |
| `Input Source` no longer offers a front microphone the AE-7 does not have | `Input Source` |
| Effects (SBX) start **off**; the DSP always gets the mixer's current effect states and levels, also after resume (before, mixer and DSP disagreed) | `FX: ...` switches and levels |
| Effect level sliders, SVM level and bass redirection crossover no longer fail dB (TLV) reads | `FX: ... Volume`, `SVM Level Capture Volume`, `Bass Redirection Crossover` |
| Output volume limited to 0 dB (the +9 dB above it was DSP gain, which Direct Mode cannot apply) | `Master`, `Front Playback Volume` |
| **Direct Mode** (AE-7): stereo playback bypasses the DSP, bit-perfect, 44.1 to 192 kHz | `AE-7: Direct Mode Playback Switch` |

**Works with PipeWire's stock profile (since 7.2.6.18)**

- **Outputs:** the AE-7 has a volume and mute per output, the standard
  `Headphone` and `Front` (line out) controls, so the stock **Headphones** and
  **Line Out** ports work: the Headphones port follows the rear headphone jack
  and takes over while headphones are plugged in; Line Out is always offered
  (the line outs have no presence detection), so unplugging headphones goes
  back to it;
  the volume slider and mute act on the output in use, and choosing a port
  switches the card's relays. The card's own selector is `AE-7: Output Select`
  (it was `Output Select`, which PipeWire's stock paths map into every port).
- **Inputs:** standard source names, so the stock **Microphone** and
  **Line In** ports drive `Input Source`: the rear Mic-in/Line-in jack in mic
  mode (mic bias on, boost available) or line mode (no bias, no boost), as
  Creative's "software selectable" jack.
- **Surround:** the analog surround profiles need Direct Mode off (Direct Mode
  is stereo only; restart PipeWire after switching so they appear). Set the
  DSP's speaker layout to match with `Surround Channel Config` (alsamixer).
- **Dolby Digital to a receiver:** "Digital Surround 5.1 (IEC958/AC3)" encodes
  5.1 for the optical output, like Creative's Dolby Digital Live, with the ALSA
  a52 plugin (`libasound2-plugins`).

Versions up to 7.2.6.17 shipped a card profile in `pipewire/`; `install.sh`
removes it.

## Requirements

- A **7.2.x, 7.3.x or 7.4.x** kernel with its headers (`/lib/modules/$(uname -r)/build`).
  `dkms/ca0132.c` is v7.4's driver with the same changes as `patches/`. The
  patches themselves are based on the newer ALSA `for-next`, so two hunks
  need their context adjusted to apply to v7.4. The driver also needs five
  private HDA headers that kernel header packages don't ship; `dkms/hdr-<series>/` holds a copy per kernel series
  (7.2 uses the 7.3 copies), so the DKMS package only builds for those
  kernels and others keep their stock driver. To add a newer series, run
  `tools/ae7-check-headers.sh v7.X.Y`: it compares the newest copies with
  that kernel's headers and test-builds against it when its headers are
  installed; then copy the headers to `dkms/hdr-7.X/`. For other kernel versions you can also apply
  `patches/` to that kernel's `sound/hda/codecs/ca0132.c`.
- `dkms`.
- Secure Boot: DKMS signs the module with its enrolled MOK key, as for other
  DKMS modules (e.g. NVIDIA).

## Install

```sh
git clone https://github.com/tsg2k2/sound-blaster-ae7-linux
cd sound-blaster-ae7-linux
sudo ./install.sh
systemctl --user restart wireplumber pipewire pipewire-pulse
```

`install.sh` builds and installs the driver with DKMS, removes the card
profile of older versions, and reloads the driver without a reboot. Option:
`--no-reload`. DKMS normally uses the system `gcc`; the installer picks one
matching the kernel's compiler when available, or use `sudo CC=gcc-14 ./install.sh`.

The reload refuses to run while a program other than PipeWire has the sound
card open (removing a card waits for every open handle); close it and retry.

## Check

```sh
tools/ae7-verify.sh
```

Runs without root, changes settings only temporarily and plays no sound. It
checks the driver version, the controls, the headphone jack and routing, the
mic amplifier and the S/PDIF input.

Listening and measuring tools (no root; they take the card from PipeWire
while running and give it back): `tools/ae7-direct-test.sh` (Direct Mode
rates and beeps), `tools/ae7-dsp-distortion-test.sh` and
`tools/ae7-dsp-mic-crosscheck.sh` (see Known issues).

## Useful commands

```sh
amixer -c <card> cset name='AE-7: Output Select' Headphone  # outside PipeWire
amixer -c <card> cset name='AE-7: Headphone Gain' 2      # High, for 150-600 ohm headphones
amixer -c <card> cset name='AE-7: LED Switch' off
alsamixer -c <card>                                      # F5 shows every control
```

The desktop sound settings only show PipeWire's volume and ports; the card's
own controls are in `alsamixer` or a mixer such as QasMixer.

## DSP firmware

Linux normally loads the generic `ctefx.bin` from linux-firmware. Since
7.2.6.15 the driver loads `ctefx-desktop.bin` instead when it exists, as it
does for the Sound Blaster Z and AE-5. The file ships in Creative's AE-7
driver package (as part of `CtxHda.sys`). It is Creative's and not included
here; extract it from your own copy:

```sh
tools/ae7-extract-dsp-firmware.sh /path/to/CtxHda.sys          # writes ctefx-desktop.bin
sudo tools/ae7-extract-dsp-firmware.sh /path/to/CtxHda.sys --install
```

The kernel log says which firmware was loaded ("using DSP firmware
ctefx-desktop.bin"). Playback in both modes, capture and the effects were
tested with it; without the file the driver works as before.

## Direct Mode

Direct Mode sends stereo playback straight to the DAC and bypasses the DSP:

```sh
amixer -c <card> cset name='AE-7: Direct Mode Playback Switch' on
sudo alsactl store      # keep it across reboots
```

- Rates 44.1, 48, 88.2, 96 and 192 kHz with 2 channels. The DAC clocks are
  switched per stream (44.1 kHz family on its own PLL). With Direct Mode off,
  playback is limited to 96 kHz, the DSP's rate.
- The DSP is out of the path, so effects, speaker calibration, bass
  management and 5.1 do not apply. The volume (`Master`, which PipeWire uses)
  and mute are applied by the DAC's attenuator instead, so the volume goes
  up to 0 dB (in both modes, so the range is the same).
- The switch works while audio plays: the running stream is moved over at
  once if its format fits the new mode (stereo for Direct Mode, up to 96 kHz
  for the DSP), otherwise it returns `EBUSY`.
- While it is on, the DSP-only controls (effects, EQ, speaker configuration
  and calibration, bass redirection) have no effect but keep their values,
  and they can still be changed. (Up to 7.3.26 they were marked inactive,
  which made `alsactl` skip them when restoring the saved state at boot.)
- PipeWire reads the allowed rates and channels when it starts, so after
  switching, restart it if you use a profile other than stereo.
- "What U Hear" records nothing in Direct Mode.
- 384 kHz would need two stereo frames packed into one 4-channel 192 kHz
  frame, which needs an HDA core change; it is not supported.

`tools/ae7-direct-test.sh beeps` plays numbered test beeps at every rate.

## Known issues

**The microphone works in Direct Mode (since 7.2.6.12).** Creative's
documentation says the mic does not work in Direct Mode, and early builds of
this driver seemed to confirm it: recordings came out pitch-shifted and full
of junk while Direct Mode played. That was most likely a bug in those builds:
the chip counts stream enables, and Direct Mode's copy stream into the DSP
was enabled more often than disabled, so it kept running and fed the DSP's
inputs (fixed in 7.2.6.12). Raising that count on purpose breaks the mic
again (in both modes, while the original failure showed in Direct Mode
only). Measured with the card's mic against an independent USB mic, the mic
records a 1 kHz tone at 1000.0 Hz with the same noise in Direct Mode at 44.1
to 192 kHz as with the DSP, through PipeWire too, and while Direct Mode is
switched during a recording.

**Distortion through the DSP (Direct Mode off): fixed in 7.2.6.13.** Up to
7.2.6.12, and with the stock driver, most stream starts through the DSP came
out misaligned: audio reached the DSP in 64-frame (1.33 ms) blocks at wrong
offsets, in a pattern repeating every 3 blocks, which sounds rough/buzzy
with a low undertone, for the life of the stream (about 4 in 5 starts,
through PipeWire as well). The driver now restarts the chip streams into and
out of the DSP before every playback start, which aligns them, and gives the
first stream after a driver load a re-alignment once it runs (a few frames
of that stream are dropped). 0 of 150 starts distorted since, including
from fresh loads and when Direct Mode is switched off under a running
stream. `tools/ae7-dsp-distortion-test.sh` measures it through "What U
Hear"; `tools/ae7-dsp-mic-crosscheck.sh` measures the card's own output with
the microphone (headphones on the mic) against Direct Mode as the control,
which is how the fix was verified.

**Noise through the DSP with 32-bit or 44.1 kHz audio: fixed in 7.3.26.**
From 7.2.6.13 to 7.3.25, with Direct Mode off, a stream whose format differed
from the first one after the DSP setup came out wrong: the right channel
full of harsh harmonics for 32-bit audio (PipeWire's default) after a 16-bit
start, or the reverse, and garbled audio at 44.1/88.2 kHz after a 48 kHz
start. The chip keeps the format of the priming step that the alignment fix
needs; the driver now repeats that step whenever the format changes.

**Rare single-sample errors in "What U Hear".** About once a minute one
sample of the "What U Hear" recording is wrong, in both modes. In Direct Mode
the headphone output does not pass through the DSP, so at least there it is
on the DSP/capture side; whether it reaches the DAC with the DSP in the path
needs a loopback cable to tell. `ae7-dsp-distortion-test.sh` reports these as
"click" and does not count them as the misalignment.

**Pops when the card goes idle: addressed in 7.2.6.14.** Linux powered the
codec down (D3) about a second after each playback stream closed, stopping
the chip's clocks and the DAC's serial link, and powered it up again for the
next sound. That is the usual cause of a pop a few seconds after a sound
ends. The driver now keeps the AE-7 powered while it is loaded.

**Saved mixer state overrides the defaults.** The system restores the saved
mixer state (`/var/lib/alsa/asound.state`) whenever the card appears, so
settings saved with the stock driver (effects on, for example) come back after
installing this one. Set the controls once and run `sudo alsactl store`. Booting a kernel the
package doesn't build for (so the stock driver runs) and shutting down saves
the state without the AE-7 controls, so they come back at their defaults;
set them again and store.
With effects on, "What U Hear" showed a self-sustained low tone with nothing
playing that followed the X-Bass crossover setting (66 Hz at the default).

## Audio Control Module

The AE-7's control module (the knob) plugs into the card's **Mic-in** and
**Headphone-out** jacks with its cable; plug headphones into the module. The
knob is analog and needs no driver support. With the module connected the
card sees the headphone jack as always plugged.

## Not verified yet

- S/PDIF input with an actual optical source (the capture opens; no data without a signal).
- Audible effect of speaker calibration, DAC volume and filters, and the 5.1
  channel order: "What U Hear" is tapped before that processing, so these need
  a loopback cable or speakers.

## Uninstall

```sh
sudo ./uninstall.sh
```

## Upstream

`patches/` is a `git format-patch` series against the ALSA tree
(`tiwai/sound.git` `for-next`, base commit in each patch) intended for the
linux-sound list: 11 patches, each building on its own and clean under
`checkpatch.pl --strict` except for the `Assisted-by:` tag, which the kernel
dropped in October 2026; fixes first where possible, then the AE-7 features.
The commits carry the sender's `Signed-off-by:` and an `Assisted-by:` tag.
Not submitted yet.

## How this was made

The driver changes were developed with an AI coding assistant (Claude), which
wrote most of the code, the commit messages and the test scripts, and ran the
measurements on the author's AE-7. Every change was reviewed and tested on
real hardware by the author, who answers for all of it. The kernel patches
carry an `Assisted-by:` tag, and the series' cover letter describes the tool
use, as the kernel's
[guidelines for tool-generated content](https://docs.kernel.org/process/generated-content.html)
ask.

## Testing on other cards

The changes were tested on one AE-7 only. Patches 1-3 (control TLV fix,
initial effect state, speaker calibration) also affect the Sound Blaster Z,
ZxR, Recon3D and AE-5. Reports from those cards, and from other AE-7
owners, are very welcome: please open an issue with the "Test report"
template.

## License

GPL-2.0, like the Linux driver it is based on (see `LICENSE`).
