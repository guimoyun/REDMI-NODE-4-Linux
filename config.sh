# REDMI-NODE-4-Linux configuration
# All values can be overridden by environment variables, e.g.:
#   JOBS=4 ./build-kernel.sh
#   CMDLINE="..." ./build-standalone.sh bootfix

# --- Kernel source ---------------------------------------------------------
KERNEL_URL="${KERNEL_URL:-https://github.com/TechGigant/linux-nikel.git}"
KERNEL_TAG="${KERNEL_TAG:-nikel-7.4-rc5}"
KERNEL_SRC="${KERNEL_SRC:-${SRC:-}}"
EMBEDDED_DTB="${EMBEDDED_DTB:-}"

# --- Boot image customization ----------------------------------------------
# Stock LK only forwards the first 99 characters of cmdline.
#   CMDLINE="bootopt=64S3,32N2,64N2 lcm=1-nt35532_fhd_boe_vdo_lcm"
CMDLINE="${CMDLINE:-}"

# Optional replacements (paths to files):
#   KERNEL_GZ  - gzipped arm64 Image
#   RAMDISK_GZ - gzipped cpio initramfs
#   DTB        - stock DTB (197185 bytes) appended after the kernel gzip
KERNEL_GZ="${KERNEL_GZ:-}"
RAMDISK_GZ="${RAMDISK_GZ:-}"
DTB="${DTB:-}"

# Optional gzipped ext4 rootfs to reuse instead of running debootstrap again.
ROOTFS_IMG_GZ="${ROOTFS_IMG_GZ:-}"

# --- Output -----------------------------------------------------------------
OUT_DIR="${OUT_DIR:-dist}"
KEEP_WORK="${KEEP_WORK:-0}"
