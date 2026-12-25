#!/bin/bash
# ae7-check-headers.sh <kernel tag | kernel source dir> - can the DKMS package build for
# another kernel series?
#
# The package carries copies of five private HDA headers (dkms/hdr-<series>/*.h) that are
# not part of the kernel headers package. If a kernel changes a structure in one of them, the module
# still compiles but can crash at runtime, so dkms.conf limits BUILD_EXCLUSIVE_KERNEL to
# the series checked with this script. It compares the copies with the kernel's own
# headers (those of the same series, else the newest series) and shows the differences, marking changed names that ca0132.c uses; when
# headers for a matching installed kernel exist (/lib/modules/<ver>*/build), it also
# test-builds the module against them. No root needed.
#   tools/ae7-check-headers.sh v7.4.1             fetch the headers from git.kernel.org
#   tools/ae7-check-headers.sh ~/src/linux        use a kernel source tree
# To add a series: check each difference, copy the kernel's headers to dkms/hdr-<series>/,
# and add the series to BUILD_EXCLUSIVE_KERNEL in dkms/dkms.conf and to install.sh.
set -u
SRC=${1:?usage: ae7-check-headers.sh <kernel tag | kernel source dir>}
K=$(cd "$(dirname "$0")/../dkms" && pwd)
if [ -d "$SRC" ]; then
	series=$(sed -n 's/^VERSION = //p;s/^PATCHLEVEL = //p' "$SRC/Makefile" | head -2 | paste -sd.)
else
	series=$(echo "${SRC#v}" | cut -d. -f1,2)
fi
D=$K/hdr-$series
[ -d "$D" ] || D=$(ls -d $K/hdr-* | sort -V | tail -1)
echo "comparing with $(basename $D)"
URL=https://git.kernel.org/pub/scm/linux/kernel/git/stable/linux.git/plain
KEYWORDS='char|const|inline|static|struct|void|unsigned|size_t|bool|enum|union|return|define|endif|ifdef|ifndef|int|long|short|with|safely|string|equivalent|append|suffix|size|len|str'
T=$(mktemp -d); trap 'rm -rf $T' EXIT
changed=0
for f in codecs/ca0132_regs.h codecs/generic.h common/hda_auto_parser.h common/hda_jack.h common/hda_local.h; do
	b=$(basename $f)
	if [ -d "$SRC" ]; then
		cp "$SRC/sound/hda/$f" $T/$b 2>/dev/null || { echo "$b: not in $SRC/sound/hda/$f"; exit 1; }
	else
		curl -fsS "$URL/sound/hda/$f?h=$SRC" -o $T/$b || { echo "$b: cannot fetch $SRC from git.kernel.org"; exit 1; }
	fi
	if cmp -s $D/$b $T/$b; then
		echo "$b: same"
		continue
	fi
	changed=1
	echo "$b: DIFFERENT"
	diff -u --label "$(basename $D)/$b" --label "$SRC/$b" $D/$b $T/$b | sed 's/^/    /'
	used=$(diff $D/$b $T/$b | grep '^[<>]' | grep -o '[A-Za-z_][A-Za-z0-9_]*' | sort -u |
		grep -vxE "$KEYWORDS" |
		while read -r w; do [ ${#w} -gt 3 ] && grep -qw "$w" $K/ca0132.c && echo "$w"; done | xargs)
	[ -n "$used" ] && echo "    names in changed lines that ca0132.c uses: $used"
done
B=$(ls -d /lib/modules/$series.*/build 2>/dev/null | sort -V | tail -1)
if [ -n "$series" ] && [ -n "$B" ]; then
	mkdir -p $T/build/hdr-$series && cp $K/ca0132.c $K/Makefile $T/build/ && cp $T/*.h $T/build/hdr-$series/
	if make -s -C "$B" M=$T/build modules >$T/log 2>&1; then
		echo "test build with that kernel's headers against $B: OK"
	else
		echo "test build against $B: FAILED"; grep -E 'error|ERROR' $T/log | head -10
	fi
fi
[ $changed = 0 ] && echo "result: the header copies match $SRC" ||
	echo "result: headers differ; check each difference above before allowing that kernel"
