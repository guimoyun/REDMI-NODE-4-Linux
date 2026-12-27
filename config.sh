# nikel-linux-builder configuration
# All values can be overridden by environment variables, e.g.:
#   BASE_URL=https://example.com/nikel-linux-v2-TWRP.zip ./build.sh all

# --- Base image -------------------------------------------------------------
# The verified v2 TWRP package (434 MiB). It is NOT stored in git because
# GitHub limits single files to 100 MiB. Put it in payload/ or set BASE_URL.
BASE_ZIP="${BASE_ZIP:-}"
BASE_URL="${BASE_URL:-}"
BASE_SHA256="${BASE_SHA256:-}"

# Known-good v2 hashes (for sanity checks, not enforced by default)
V2_ZIP_SHA256="${V2_ZIP_SHA256:-507ce6e7cc5896fa677f4dfc63d89a59250a5659512a4b4a0070ac5a540e2dba}"
V2_BOOT_SHA256="${V2_BOOT_SHA256:-690976e9b765b65eaeebdce4d9b0ad0c9fd8200497ff53696fff1b0cff3323bb}"
V2_ROOTFS_SHA256="${V2_ROOTFS_SHA256:-909f6126b68a50635126ae5f24d85aa5111d7605d6c847bbfdc22d05e1829039}"

# --- Boot image customization ----------------------------------------------
# Leave CMDLINE empty to keep the exact cmdline from the base boot.img.
# Stock LK only forwards the first 99 characters. Example:
#   CMDLINE="bootopt=64S3,32N2,64N2 lcm=1-nt35596_fhd_tianma_phantom"
CMDLINE="${CMDLINE:-}"

# Optional replacements (paths to files):
#   KERNEL_GZ  - gzipped arm64 Image, optionally with stock DTB appended
#   RAMDISK_GZ - gzipped cpio initramfs
#   DTB        - stock DTB (197185 bytes) appended after the kernel gzip
KERNEL_GZ="${KERNEL_GZ:-}"
RAMDISK_GZ="${RAMDISK_GZ:-}"
DTB="${DTB:-}"

# Optional directory of files to inject into the Debian rootfs (ext4 image).
# Requires debugfs (e2fsprogs). Empty = payload rootfs used unchanged.
ROOTFS_OVERLAY="${ROOTFS_OVERLAY:-}"

# --- Output -----------------------------------------------------------------
OUT_DIR="${OUT_DIR:-dist}"
KEEP_WORK="${KEEP_WORK:-0}"
