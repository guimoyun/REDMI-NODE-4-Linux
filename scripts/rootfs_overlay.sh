#!/bin/sh
# Inject files from ROOTFS_OVERLAY into the ext4 rootfs image.
# Called by build.sh only when ROOTFS_OVERLAY is set.
set -e
. "$(dirname "$0")/common.sh"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/config.sh"
WORK=${1:-"$ROOT/build"}

need debugfs gzip unzip
[ -d "$ROOTFS_OVERLAY" ] || die "ROOTFS_OVERLAY is not a directory: $ROOTFS_OVERLAY"

BASE=$(sh "$ROOT/scripts/fetch_base.sh")
say "unpacking rootfs for overlay injection"
unzip -p "$BASE" nikel/rootfs.img.gz | gzip -dc > "$WORK/rootfs.img"

cmdfile="$WORK/debugfs.cmd"
: > "$cmdfile"
find "$ROOTFS_OVERLAY" -mindepth 1 | sort | while IFS= read -r src; do
	rel=${src#"$ROOTFS_OVERLAY"/}
	if [ -d "$src" ]; then
		echo "mkdir /$rel" >> "$cmdfile"
	else
		parent=$(dirname "$rel")
		[ "$parent" = "." ] || echo "mkdir -p /$parent" >> "$cmdfile"
		printf 'write %s /%s\n' "$src" "$rel" >> "$cmdfile"
	fi
done
debugfs -w -f "$cmdfile" "$WORK/rootfs.img" >/dev/null 2>&1 || die "debugfs overlay failed"
say "recompressing rootfs (this takes ~1 min)"
rm -f "$WORK/rootfs-custom.img.gz"
gzip -c "$WORK/rootfs.img" > "$WORK/rootfs-custom.img.gz"
rm -f "$WORK/rootfs.img"
say "overlay applied from $ROOTFS_OVERLAY"
