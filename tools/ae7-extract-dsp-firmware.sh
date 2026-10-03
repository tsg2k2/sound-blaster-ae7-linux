#!/bin/bash
# ae7-extract-dsp-firmware.sh <path to CtxHda.sys> [--install]
# Extracts Creative's desktop DSP firmware from CtxHda.sys, a file in Creative's Sound
# Blaster AE-7 driver package, and writes it as ctefx-desktop.bin. With
# --install (as root) it copies it to /lib/firmware, where the driver (7.2.6.15 and later)
# loads it instead of the generic ctefx.bin. The firmware is Creative's; it is not
# redistributed here, extract it from your own copy of their driver.
#   Driver package:      unpack Creative's installer; CtxHda.sys is in its driver folder
# Tested with CtxHda.sys 6.0.105.65 (Nov 2022).
set -eu
SRC=${1:?usage: ae7-extract-dsp-firmware.sh <CtxHda.sys> [--install]}
OUT=ctefx-desktop.bin
python3 - "$SRC" "$OUT" <<'PY'
import sys, struct
d = open(sys.argv[1], 'rb').read()
MAGIC, CHIP_MAGIC = 0x4c46584d, 0xffffff01
found = []
i = d.find(struct.pack('<I', MAGIC))
while i >= 0:
    if i + 8 <= len(d) and struct.unpack_from('<I', d, i + 4)[0] == CHIP_MAGIC:
        p = i                                   # walk segments: {magic, chip_addr, count, data[count]}
        while p + 12 <= len(d) and struct.unpack_from('<I', d, p)[0] == MAGIC:
            cnt = struct.unpack_from('<I', d, p + 8)[0]
            p += 12 + 4 * cnt
            if cnt == 0:                        # last segment
                found.append((i, p - i))
                break
    i = d.find(struct.pack('<I', MAGIC), i + 1)
if not found:
    sys.exit('no DSP image found in %s' % sys.argv[1])
off, size = max(found, key=lambda f: f[1])
open(sys.argv[2], 'wb').write(d[off:off + size])
print('extracted %d bytes from offset 0x%x to %s' % (size, off, sys.argv[2]))
PY
md5sum "$OUT"
echo "(6.0.105.65 gives 85c8f2b47180cd6623a2b0e8b8911fe0)"
if [ "${2:-}" = --install ]; then
	[ "$(id -u)" = 0 ] || { echo "--install needs root"; exit 1; }
	install -m 644 "$OUT" /lib/firmware/ctefx-desktop.bin
	echo "installed /lib/firmware/ctefx-desktop.bin; reload the driver or reboot to use it"
fi
