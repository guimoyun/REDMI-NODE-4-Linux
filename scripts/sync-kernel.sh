#!/bin/sh
# Fetch or update the nikel mainline kernel source tree.
#
#   ./scripts/sync-kernel.sh                 # clone / fast-forward sources/linux-nikel
#   KERNEL_SRC=/path/to/kernel ./scripts/sync-kernel.sh
#   KERNEL_TAG=nikel-7.4-rc5 ./scripts/sync-kernel.sh
#
# The kernel tree (~2.1 GB with .git) is NOT committed to this repository.
# It is synced on demand and serves two purposes:
#   1. compiling your own kernel (see ./build-kernel.sh)
#   2. comparing the mainline DTB against assets/embedded-nikel.dtb
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"
. "$ROOT/config.sh"

SRC="${1:-${KERNEL_SRC:-$ROOT/sources/linux-nikel}}"
URL="${KERNEL_URL:-https://github.com/TechGigant/linux-nikel.git}"
TAG="${KERNEL_TAG:-nikel-7.4-rc5}"
need git

mkdir -p "$ROOT/sources"
if [ -d "$SRC/.git" ]; then
	say "updating kernel source: $SRC"
	git -C "$SRC" fetch --depth=1 origin "$TAG" || die "git fetch failed"
	git -C "$SRC" checkout -q "$TAG" 2>/dev/null || true
	git -C "$SRC" pull --ff-only origin "$TAG" || \
		warn "fast-forward failed (local changes?); keeping existing tree"
else
	mkdir -p "$(dirname "$SRC")"
	say "cloning $URL ($TAG) -> $SRC"
	git clone --depth=1 -b "$TAG" "$URL" "$SRC"
fi

SHA=$(git -C "$SRC" rev-parse HEAD)
printf '%s  %s  %s\n' "$SHA" "$TAG" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
	> "$ROOT/sources/kernel.version"
say "kernel HEAD: $(printf '%.12s' "$SHA")"
say "recorded in sources/kernel.version"
