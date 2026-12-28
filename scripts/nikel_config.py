#!/usr/bin/env python3
"""Trim an arm64 defconfig for nikel (MT6797), enable Clang ThinLTO, and
force-build every driver required by the reference mainline DTB in assets/.

Usage:
    python3 scripts/nikel_config.py \
        --dtb assets/embedded-nikel.dtb --src sources/linux-nikel \
        build/.config > build/.config.nikel
    mv build/.config.nikel build/.config && make olddefconfig

Reads a kernel .config from FILE or stdin. Only device-driver symbols are
trimmed; core subsystems are never disabled. A whitelist protects the drivers
needed by nikel's DTB, panel, USB NCM/ACM gadget, WiFi/BT, DRM and zram.
"""
import argparse
import os
import re
import struct
import sys

# Core framework symbols must stay enabled or their drivers cannot be built.
FRAMEWORK = {
    'INPUT', 'INPUT_TOUCHSCREEN', 'INPUT_MISC', 'INPUT_KEYBOARD', 'INPUT_LEDS',
    'IIO', 'IIO_BUFFER', 'IIO_TRIGGER', 'IIO_TRIGGERED_BUFFER', 'IIO_KFIFO_BUF',
    'SND', 'SND_SOC', 'SND_CORE', 'SND_PCM', 'SND_TIMER',
    'I2C', 'I2C_BOARDINFO', 'SPI', 'SPI_MASTER',
    'MFD', 'REGULATOR', 'CLK', 'COMMON_CLK', 'PINCTRL', 'PHY',
    'USB', 'USB_SUPPORT', 'USB_CORE', 'USB_GADGET', 'MMC', 'MMC_CORE', 'MMC_BLOCK',
    'LEDS_CLASS', 'PWM', 'BACKLIGHT_CLASS_DEVICE', 'BACKLIGHT_LCD_SUPPORT',
    'RTC_LIB', 'HWMON', 'THERMAL', 'CPU_THERMAL', 'NVMEM', 'EEPROM',
    'MEDIA_SUPPORT', 'MEDIA_RC_SUPPORT', 'MEDIA_I2C', 'MEDIA_PLATFORM_SUPPORT',
    'RC_CORE', 'V4L2_SUBDEV', 'VIDEO_DEV', 'VIDEO_V4L2', 'LIRC',
    'RFKILL', 'CFG80211', 'MAC80211', 'BT', 'POWER_SUPPLY', 'CRYPTO',
    'DMADEVICES', 'HID', 'SOUND', 'NET', 'INET', 'INET6', 'UNIX', 'NET_CORE',
    'BLOCK', 'EXT4_FS', 'PROC_FS', 'SYSFS', 'DRM', 'OF', 'SMP', 'ARM64',
}

KEEP = [
    r'^ARCH_MEDIATEK$', r'^ARM64$', r'^SMP$', r'^NUMA$',
    r'^PINCTRL_MT', r'^PINCTRL_MEDIATEK', r'^PINCTRL_SINGLE$',
    r'^DRM$', r'^DRM_MEDIATEK', r'^DRM_MIPI_DSI$',
    r'^DRM_PANEL$', r'^DRM_PANEL_BRIDGE$', r'^DRM_PANEL_NOVATEK_NT35532$',
    r'^DRM_PANFROST$', r'^DRM_CLIENT$', r'^DRM_CLIENT_SETUP$',
    r'^DRM_CLIENT_DEFAULT_FBDEV$', r'^DRM_FBDEV_EMULATION$',
    r'^DRM_BRIDGE$', r'^DRM_BRIDGE_CONNECTOR$', r'^DRM_LOADER$',
    r'^DRM_GEM', r'^DRM_SCHED$', r'^DRM_DISPLAY', r'^DRM_DP_HELPER$',
    r'^DRM_SYNC$', r'^DRM_VBLANK$',
    r'^REGULATOR_MT', r'^REGULATOR_FIXED$', r'^REGULATOR_VIRTUAL$',
    r'^REGULATOR_USERSPACE_CONSUMER$',
    r'^CLK_MT', r'^COMMON_CLK_MT', r'^CLK_FIXED', r'^CLK_GATE',
    r'^CLK_MUX', r'^CLK_DIVIDER', r'^CLK_COMPOSITE',
    r'^I2C_MT6577$', r'^SPI_MT', r'^SERIAL_8250', r'^SERIAL_MT',
    r'^MMC_MTK', r'^MMC_MMC$', r'^MMC_SD', r'^MMC_SDIO', r'^MMC_BLOCK$',
    r'^MMC_CORE', r'^MMC_OF$', r'^MMC_GPIO$',
    r'^USB_MTU3', r'^USB_XHCI_MTK', r'^USB_CONFIGFS', r'^USB_GADGET',
    r'^USB_LIBCOMPOSITE$', r'^USB_F_', r'^USB_SUPPORT$', r'^USB_CORE$',
    r'^USB_COMMON$', r'^USB_OTG', r'^PHY_MTK', r'^PHY_MEDIATEK',
    r'^PHY_GENERIC', r'^PHY_USB', r'^MIPI_DPHY',
    r'^EEPROM_AT24$', r'^TOUCHSCREEN_EDT_FT5X06$', r'^TOUCHSCREEN_ATMEL_MXT$',
    r'^TOUCHSCREEN_GOODIX', r'^BMI160_I2C$', r'^YAMAHA_YAS530$',
    r'^LTRF216A$', r'^IR_GPIO_TX$',
    r'^ZRAM$', r'^ZSMALLOC$', r'^SWAP$',
    r'^MEDIATEK_MT', r'^MTK_', r'^WLAN_MT', r'^BT_MTK', r'^BT_HCI_UART',
    r'^RFKILL', r'^CFG80211', r'^MAC80211', r'^WLAN_VENDOR_MEDIATEK',
    r'^NET_USB$', r'^USB_NET_CDC', r'^USB_NET_RNDIS', r'^USB_NET_NCM',
    r'^NET_CORE$', r'^INET$', r'^INET6$', r'^UNIX$', r'^NETFILTER$',
    r'^BRIDGE$', r'^VLAN$',
    r'^CRYPTO_AES', r'^CRYPTO_SHA', r'^CRYPTO_CRC32', r'^CRYPTO_HASH',
    r'^CRYPTO_SKCIPHER', r'^CRYPTO_AEAD', r'^CRYPTO_BLKCIPHER',
    r'^BATTERY_MT', r'^CHARGER_MT', r'^CPU_THERMAL$',
    r'^GPIO_MT', r'^GPIO_KEYS$',
    r'^LEDS_GPIO$', r'^LEDS_MT', r'^PWM_MT', r'^RTC_MT', r'^RTC_DRV_MT',
    r'^MTD$', r'^MTD_BLOCK$', r'^MTD_PART$', r'^MTD_OF$',
    r'^BLOCK$', r'^EXT4_FS', r'^TMPFS$',
    r'^PROC_FS$', r'^SYSFS$', r'^DEVTMPFS', r'^OVERLAY_FS',
    r'^SQUASHFS', r'^VFAT_FS', r'^FAT_FS',
    r'^LTO_CLANG', r'^SHADOW_CALL_STACK$', r'^SND_SOC_MT',
]

DROP = [
    r'^QCOM_', r'^INTERCONNECT_', r'^PCI', r'^ACPI',
    r'^PINCTRL_', r'^DRM_', r'^SND_', r'^SOUNDWIRE',
    r'^REGULATOR_', r'^CLK_', r'^COMMON_CLK_', r'^PHY_',
    r'^I2C_', r'^SPI_', r'^SERIAL_', r'^TTY_',
    r'^MMC_', r'^USB_', r'^NET_', r'^ETH_', r'^CAN_', r'^WLAN_',
    r'^BT_', r'^NFC_', r'^MEDIA_', r'^VIDEO_', r'^V4L2_',
    r'^IIO_', r'^HID_', r'^INPUT_', r'^RTC_', r'^WATCHDOG_',
    r'^GPIO_', r'^PWM_', r'^LEDS_', r'^MAILBOX_', r'^REMOTEPROC_',
    r'^RPMSG_', r'^SOC_', r'^PM_DOMAIN', r'^GENPD_', r'^RESET_',
    r'^DMA_', r'^CRYP', r'^CRYPTO_', r'^KEYS_', r'^TRUSTED_',
    r'^TEGRA', r'^IMX', r'^EXYNOS', r'^ROCKCHIP',
    r'^AMLOGIC', r'^SUNXI', r'^ALLWINNER', r'^BCM', r'^BRCM',
    r'^HISI', r'^MSM', r'^NVIDIA', r'^INTEL', r'^AMD',
    r'^XILINX', r'^RENESAS', r'^NXP', r'^FREESCALE',
]

NEVER_DROP = {
    'ARCH_MEDIATEK', 'ARM64', 'SMP', 'DRM', 'USB_SUPPORT', 'USB_CORE',
    'MMC_BLOCK', 'MMC_CORE', 'NET_CORE', 'INET', 'INET6', 'UNIX', 'BLOCK',
    'EXT4_FS', 'PROC_FS', 'SYSFS', 'ZRAM', 'ZSMALLOC',
}

# Drivers that have no DTB compatible but are required for the nikel system.
EXTRA_REQUIRED = [
    'CONFIG_ZRAM', 'CONFIG_ZSMALLOC',
    'CONFIG_DRM', 'CONFIG_DRM_MEDIATEK', 'CONFIG_DRM_PANEL_NOVATEK_NT35532',
    'CONFIG_DRM_PANFROST', 'CONFIG_DRM_MIPI_DSI', 'CONFIG_DRM_FBDEV_EMULATION',
    'CONFIG_BACKLIGHT_CLASS_DEVICE', 'CONFIG_BACKLIGHT_PWM',
    'CONFIG_REGULATOR_MT6351', 'CONFIG_BATTERY_MT6351',
    'CONFIG_CHARGER_MT6351_TYPE', 'CONFIG_MEDIATEK_MT6351_AUXADC',
    'CONFIG_SENSORS_MT6351_FGADC', 'CONFIG_RTC_DRV_MT6397',
    'CONFIG_MMC_MTK', 'CONFIG_PINCTRL_MT6797', 'CONFIG_MTK_MMSYS',
    'CONFIG_USB_MTU3', 'CONFIG_USB_MTU3_DUAL_ROLE',
    'CONFIG_USB_CONFIGFS', 'CONFIG_USB_CONFIGFS_NCM',
    'CONFIG_USB_CONFIGFS_ACM', 'CONFIG_USB_LIBCOMPOSITE',
    'CONFIG_USB_F_NCM', 'CONFIG_USB_F_ACM',
    'CONFIG_TOUCHSCREEN_EDT_FT5X06', 'CONFIG_TOUCHSCREEN_ATMEL_MXT',
    'CONFIG_TOUCHSCREEN_GOODIX', 'CONFIG_BMI160_I2C',
    'CONFIG_YAMAHA_YAS530', 'CONFIG_LTRF216A', 'CONFIG_IR_GPIO_TX',
    'CONFIG_LIRC', 'CONFIG_VIDEO_CAMERA_SENSOR', 'CONFIG_VIDEO_CAMERA_LENS',
    'CONFIG_VIDEO_DW9719', 'CONFIG_VIDEO_S5K3L8', 'CONFIG_VIDEO_S5K5E8',
    'CONFIG_VIDEO_MT6797_SENINF', 'CONFIG_LEDS_LM3643',
    'CONFIG_GENERIC_ADC_THERMAL', 'CONFIG_REGULATOR_FIXED',
    'CONFIG_USB_XHCI_HCD', 'CONFIG_USB_XHCI_MTK', 'CONFIG_I2C_MT65XX',
    'CONFIG_SND_SOC_MT6797_MT6351',
]

# Server/virtualization/storage subsystems absent on nikel (eMMC, no Xen,
# no virtio, no SCSI/SATA/UFS, no kexec crash dump). Disabling these keeps
# the uncompressed Image within the stock LK 28 MiB limit.
EXTRA_DISABLE = [
    'CONFIG_XEN', 'CONFIG_XEN_DOM0', 'CONFIG_XEN_BLKDEV_FRONTEND',
    'CONFIG_XEN_NETDEV_FRONTEND', 'CONFIG_XEN_FBDEV_FRONTEND',
    'CONFIG_XEN_BALLOON', 'CONFIG_XEN_BALLOON_MEMORY_HOTPLUG',
    'CONFIG_XEN_SCRUB_PAGES_DEFAULT', 'CONFIG_XEN_DEV_EVTCHN',
    'CONFIG_XEN_BACKEND', 'CONFIG_XENFS', 'CONFIG_XEN_COMPAT_XENFS',
    'CONFIG_XEN_SYS_HYPERVISOR', 'CONFIG_XEN_XENBUS_FRONTEND',
    'CONFIG_XEN_GNTDEV', 'CONFIG_XEN_GRANT_DEV_ALLOC',
    'CONFIG_SWIOTLB_XEN', 'CONFIG_XEN_PRIVCMD', 'CONFIG_XEN_EFI',
    'CONFIG_VIRTIO', 'CONFIG_VIRTIO_MENU', 'CONFIG_VIRTIO_ANCHOR',
    'CONFIG_VIRTIO_BLK', 'CONFIG_VIRTIO_NET', 'CONFIG_VIRTIO_CONSOLE',
    'CONFIG_VIRTIO_BALLOON', 'CONFIG_VIRTIO_MMIO',
    'CONFIG_SCSI', 'CONFIG_SCSI_MOD', 'CONFIG_SCSI_COMMON',
    'CONFIG_SCSI_DMA', 'CONFIG_BLK_DEV_SD', 'CONFIG_BLK_DEV_BSG',
    'CONFIG_BLK_DEV_BSG_COMMON', 'CONFIG_BLK_DEV_BSGLIB',
    'CONFIG_BLK_DEV_INTEGRITY', 'CONFIG_SCSI_LOWLEVEL',
    'CONFIG_SCSI_SAS_ATTRS', 'CONFIG_SCSI_SAS_LIBSAS',
    'CONFIG_SCSI_SAS_ATA', 'CONFIG_SCSI_SAS_HOST_SMP',
    'CONFIG_SCSI_HISI_SAS', 'CONFIG_SCSI_UFSHCD', 'CONFIG_SCSI_UFS_BSG',
    'CONFIG_SCSI_UFS_CRYPTO', 'CONFIG_SCSI_UFSHCD_PLATFORM',
    'CONFIG_SCSI_UFS_MEDIATEK', 'CONFIG_SCSI_UFS_HISI',
    'CONFIG_SCSI_UFS_EXYNOS', 'CONFIG_SCSI_UFS_ROCKCHIP',
    'CONFIG_SCSI_UFS_VARIABLE_SG_ENTRY_SIZE',
    'CONFIG_ATA', 'CONFIG_ATA_VERBOSE_ERROR', 'CONFIG_ATA_FORCE',
    'CONFIG_ATA_SFF', 'CONFIG_ATA_BMDMA',
    'CONFIG_KEXEC', 'CONFIG_KEXEC_FILE', 'CONFIG_KEXEC_CORE',
    'CONFIG_CRASH_DUMP', 'CONFIG_MEMTEST', 'CONFIG_TRACE_GPU_MEM',
    'CONFIG_BPF_SYSCALL', 'CONFIG_BPF_JIT', 'CONFIG_BPF_JIT_DEFAULT_ON',
    'CONFIG_BPF_UNPRIV_DEFAULT_OFF', 'CONFIG_BPF_CRYPTO',
    'CONFIG_NETFILTER_BPF_LINK',
]

keep_re = [re.compile(p) for p in KEEP]
drop_re = [re.compile(p) for p in DROP]


def is_kept(name):
    return name in NEVER_DROP or name in FRAMEWORK or any(r.match(name) for r in keep_re)


def is_dropped(name):
    return name not in NEVER_DROP and name not in FRAMEWORK and not is_kept(name) \
        and any(r.match(name) for r in drop_re)


def read_dt_compatibles(dtb_path):
    d = open(dtb_path, 'rb').read()
    magic, total, off_s, off_st, off_r, ver, lc, bcpu, sz_st, sz_s = \
        struct.unpack('>10I', d[:40])
    assert magic == 0xd00dfeed, 'not a DTB: ' + dtb_path
    strings = d[off_st:off_st + sz_st]
    s = d[off_s:off_s + sz_s]
    def cstr(b, off):
        e = b.find(b'\0', off)
        return b[off:e].decode('utf-8', 'replace')
    pos = 0
    comps = set()
    while pos < len(s):
        tok, = struct.unpack('>I', s[pos:pos + 4]); pos += 4
        if tok == 1:
            n = cstr(s, pos)
            pos = (pos + len(n) + 1 + 3) // 4 * 4
        elif tok == 2:
            pass
        elif tok == 3:
            plen, noff = struct.unpack('>II', s[pos:pos + 8]); pos += 8
            pn = cstr(strings, noff)
            val = s[pos:pos + plen]
            pos = (pos + plen + 3) // 4 * 4
            if pn == 'compatible':
                for v in val.rstrip(b'\0').decode('utf-8', 'replace').split('\0'):
                    if v: comps.add(v)
        elif tok == 9:
            break
        else:
            break
    return comps


# Generic bindings appear in hundreds of unrelated drivers; framework options
# cover them, so exclude them from the compatible -> driver reverse mapping.
GENERIC_COMPAT = {
    'fixed-clock', 'fixed-factor-clock', 'regulator-fixed',
    'regulator-haptic', 'gpio-keys', 'gpio-leds', 'gpio-usb-b-connector',
    'syscon', 'simple-bus', 'simple-mfd', 'arm,armv8-timer',
    'arm,psci-0.2', 'arm,gic-v3', 'arm,cortex-a53', 'arm,cortex-a72',
}


def dtb_required_symbols(dtb_path, kernel_src):
    """Map vendor-specific DTB compatibles -> driver .c files -> CONFIG_ symbols."""
    comps = {c for c in read_dt_compatibles(dtb_path)
             if ',' in c and c not in GENERIC_COMPAT and not c.startswith('local,')}
    drivers = os.path.join(kernel_src, 'drivers')
    need_objs = {}  # dir -> set(obj names)
    for root, _, files in os.walk(drivers):
        for f in files:
            if not f.endswith('.c'):
                continue
            path = os.path.join(root, f)
            try:
                text = open(path, errors='ignore').read()
            except OSError:
                continue
            if any(c in text for c in comps):
                need_objs.setdefault(root, set()).add(f[:-2] + '.o')
    symbols = set()
    for root, objs in need_objs.items():
        mk = os.path.join(root, 'Makefile')
        if not os.path.isfile(mk):
            continue
        for line in open(mk, errors='ignore'):
            m = re.match(r'obj-\$\((CONFIG_[A-Z0-9_]+)\)\s*\+=\s*(.*)', line.strip())
            if not m:
                continue
            for tok in m.group(2).split():
                if tok in objs:
                    symbols.add(m.group(1))
    return symbols


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('config', nargs='?', help='input .config (default: stdin)')
    ap.add_argument('--dtb', help='reference embedded-nikel.dtb to derive required drivers')
    ap.add_argument('--src', help='path to kernel source tree (for Makefile mapping)')
    args = ap.parse_args()

    src = open(args.config) if args.config else sys.stdin
    out = []
    for line in src:
        m = re.match(r'^CONFIG_([A-Za-z0-9_]+)=([ym])$', line.rstrip('\n'))
        if m:
            name, val = m.group(1), m.group(2)
            if val == 'm':
                # The system carries only 4 out-of-tree vendor .ko modules;
                # no in-tree loadable modules are shipped. Keep whitelisted
                # drivers built-in (=y) and drop all other modules.
                if is_kept(name):
                    out.append('CONFIG_%s=y\n' % name)
                else:
                    out.append('# CONFIG_%s is not set\n' % name)
            elif is_dropped(name):
                out.append('# CONFIG_%s is not set\n' % name)
            else:
                out.append(line)
        else:
            out.append(line)

    required = set(EXTRA_REQUIRED)
    if args.dtb and args.src:
        required |= dtb_required_symbols(args.dtb, args.src)
    out.append('\n# nikel build overrides\n')
    for sym in sorted(required):
        out.append('%s=y\n' % sym)
    out += [
        'CONFIG_LTO_CLANG_THIN=y\n',
        '# CONFIG_LTO_CLANG_FULL is not set\n',
        'CONFIG_CC_OPTIMIZE_FOR_SIZE=y\n',
        '# CONFIG_CC_OPTIMIZE_FOR_PERFORMANCE is not set\n',
        'CONFIG_LOCALVERSION="-nikel-g8289e0840166-dirty"\n',
        '# CONFIG_LOCALVERSION_AUTO is not set\n',
        '# CONFIG_IKCONFIG is not set\n',
    ]
    for sym in EXTRA_DISABLE:
        out.append('# %s is not set\n' % sym)
    sys.stdout.writelines(out)


if __name__ == '__main__':
    main()
