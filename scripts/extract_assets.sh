#!/bin/sh
# One-time extraction of the small hardware-specific assets from the verified
# v2 package. Once stored in assets/ (~7 MiB), builds no longer need the
# 434 MiB v2 base ZIP at all.
#
#   ./scripts/extract_assets.sh [path-to-nikel-linux-v2-TWRP.zip]
#
# Extracts:
#   assets/stock.dtb          original stock DTB required by the LK bootloader
#   assets/ramdisk.gz         initramfs (USB NCM/ACM gadget, minidhcp)
#   assets/vendor/*.ko        4 MediaTek closed-source WiFi/BT modules
#   assets/firmware/*         MT6797 WiFi/BT firmware
#   assets/systemd/*.service  nikel-* systemd units
#   assets/scripts/*          nikel-wifi / nikel-screen / nikel-zram etc.
#   assets/sbin/minidhcp      USB DHCP server binary
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"
. "$ROOT/config.sh"

BASE=$(sh "$ROOT/scripts/fetch_base.sh")
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
OUT="$ROOT/assets"
mkdir -p "$OUT/vendor" "$OUT/firmware" "$OUT/systemd" "$OUT/scripts" "$OUT/sbin"

say "extracting boot.img / ramdisk / stock.dtb"
unzip -p "$BASE" nikel/boot.img > "$WORK/boot.img"
python3 "$ROOT/scripts/bootimg.py" extract "$WORK/boot.img" "$WORK/boot" >/dev/null
cp "$WORK/boot/dtb" "$OUT/stock.dtb" 2>/dev/null || cp "$WORK/boot/stock.dtb" "$OUT/stock.dtb"
cp "$WORK/boot/ramdisk.gz" "$OUT/ramdisk.gz"

# Save the v0 boot header parameters and the kernel's embedded mainline DTB,
# so both kernel config derivation and boot.img creation work without v2.
python3 - "$WORK/boot.img" "$OUT/boot-header.json" <<'PY'
import json, struct, sys
d = open(sys.argv[1], 'rb').read()
f = struct.unpack('<10I', d[8:48])
keys = ['kernel_size', 'kernel_addr', 'ramdisk_size', 'ramdisk_addr',
        'second_size', 'second_addr', 'tags_addr', 'page_size',
        'header_version', 'os_version']
h = {k: f[i] for i, k in enumerate(keys)}
h['name'] = d[48:64].rstrip(b'\0').decode('utf-8', 'replace')
h['cmdline'] = d[64:576].rstrip(b'\0').decode('utf-8', 'replace')
h['id'] = d[576:608].hex()
h['extra_cmdline'] = d[608:1632].rstrip(b'\0').decode('utf-8', 'replace')
open(sys.argv[2], 'w').write(json.dumps(h, indent=2) + '\n')
PY

gzip -dc "$WORK/boot/kernel.gz" > "$WORK/kernel.raw"
python3 - "$WORK/kernel.raw" "$OUT/embedded-nikel.dtb" <<'PY'
import struct, sys
d = open(sys.argv[1], 'rb').read()
magic = b'\xd0\x0d\xfe\xed'
best, pos = None, 0
while True:
    i = d.find(magic, pos)
    if i < 0: break
    if i + 40 <= len(d):
        size = struct.unpack('>I', d[i+4:i+8])[0]
        if 4096 < size < 4 * 1024 * 1024 and (best is None or size > best[1]):
            best = (i, size)
    pos = i + 1
if best is None: raise SystemExit('no embedded FDT found')
open(sys.argv[2], 'wb').write(d[best[0]:best[0]+best[1]])
PY

say "extracting rootfs image"
unzip -p "$BASE" nikel/rootfs.img.gz | gzip -dc > "$WORK/rootfs.img"
MODDIR="/lib/modules/7.4.0-rc5-nikel-g8289e0840166-dirty"

dump() {
	src=$1
	dst=$2
	debugfs -R "dump $src $dst" "$WORK/rootfs.img" >/dev/null 2>&1 || \
		warn "could not dump $src"
}

for k in mtk_wmt.ko btmtk_stp.ko wlan_gen3.ko mtk_btif.ko; do
	dump "$MODDIR/$k" "$OUT/vendor/$k"
done
for f in ANT_RAM_CODE_CONN_V1.BIN ROMv3_patch_1_1_hdr.bin \
         ROMv3_patch_1_0_hdr.bin WIFI_RAM_CODE_6797 WMT_SOC.cfg BT_Addr WIFI; do
	dump "/lib/firmware/$f" "$OUT/firmware/$f"
done
dump /usr/local/sbin/minidhcp "$OUT/sbin/minidhcp"
dump /usr/local/sbin/nikel-zram.sh "$OUT/scripts/nikel-zram.sh"
for s in nikel-screen nikel-wifi nikel-led nikel; do
	dump "/usr/local/bin/$s" "$OUT/scripts/$s"
done
for s in nikel-dhcp.service nikel-network.service nikel-zram.service \
         nikel-screen-off.service nikel-camera.service nikel-extra-modules.service; do
	dump "/etc/systemd/system/$s" "$OUT/systemd/$s"
done
dump /etc/dhcpcd.conf "$OUT/dhcpcd.conf"
dump /etc/fstab "$OUT/fstab"

say "assets ready in $OUT/ ($(du -sh "$OUT" | cut -f1))"
ls -1 "$OUT"
