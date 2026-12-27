#!/bin/sh
# Optional: compile the nikel mainline kernel from source.
#
#   ./build-kernel.sh                 # GCC arm64 cross build (defconfig)
#   CC=clang ./build-kernel.sh        # clang + LLD (closer to the v2 kernel)
#   EXTRA_CONFIG=/path/extra.config ./build-kernel.sh
#
# Output: dist/Image.gz  -> feed into the TWRP builder with:
#   KERNEL_GZ=dist/Image.gz ./build.sh bootfix
#
# IMPORTANT: the v2 image was built with Android clang 20 + LTO and a custom
# configs/nikel-linux-extra.config whose text is not in the public repository.
# The 17 DT overrides in v2 are fully documented in patches/v2-dtb-delta.md and
# reproducible from the public source tree. A defconfig-only GCC kernel exceeds
# the stock LK 28 MiB limit (42 MiB); use clang + LTO and a reconstructed
# equivalent config to match v2.
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/scripts/common.sh"

SRC="${SRC:-$ROOT/build/linux-nikel}"
OUT="${KOUT:-$ROOT/build/kernel-out}"
JOBS="${JOBS:-$(nproc)}"
TAG="${TAG:-nikel-7.4-rc5}"
EXTRA_CONFIG="${EXTRA_CONFIG:-}"

need git make gzip python3

if [ ! -d "$SRC/.git" ]; then
	mkdir -p "$(dirname "$SRC")"
	say "cloning TechGigant/linux-nikel ($TAG)"
	git clone --depth=1 -b "$TAG" https://github.com/TechGigant/linux-nikel.git "$SRC"
fi

if [ "$CC" = "clang" ]; then
	need clang lld llvm-ar llvm-nm
	export CROSS_COMPILE=aarch64-linux-gnu-
	export CLANG_TRIPLE=aarch64-linux-gnu-
	export CC="clang"
	export LD="ld.lld"
	export AR="llvm-ar"
	export NM="llvm-nm"
	export HOSTCC="clang"
	export HOSTCXX="clang++"
else
	need aarch64-linux-gnu-gcc
	export CROSS_COMPILE=aarch64-linux-gnu-
	export CC="gcc"
fi

mkdir -p "$OUT" "$ROOT/dist"
say "configuring defconfig"
make -C "$SRC" O="$OUT" ARCH=arm64 defconfig

if [ -n "$EXTRA_CONFIG" ]; then
	[ -f "$EXTRA_CONFIG" ] || die "EXTRA_CONFIG not found: $EXTRA_CONFIG"
	say "merging $EXTRA_CONFIG"
	"$SRC/scripts/kconfig/merge_config.sh" -O "$OUT" "$OUT/.config" "$EXTRA_CONFIG"
fi

say "building Image and modules with -j$JOBS"
make -C "$SRC" O="$OUT" ARCH=arm64 -j"$JOBS" Image modules

IMG="$OUT/arch/arm64/boot/Image"
[ -f "$IMG" ] || die "Image not produced"
SIZE=$(stat -c%s "$IMG")
say "uncompressed Image: $SIZE bytes ($((SIZE / 1048576)) MiB)"
if [ "$SIZE" -gt 29360128 ]; then
	die "Image exceeds stock LK's 28 MiB limit ($SIZE > 29360128)"
fi

gzip -9 -c "$IMG" > "$ROOT/dist/Image.gz"
say "wrote $ROOT/dist/Image.gz ($(du -h "$ROOT/dist/Image.gz" | cut -f1))"
say "next: KERNEL_GZ=dist/Image.gz ./build.sh bootfix"
