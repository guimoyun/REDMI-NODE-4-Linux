#!/bin/sh
# Extract every reusable artifact from the verified v2 TWRP package.
#
#   ./scripts/extract_base.sh [outdir]
#
# Outputs:
#   boot.img            - original boot.img
#   kernel.gz           - gzipped kernel WITHOUT appended DTB
#   kernel.raw          - uncompressed arm64 Image
#   stock.dtb           - 197185-byte stock DTB appended to kernel.gz
#   ramdisk.gz          - initramfs (init + minidhcp + firmware)
#   embedded-nikel.dtb  - the complete mainline nikel DTB embedded in Image
#   rootfs.img.gz       - Debian 13 rootfs (use --rootfs to unpack it too)
#   modules.txt         - list of external .ko modules in rootfs
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"
OUT="${1:-$ROOT/extracted}"
need python3 gzip unzip

BASE=$(sh "$ROOT/scripts/fetch_base.sh")
mkdir -p "$OUT"
say "base: $BASE -> $OUT"

unzip -p "$BASE" nikel/boot.img > "$OUT/boot.img"
python3 "$ROOT/scripts/bootimg.py" extract "$OUT/boot.img" "$OUT"
gzip -dc "$OUT/kernel.gz" > "$OUT/kernel.raw"

# Locate the large embedded FDT blob (the mainline nikel DTB compiled into Image)
python3 - "$OUT/kernel.raw" "$OUT/embedded-nikel.dtb" <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read()
magic = b'\xd0\x0d\xfe\xed'
best = None
pos = 0
while True:
    i = d.find(magic, pos)
    if i < 0:
        break
    if i + 40 <= len(d):
        size = struct.unpack('>I', d[i+4:i+8])[0]
        if 4096 < size < 4 * 1024 * 1024 and (best is None or size > best[1]):
            best = (i, size)
    pos = i + 1
if best is None:
    raise SystemExit('no embedded FDT found in kernel.raw')
i, size = best
open(sys.argv[2], 'wb').write(d[i:i+size])
print('embedded-nikel.dtb: %d bytes @ 0x%x' % (size, i))
PY

unzip -p "$BASE" nikel/rootfs.img.gz > "$OUT/rootfs.img.gz"
if command -v debugfs >/dev/null 2>&1; then
	gzip -dc "$OUT/rootfs.img.gz" > "$OUT/rootfs.img"
	cat > "$OUT/debugfs.cmd" <<'EOF'
ls -l /lib/modules/7.4.0-rc5-nikel-g8289e0840166-dirty
EOF
	debugfs -f "$OUT/debugfs.cmd" "$OUT/rootfs.img" 2>/dev/null | grep '\.ko$' | awk '{print $NF}' > "$OUT/modules.txt" || true
	rm -f "$OUT/rootfs.img" "$OUT/debugfs.cmd"
fi
say "extracted: $(ls -1 "$OUT" | tr '\n' ' ')"
