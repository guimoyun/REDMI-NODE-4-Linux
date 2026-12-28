#!/bin/sh
# One-command update: sync kernel source, check DTB delta, rebuild all
# standalone TWRP packages. No external base package is required.
#
#   ./update.sh                       # full update + rebuild
#   SKIP_KERNEL_SYNC=1 ./update.sh    # reuse existing kernel source tree
#   JOBS=4 ./update.sh                # set compile parallelism
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/config.sh"
. "$ROOT/scripts/common.sh"

SRC="${KERNEL_SRC:-$ROOT/sources/linux-nikel}"

say "=== 1/4 kernel source ==="
if [ "${SKIP_KERNEL_SYNC:-0}" = "1" ]; then
	say "SKIP_KERNEL_SYNC=1, skipping"
else
	sh "$ROOT/scripts/sync-kernel.sh"
fi

say "=== 2/4 DTB delta check (informational) ==="
if [ -d "$SRC/.git" ]; then
	sh "$ROOT/scripts/check_dtb_delta.sh" "$ROOT/assets/embedded-nikel.dtb" || \
		warn "DTB delta check failed (informational only)"
else
	warn "kernel source unavailable: $SRC"
fi

say "=== 3/4 compiling kernel ==="
sh "$ROOT/build-kernel.sh"

say "=== 4/4 building standalone TWRP packages ==="
sh "$ROOT/build-standalone.sh" all

say "=== artifact hashes ==="
for f in "$ROOT/$OUT_DIR"/*.zip; do
	[ -f "$f" ] || continue
	printf '  %-52s %s\n' "$(basename "$f")" "$(sha256 "$f")"
done
if [ -f "$ROOT/sources/kernel.version" ]; then
	say "kernel source   : $(cat "$ROOT/sources/kernel.version")"
fi
say "=== done: $ROOT/$OUT_DIR/ ==="
