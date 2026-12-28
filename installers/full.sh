#!/sbin/sh
#
# nikel mainline Linux - TWRP installer (SD-card-safe variant)
# Installer design derived from tadaki's reference nikel installer.
#
# TWRP calls this as META-INF/com/google/android/update-binary with:
#   $1 = API version, $2 = output fd, $3 = path to the zip
# The zip is staged to /tmp before any unmount, so unmounting /data or
# /sdcard later cannot break reads from internal storage or external microSD.
# /tmp is ~1.3 GB; this zip is ~220 MB and rootfs is streamed without a copy.
OUTFD=${2:-1}
ZIPFILE=${3:-}
ui_print() {
	if [ -n "$OUTFD" ] && : >&"$OUTFD" 2>/dev/null; then
		echo "ui_print $1" >&"$OUTFD"
		echo "ui_print" >&"$OUTFD"
	else
		echo "$1"
	fi
}
WORK=/tmp/nikel-install
PAYLOAD=$WORK/nikel
die() { ui_print "!! $1"; ui_print "!! Nothing further was written."; exit 1; }
ui_print " "
ui_print "=========================================="
ui_print "  nikel mainline Linux - Debian 13"
ui_print "  Redmi Note 4 MTK (MT6797M / Helio X20)"
ui_print "  variant: __VARIANT__"
ui_print "=========================================="
ui_print " "
ui_print "  WARNING: userdata will be ERASED."
ui_print "  Back up anything you need first."
ui_print " "

DEV=$(getprop ro.product.device 2>/dev/null)
if [ -n "$DEV" ] && [ "$DEV" != "nikel" ]; then
	ui_print "!! This is a '$DEV', not a 'nikel'."
	die "Wrong device. A Snapdragon Redmi Note 4 (mido) would be bricked."
fi
ui_print "- device: ${DEV:-unknown} (nikel)"

ui_print "- staging installer in /tmp (SD-card safe)"
mkdir -p "$WORK" || die "cannot create $WORK"
[ -n "$ZIPFILE" ] && [ -f "$ZIPFILE" ] || die "zip path not readable: $ZIPFILE"
cat "$ZIPFILE" > "$WORK/install.zip" || die "cannot copy zip to /tmp"
ZIPFILE=$WORK/install.zip
[ -s "$ZIPFILE" ] || die "staged zip is empty"

ui_print "Installing boot.img ..."
BOOT=$(readlink -f /dev/block/platform/mtk-msdc.0/by-name/boot 2>/dev/null)
[ -n "$BOOT" ] || BOOT=/dev/block/mmcblk0p21
case "$BOOT" in
	*/mmcblk0p21) ;;
	*) die "boot resolved to $BOOT, expected mmcblk0p21" ;;
esac
mkdir -p "$PAYLOAD"
unzip -o -q "$ZIPFILE" 'nikel/boot.img' -d "$WORK" || die "cannot extract boot.img"
[ -f "$PAYLOAD/boot.img" ] || die "boot.img missing after extraction"
dd if="$PAYLOAD/boot.img" of="$BOOT" bs=1048576 2>/dev/null || die "writing boot failed"
sync
ui_print "- boot written to $BOOT"
rm -f "$PAYLOAD/boot.img"

ui_print " "
ui_print "Installing the root filesystem."
ui_print "This takes a few minutes; do not unplug."
ui_print " "
TARGET=/dev/block/mmcblk0p29

ui_print "- verifying the archive"
unzip -p "$ZIPFILE" nikel/rootfs.img.gz | gzip -t 2>/dev/null || die "rootfs.img.gz is damaged"
ui_print "- archive ok"

umount /data 2>/dev/null
umount /sdcard 2>/dev/null
umount "$TARGET" 2>/dev/null

# 1.5 GB uncompressed vs ~1.3 GB /tmp: stream directly, never write a full copy.
ui_print "- streaming the image (no temporary copy)"
unzip -p "$ZIPFILE" nikel/rootfs.img.gz | gzip -dc |
	dd of="$TARGET" bs=4M conv=fsync 2>/dev/null || die "writing the root filesystem failed"
sync
ui_print "- root filesystem written"

ui_print "- expanding to the whole partition"
e2fsck -f -y "$TARGET" >/dev/null 2>&1
if resize2fs "$TARGET" >/dev/null 2>&1; then
	ui_print "- expanded"
else
	ui_print ".. resize2fs failed; the system boots but keeps 1.5 GB"
	ui_print ".. fix later with: e2fsck -f $TARGET && resize2fs $TARGET"
fi
mount -t ext4 "$TARGET" /data 2>/dev/null
rm -rf "$WORK" 2>/dev/null

ui_print " "
ui_print "=========================================="
ui_print "  Done."
ui_print "=========================================="
ui_print " "
ui_print "  hostname : nikel"
ui_print "  Reboot to system."
ui_print "  The phone answers on USB at 10.15.19.82"
ui_print "  (no driver needed on Windows 10/11)."
ui_print " "
ui_print "  ssh root@10.15.19.82"
ui_print "  nikel-wifi join \"SSID\" \"PASSWORD\""
ui_print "  nikel-screen off | on | brightness N"
ui_print " "
exit 0
