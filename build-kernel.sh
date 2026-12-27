#!/bin/sh
# Compile the nikel mainline kernel from source with Clang + ThinLTO and a
# trimmed, DTB-derived configuration (see scripts/nikel_config.py).
#
#   ./build-kernel.sh                     # auto-clones sources/linux-nikel if needed
#   KERNEL_SRC=/path/to/linux-nikel ./build-kernel.sh
#   JOBS=4 ./build-kernel.sh
#   EXTRA_CONFIG=/path/extra.config ./build-kernel.sh
#
# Output: dist/Image.gz -> feed into ./build-standalone.sh or ./build.sh
set -e
ROOT="$(cd "$(dirname "$0")" && pwd)"
. "$ROOT/scripts/common.sh"
. "$ROOT/config.sh"

SRC="${KERNEL_SRC:-${SRC:-$ROOT/sources/linux-nikel}}"
OUT="${KOUT:-$ROOT/build/kernel-out}"
JOBS="${JOBS:-$(nproc)}"
TAG="${KERNEL_TAG:-nikel-7.4-rc5}"
URL="${KERNEL_URL:-https://github.com/TechGigant/linux-nikel.git}"
EXTRA_CONFIG="${EXTRA_CONFIG:-}"
DTB_REF="${EMBEDDED_DTB:-$ROOT/assets/embedded-nikel.dtb}"
need git make gzip python3

if [ ! -d "$SRC/.git" ]; then
	mkdir -p "$(dirname "$SRC")"
	say "cloning $URL ($TAG) -> $SRC"
	git clone --depth=1 -b "$TAG" "$URL" "$SRC"
fi

if command -v clang-19 >/dev/null 2>&1 && command -v ld.lld-19 >/dev/null 2>&1; then
	MAKEARGS="O=$OUT ARCH=arm64 CC=clang-19 LD=ld.lld-19 AR=llvm-ar-19 NM=llvm-nm-19 OBJCOPY=llvm-objcopy-19 OBJDUMP=llvm-objdump-19 STRIP=llvm-strip-19 CROSS_COMPILE=aarch64-linux-gnu- CLANG_TRIPLE=aarch64-linux-gnu- LOCALVERSION="
	say "toolchain: clang-19 + ld.lld-19 (ThinLTO)"
else
	MAKEARGS="O=$OUT ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- LOCALVERSION="
	warn "clang-19 / ld.lld-19 not found; falling back to GCC"
	warn "GCC builds typically exceed the stock LK 28 MiB limit"
fi

mkdir -p "$OUT" "$ROOT/dist"
say "configuring defconfig"
make -C "$SRC" $MAKEARGS defconfig >/dev/null

if [ -f "$DTB_REF" ]; then
	say "trimming config using DTB: $DTB_REF"
	python3 "$ROOT/scripts/nikel_config.py" --dtb "$DTB_REF" --src "$SRC" \
		"$OUT/.config" > "$OUT/.config.nikel"
	mv "$OUT/.config.nikel" "$OUT/.config"
	make -C "$SRC" $MAKEARGS olddefconfig >/dev/null 2>&1
else
	warn "$DTB_REF not found; using untrimmed defconfig"
fi

if [ -n "$EXTRA_CONFIG" ]; then
	[ -f "$EXTRA_CONFIG" ] || die "EXTRA_CONFIG not found: $EXTRA_CONFIG"
	say "merging $EXTRA_CONFIG"
	"$SRC/scripts/kconfig/merge_config.sh" -O "$OUT" "$OUT/.config" "$EXTRA_CONFIG"
	make -C "$SRC" $MAKEARGS olddefconfig >/dev/null 2>&1
fi

say "building Image with -j$JOBS"
make -C "$SRC" $MAKEARGS -j"$JOBS" Image > "$ROOT/build/kernel-build.log" 2>&1 || {
	tail -30 "$ROOT/build/kernel-build.log"
	die "kernel build failed"
}

IMG="$OUT/arch/arm64/boot/Image"
[ -f "$IMG" ] || die "Image not produced"
SIZE=$(stat -c%s "$IMG")
say "uncompressed Image: $SIZE bytes ($((SIZE / 1048576)) MiB)"
if [ "$SIZE" -gt 29360128 ]; then
	die "Image exceeds stock LK's 28 MiB limit ($SIZE > 29360128)"
fi

gzip -9 -c "$IMG" > "$ROOT/dist/Image.gz"
say "wrote $ROOT/dist/Image.gz ($(du -h "$ROOT/dist/Image.gz" | cut -f1))"
say "next: ./build-standalone.sh all"
