#!/bin/sh
# Build TWRP packages from source-built kernel + assets/ + a self-built
# Debian rootfs. Fully self-contained: no external base package is needed.
#
#   ./build-kernel.sh                     # produce dist/Image.gz
#   ./build-standalone.sh bootfix         # boot.img with your own kernel
#   ./build-standalone.sh full            # + self-built Debian 13 rootfs
#   ./build-standalone.sh all
#
# Environment:
#   KERNEL_GZ       gzipped arm64 Image (default: dist/Image.gz)
#   ROOTFS_IMG_GZ   gzipped ext4 rootfs (default: build from debootstrap)
#   CMDLINE         boot.cmdline override (LK forwards first 99 chars only)
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/config.sh"
. "$ROOT/scripts/common.sh"

need python3 gzip zip unzip dd

ASSETS="$ROOT/assets"
HEADER="$ASSETS/boot-header.json"
RAMDISK="$ASSETS/ramdisk.gz"
DTB="$ASSETS/stock.dtb"
KERNEL_GZ="${KERNEL_GZ:-$ROOT/dist/Image.gz}"
for f in "$HEADER" "$RAMDISK" "$DTB"; do
	[ -f "$f" ] || die "missing asset: $f (this repository checkout is incomplete)"
done
[ -f "$KERNEL_GZ" ] || die "kernel not found: $KERNEL_GZ (run ./build-kernel.sh first)"

WORK="$ROOT/build/standalone"
OUT="$ROOT/$OUT_DIR"
mkdir -p "$WORK" "$OUT"

# Verify the uncompressed Image fits the stock LK 28 MiB limit.
gzip -dc "$KERNEL_GZ" > "$WORK/Image"
SIZE=$(stat -c%s "$WORK/Image")
say "kernel Image: $SIZE bytes ($((SIZE / 1048576)) MiB)"
[ "$SIZE" -le 29360128 ] || die "Image exceeds stock LK 28 MiB limit"

(
	set -- create "$HEADER" "$KERNEL_GZ" "$RAMDISK" "$WORK/boot.img" --dtb "$DTB"
	[ -z "$CMDLINE" ] || set -- "$@" --cmdline "$CMDLINE"
	python3 "$ROOT/scripts/bootimg.py" "$@" >/dev/null
)
say "boot.img: $(sha256 "$WORK/boot.img")"

make_installer() {
	awk -v v="$2" '{gsub(/__VARIANT__/, v); print}' "$ROOT/installers/$1" > "$3"
	chmod 755 "$3"
}

pack() {
	name=$1
	with_rootfs=$2
	dir="$WORK/$name"
	rm -rf "$dir"
	mkdir -p "$dir/META-INF/com/google/android" "$dir/nikel"
	make_installer "bootfix.sh" "standalone bootfix" \
		"$dir/META-INF/com/google/android/update-binary"
	[ "$with_rootfs" = "0" ] || \
		make_installer "full.sh" "standalone full" \
			"$dir/META-INF/com/google/android/update-binary"
	cp "$WORK/boot.img" "$dir/nikel/boot.img"
	if [ "$with_rootfs" = "1" ]; then
		cp "$ROOTFS_FINAL" "$dir/nikel/rootfs.img.gz"
	fi
	(cd "$dir" && zip -q -0 -r "$OUT/$name.zip" META-INF nikel)
	say "built $OUT/$name.zip ($(du -h "$OUT/$name.zip" | cut -f1))"
	echo "  sha256: $(sha256 "$OUT/$name.zip")"
}

case "${1:-all}" in
	bootfix) pack nikel-linux-standalone-bootfix-TWRP 0 ;;
	full|all)
		if [ -z "${ROOTFS_IMG_GZ:-}" ]; then
			say "building Debian 13 arm64 rootfs via debootstrap"
			sh "$ROOT/scripts/build_rootfs.sh" "$ROOT/build/debian-rootfs"
			ROOTFS_IMG_GZ="$ROOT/build/debian-rootfs.img.gz"
		fi
		[ -f "$ROOTFS_IMG_GZ" ] || die "rootfs not found: $ROOTFS_IMG_GZ"
		ROOTFS_FINAL=$(cd "$(dirname "$ROOTFS_IMG_GZ")" && \
			printf '%s/%s' "$(pwd)" "$(basename "$ROOTFS_IMG_GZ")")
		[ "$1" = "full" ] || pack nikel-linux-standalone-bootfix-TWRP 0
		pack nikel-linux-standalone-full-TWRP 1
		;;
	*) die "usage: $0 [bootfix|full|all]" ;;
esac
say "done. output in $OUT/"
