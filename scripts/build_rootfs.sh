#!/bin/sh
# Build a Debian 13 (trixie) arm64 rootfs from Debian packages (debootstrap),
# then inject the small hardware assets extracted from v2. No 434 MiB v2 base
# ZIP is needed.
#
#   ./scripts/build_rootfs.sh [outdir]
#
# Environment:
#   DEBIAN_MIRROR   default https://mirrors.tuna.tsinghua.edu.cn/debian
#   ROOT_PASSWORD   default 2026128
#   KERNEL_RELEASE  default 7.4.0-rc5-nikel-g8289e0840166-dirty
#   IMAGE_SIZE      default 1536M (ext4, resized to 54 GB on first install)
set -e
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/common.sh"

OUT="${1:-$ROOT/build/debian-rootfs}"
MIRROR="${DEBIAN_MIRROR:-https://mirrors.tuna.tsinghua.edu.cn/debian}"
PASSWORD="${ROOT_PASSWORD:-2026128}"
KREL="${KERNEL_RELEASE:-7.4.0-rc5-nikel-g8289e0840166-dirty}"
SIZE="${IMAGE_SIZE:-1536M}"
ASSETS="$ROOT/assets"
need debootstrap qemu-aarch64-static mkfs.ext4 mount umount chroot

[ -d "$ASSETS" ] || die "assets/ missing; run ./scripts/extract_assets.sh first"
mkdir -p "$(dirname "$OUT")"
rm -rf "$OUT" "$OUT.img" "$OUT.img.gz"

say "debootstrap --foreign trixie arm64"
debootstrap --arch=arm64 --foreign trixie "$OUT" "$MIRROR"

cp /usr/bin/qemu-aarch64-static "$OUT/usr/bin/"
say "second stage"
chroot "$OUT" /debootstrap/debootstrap --second-stage

say "mounting /proc /sys /dev for package installation"
mount --bind /proc "$OUT/proc"
mount --bind /sys "$OUT/sys"
mount --bind /dev "$OUT/dev"
trap 'umount "$OUT/proc" "$OUT/sys" "$OUT/dev" 2>/dev/null || true' EXIT

cat > "$OUT/etc/apt/sources.list" <<EOF
deb $MIRROR trixie main contrib non-free non-free-firmware
EOF

say "installing packages"
chroot "$OUT" env DEBIAN_FRONTEND=noninteractive apt-get update -qq
chroot "$OUT" env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq \
	--no-install-recommends \
	openssh-server iproute2 iputils-ping dhcpcd wpasupplicant iw \
	wireless-regdb rfkill bluez v4l-utils zram-tools \
	libegl-mesa0 libgl1-mesa-dri mesa-utils libgbm1 \
	python3-pil curl wget ca-certificates kmod procps \
	systemd-sysv locales tzdata

say "configuring system"
echo "nikel" > "$OUT/etc/hostname"
echo "root:$PASSWORD" | chroot "$OUT" chpasswd
echo "nameserver 223.5.5.5" > "$OUT/etc/resolv.conf"
ln -sf /usr/share/zoneinfo/Asia/Shanghai "$OUT/etc/localtime"
mkdir -p "$OUT/lib/modules/$KREL" "$OUT/usr/local/sbin" "$OUT/usr/local/bin" \
	"$OUT/lib/firmware" "$OUT/etc/systemd/system/multi-user.target.wants"

cp "$ASSETS"/vendor/*.ko "$OUT/lib/modules/$KREL/"
depmod -b "$OUT" "$KREL" 2>/dev/null || \
	chroot "$OUT" depmod "$KREL" 2>/dev/null || true
cp "$ASSETS"/firmware/* "$OUT/lib/firmware/"
cp "$ASSETS/sbin/minidhcp" "$OUT/usr/local/sbin/"
cp "$ASSETS/scripts/"* "$OUT/usr/local/bin/"
# debugfs dump cannot preserve symlinks; restore the short 'nikel' alias.
rm -f "$OUT/usr/local/bin/nikel"
ln -sf nikel-screen "$OUT/usr/local/bin/nikel"
chmod 755 "$OUT/usr/local/bin/"* "$OUT/usr/local/sbin/"*
cp "$ASSETS/systemd/"*.service "$OUT/etc/systemd/system/"
cp "$ASSETS/dhcpcd.conf" "$OUT/etc/dhcpcd.conf"
cp "$ASSETS/fstab" "$OUT/etc/fstab"
for s in nikel-dhcp.service nikel-network.service nikel-zram.service \
         nikel-screen-off.service nikel-camera.service nikel-extra-modules.service; do
	ln -sf "/etc/systemd/system/$s" \
		"$OUT/etc/systemd/system/multi-user.target.wants/$s"
done
# v2 replaces zram-tools' service with nikel-zram and runs wpa_supplicant
# per-interface; disable the generic units to avoid conflicts.
for s in zramswap.service wpa_supplicant.service; do
	systemctl --root="$OUT" disable "$s" 2>/dev/null || true
done
systemctl --root="$OUT" enable ssh.service wpa_supplicant@wlan0.service 2>/dev/null || true
rm -f "$OUT/usr/bin/qemu-aarch64-static"
chroot "$OUT" env DEBIAN_FRONTEND=noninteractive apt-get clean

umount "$OUT/proc" "$OUT/sys" "$OUT/dev"
trap - EXIT

say "creating ext4 image ($SIZE)"
truncate -s "$SIZE" "$OUT.img"
mkfs.ext4 -F -q -L nikel "$OUT.img"
mkdir -p "$ROOT/build/mnt-rootfs"
mount -o loop "$OUT.img" "$ROOT/build/mnt-rootfs"
cp -a "$OUT"/. "$ROOT/build/mnt-rootfs/"
umount "$ROOT/build/mnt-rootfs"

say "compressing"
gzip -9 -c "$OUT.img" > "$OUT.img.gz"
say "wrote $OUT.img.gz ($(du -h "$OUT.img.gz" | cut -f1))"
