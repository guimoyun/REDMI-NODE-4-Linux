#!/bin/sh
#
# nikel: configure the built-in zram device as swap.
#
# Debian's zram-tools calls "modprobe zram" and fails here, because
# CONFIG_ZRAM=y in this kernel: there is no zram.ko for modprobe to find, and
# the /dev/zram0 node already exists with a disksize of 0.  This does what that
# script would have done, without the module load.

set -e

SIZE_MB=${ZRAM_SIZE_MB:-1024}
DEV=/dev/zram0

[ -e "$DEV" ] || {
	echo "no $DEV (CONFIG_ZRAM missing?)" >&2
	exit 1
}

# Already set up (running the script twice must be harmless).
if [ "$(cat /sys/block/zram0/disksize 2>/dev/null)" != "0" ]; then
	swapon "$DEV" 2>/dev/null || true
	exit 0
fi

# lzo-rle is what the kernel was built with; keep it if it is offered.
grep -qw lzo-rle /sys/block/zram0/comp_algorithm 2>/dev/null &&
	echo lzo-rle > /sys/block/zram0/comp_algorithm || true

echo $((SIZE_MB * 1024 * 1024)) > /sys/block/zram0/disksize
mkswap "$DEV" >/dev/null
# Priority 100: use it before any disk-backed swap.
swapon -p 100 "$DEV"
