#!/sbin/sh
#
# nikel boot-only repair - TWRP installer
# Restores boot.img (kernel + initramfs with minidhcp + stock DTB).
# Does NOT touch userdata / Debian root filesystem.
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
WORK=/tmp/nikel-boot-fix
PAYLOAD=$WORK/nikel
die() { ui_print "!! $1"; ui_print "!! Nothing further was written."; exit 1; }
ui_print " "
ui_print "=========================================="
ui_print "  nikel boot repair (boot partition only)"
ui_print "  variant: __VARIANT__"
ui_print "  userdata and Debian rootfs are NOT touched"
ui_print "=========================================="
ui_print " "
DEV=$(getprop ro.product.device 2>/dev/null)
if [ -n "$DEV" ] && [ "$DEV" != "nikel" ]; then
	die "This is '$DEV', not a nikel. Refusing to write."
fi
ui_print "- device: ${DEV:-unknown} (nikel)"
BOOT=$(readlink -f /dev/block/platform/mtk-msdc.0/by-name/boot 2>/dev/null)
[ -n "$BOOT" ] || BOOT=/dev/block/mmcblk0p21
case "$BOOT" in
	*/mmcblk0p21) ;;
	*) die "boot resolved to $BOOT, expected mmcblk0p21" ;;
esac
mkdir -p "$PAYLOAD" || die "cannot create $PAYLOAD"
unzip -o -q "$ZIPFILE" 'nikel/boot.img' -d "$WORK" || die "cannot extract boot.img"
[ -f "$PAYLOAD/boot.img" ] || die "boot.img missing after extraction"
ui_print "- writing boot.img to $BOOT"
dd if="$PAYLOAD/boot.img" of="$BOOT" bs=1048576 2>/dev/null || die "boot write failed"
sync
rm -f "$PAYLOAD/boot.img"
ui_print "- boot written. Reboot to system."
ui_print " "
ui_print "  USB: 10.15.19.82 (PC gets 10.15.19.100 by DHCP)"
ui_print "  ssh root@10.15.19.82"
ui_print "  (screen turns off after 30s; run 'nikel-screen on')"
ui_print " "
exit 0
