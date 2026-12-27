#!/bin/sh
# One-command sync + extract + rebuild + verify.
#
#   ./update.sh                       # full reproducible v2 rebuild
#   SKIP_KERNEL_SYNC=1 ./update.sh    # reuse existing kernel source tree
#   BASE_URL=https://... ./update.sh  # fetch base package from URL
#
# Steps:
#   1. sync TechGigant/linux-nikel source tree (unless SKIP_KERNEL_SYNC=1)
#   2. extract every reusable component from the verified v2 base package
#   3. compare the mainline DTB against v2's embedded DTB (informational)
#   4. build all TWRP packages (./build.sh all)
#   5. verify boot.img / rootfs.img.gz hashes against the known v2 values
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/config.sh"
. "$ROOT/scripts/common.sh"

EXTRACT="${1:-$ROOT/extracted}"

say "=== 1/5 kernel source ==="
if [ "${SKIP_KERNEL_SYNC:-0}" = "1" ]; then
	say "SKIP_KERNEL_SYNC=1, skipping"
else
	sh "$ROOT/scripts/sync-kernel.sh" || warn "kernel sync failed; continuing with the v2 base package"
fi

say "=== 2/5 extracting v2 components ==="
sh "$ROOT/scripts/extract_base.sh" "$EXTRACT"

say "=== 3/5 DTB delta check ==="
if [ -d "${KERNEL_SRC:-$ROOT/sources/linux-nikel}/.git" ]; then
	sh "$ROOT/scripts/check_dtb_delta.sh" "$EXTRACT/embedded-nikel.dtb" || \
		warn "DTB delta check failed (informational only)"
else
	say "kernel source unavailable, skipping (see patches/v2-dtb-delta.md)"
fi

say "=== 4/5 building TWRP packages ==="
sh "$ROOT/build.sh" all

say "=== 5/5 verifying reproducibility ==="
V2_BOOT_NOW=$(sha256 "$EXTRACT/boot.img")
FULL_BOOT=$(unzip -p "$ROOT/$OUT_DIR/nikel-linux-v2-full-TWRP.zip" nikel/boot.img | \
	sha256sum | awk '{print $1}')
FULL_ROOTFS=$(unzip -p "$ROOT/$OUT_DIR/nikel-linux-v2-full-TWRP.zip" nikel/rootfs.img.gz | \
	sha256sum | awk '{print $1}')
say "base boot.img   : $V2_BOOT_NOW"
say "full  boot.img  : $FULL_BOOT"
say "known v2 boot   : $V2_BOOT_SHA256"
say "full  rootfs.gz : $FULL_ROOTFS"
say "known v2 rootfs : $V2_ROOTFS_SHA256"
if [ "$V2_BOOT_NOW" = "$V2_BOOT_SHA256" ] && \
   [ "$FULL_BOOT" = "$V2_BOOT_SHA256" ] && \
   [ "$FULL_ROOTFS" = "$V2_ROOTFS_SHA256" ]; then
	say "REPRODUCIBLE: byte-for-byte identical to v2"
else
	warn "output differs from the known v2 hashes (custom overrides active?)"
fi
if [ -f "$ROOT/sources/kernel.version" ]; then
	say "kernel source   : $(cat "$ROOT/sources/kernel.version")"
fi
say "=== done: $ROOT/$OUT_DIR/ ==="
