#!/bin/sh
# One-command builder for nikel (Redmi Note 4 MTK) TWRP packages.
#
#   ./build.sh                 # full + bootfix (default)
#   ./build.sh full            # complete reinstall (erases userdata)
#   ./build.sh bootfix         # boot-only repair (keeps userdata)
#   ./build.sh displayfix:boe  # boot-only with a custom lcm= cmdline
#   ./build.sh all             # full + bootfix + 3 displayfix variants
#   ./build.sh clean           # remove build/ and dist/
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/config.sh"
. "$ROOT/scripts/common.sh"

need unzip zip python3 gzip dd

case "${1:-default}" in
	clean)
		rm -rf "$ROOT/build" "$ROOT/$OUT_DIR"
		say "cleaned build/ and $OUT_DIR/"
		exit 0
		;;
	default|all) TARGETS="full bootfix" ;;
	full|bootfix) TARGETS="$1" ;;
	displayfix:*) TARGETS="$1" ;;
	*) die "unknown target: $1 (use full|bootfix|displayfix:<tag>|all|clean)" ;;
esac

if [ "$1" = "all" ]; then
	TARGETS="full bootfix displayfix:boe displayfix:tianma1 displayfix:tianma2"
fi

BASE=$(sh "$ROOT/scripts/fetch_base.sh")
say "base package: $BASE"
[ -z "$BASE_SHA256" ] || verify_sha "$BASE" "$BASE_SHA256"

WORK="$ROOT/build"
OUT="$ROOT/$OUT_DIR"
rm -rf "$WORK"
mkdir -p "$WORK" "$OUT"

say "extracting boot.img"
unzip -p "$BASE" nikel/boot.img > "$WORK/base-boot.img"
if [ -z "$CMDLINE$KERNEL_GZ$RAMDISK_GZ$DTB" ]; then
	verify_sha "$WORK/base-boot.img" "$V2_BOOT_SHA256" || \
		warn "base boot.img differs from the known v2 hash (continuing)"
fi

# Build a boot.img with optional cmdline / kernel / ramdisk / dtb overrides.
make_boot() {
	dst=$1
	cmdline=$2
	set -- rebuild "$WORK/base-boot.img" "$dst"
	[ -z "$cmdline" ] || set -- "$@" --cmdline "$cmdline"
	[ -z "$KERNEL_GZ" ]  || set -- "$@" --kernel "$KERNEL_GZ"
	[ -z "$RAMDISK_GZ" ] || set -- "$@" --ramdisk "$RAMDISK_GZ"
	[ -z "$DTB" ]        || set -- "$@" --dtb "$DTB"
	python3 "$ROOT/scripts/bootimg.py" "$@" >/dev/null
}

make_installer() {
	installer=$1
	variant=$2
	dst=$3
	awk -v v="$variant" '{gsub(/__VARIANT__/, v); print}' "$ROOT/installers/$installer" > "$dst"
	chmod 755 "$dst"
}

pack_zip() {
	zip_path=$1
	installer=$2
	variant=$3
	need_boot=$4
	need_rootfs=$5
	dir="$WORK/pkg-$(basename "$zip_path" .zip)"
	rm -rf "$dir"
	mkdir -p "$dir/META-INF/com/google/android" "$dir/nikel"
	make_installer "$installer" "$variant" "$dir/META-INF/com/google/android/update-binary"
	case "$need_boot" in
		1) cp "$WORK/current-boot.img" "$dir/nikel/boot.img" ;;
	esac
	case "$need_rootfs" in
		1)
			if [ -n "$ROOTFS_OVERLAY" ]; then
				sh "$ROOT/scripts/rootfs_overlay.sh" "$WORK" || exit 1
				cp "$WORK/rootfs-custom.img.gz" "$dir/nikel/rootfs.img.gz"
			else
				unzip -p "$BASE" nikel/rootfs.img.gz > "$dir/nikel/rootfs.img.gz"
			fi
			;;
	esac
	(cd "$dir" && zip -q -0 -r "$zip_path" META-INF nikel)
	say "built $zip_path ($(du -h "$zip_path" | cut -f1))"
	echo "  sha256: $(sha256 "$zip_path")"
}

LCM_BOE="nt35532_fhd_boe_vdo_lcm"
LCM_TIANMA1="nt35596_fhd_tianma_phantom"
LCM_TIANMA2="nt35596_fhd_tianma_phantom_2"
BASE_CMDLINE=$(python3 "$ROOT/scripts/bootimg.py" info "$WORK/base-boot.img" | awk -F': ' '$1 ~ /^cmdline[[:space:]]*$/ {print $2}')

for t in $TARGETS; do
	case "$t" in
		full)
			make_boot "$WORK/current-boot.img" "$CMDLINE"
			pack_zip "$OUT/nikel-linux-v2-full-TWRP.zip" full.sh "full$( [ -n "$CMDLINE" ] && printf ' / cmdline=%s' "$CMDLINE" )" 1 1
			;;
		bootfix)
			make_boot "$WORK/current-boot.img" "$CMDLINE"
			pack_zip "$OUT/nikel-linux-v2-bootfix-TWRP.zip" bootfix.sh "bootfix$( [ -n "$CMDLINE" ] && printf ' / cmdline=%s' "$CMDLINE" )" 1 0
			;;
		displayfix:*)
			tag=${t#displayfix:}
			case "$tag" in
				boe)     lcm=$LCM_BOE ;;
				tianma1) lcm=$LCM_TIANMA1 ;;
				tianma2) lcm=$LCM_TIANMA2 ;;
				*)       lcm=$tag ;;
			esac
			cmd="$BASE_CMDLINE lcm=1-$lcm"
			make_boot "$WORK/current-boot.img" "$cmd"
			pack_zip "$OUT/nikel-displayfix-$tag-TWRP.zip" bootfix.sh "displayfix / $lcm" 1 0
			;;
	esac
done

[ "$KEEP_WORK" = "1" ] || rm -rf "$WORK"
say "done. output in $OUT/"
