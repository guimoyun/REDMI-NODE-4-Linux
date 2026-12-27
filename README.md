# nikel-linux-builder

红米 Note 4 联发科版（**nikel** / MT6797M / Helio X20）主线 Linux + Debian 13 的 **TWRP 刷机包一键构建器**。

基于 [TechGigant/linux-nikel](https://github.com/TechGigant/linux-nikel)（`nikel-7.4-rc5`，commit `8289e0840`）与 tadaki 的 `nikel-linux-v2-TWRP.zip`。一条命令产出可直接从 SD 卡经 TWRP 安装的完整包与修复包。

> ⚠️ **仅适用于红米 Note 4 联发科版（nikel / MT6797M）**。骁龙版 mido 硬件完全不同，刷入会变砖；安装器会校验设备型号并拒绝非 nikel 设备。刷机前请备份，完整包会清空 `userdata`。

## 快速开始

### 1. 准备基础包（434 MiB）

GitHub 单文件上限 100 MiB，因此基础包不入库。任选其一：

```bash
# 方式 A：把 nikel-linux-v2-TWRP.zip 放到 payload/ 下
cp /path/to/nikel-linux-v2-TWRP.zip payload/

# 方式 B：用直链，构建时自动下载
export BASE_URL="https://example.com/nikel-linux-v2-TWRP.zip"
```

基础包 SHA-256 应为 `507ce6e7cc5896fa677f4dfc63d89a59250a5659512a4b4a0070ac5a540e2dba`。

### 2. 一键构建

```sh
./build.sh            # 默认：完整包 + boot 修复包
./build.sh full       # 只构建完整包
./build.sh bootfix    # 只构建 boot 修复包
./build.sh all        # 完整包 + 修复包 + 三个 lcm 显示变体
```

产物在 `dist/`：

| 产物 | 写入分区 | 数据 | 用途 |
|---|---|---|---|
| `nikel-linux-v2-full-TWRP.zip` | `boot` (`mmcblk0p21`) + `userdata` (`mmcblk0p29`) | **清空 userdata** | 完整重装 Debian 13 |
| `nikel-linux-v2-bootfix-TWRP.zip` | 仅 `boot` | 保留 | 恢复已验证的内核 / initramfs (`minidhcp`) / stock DTB |
| `nikel-displayfix-<tag>-TWRP.zip` | 仅 `boot` | 保留 | 自定义 cmdline `lcm=` 参数 |

完整包安装器先把 zip 暂存到 `/tmp` 再卸载 `/data`、`/sdcard`，所以**包放外置 microSD 或手机内部存储都能刷**；rootfs 流式写入，不占临时空间。

### 3. 刷入

1. zip 拷到 FAT32（MBR）格式的 SD 卡。
2. 进 TWRP → 安装 → 选择 zip → 滑动确认。
3. 重启系统。插 USB 线后电脑获得 `10.15.19.100`，手机为 `10.15.19.82`：

```sh
ssh root@10.15.19.82          # 密码 2026128
nikel-wifi join "SSID" "PASS"
nikel-screen on | off | status | brightness N
```

## 自定义构建

通过环境变量覆盖 `config.sh` 中的值：

```sh
# 修改 boot.cmdline（注意原厂 LK 只传前 99 字符）
CMDLINE="bootopt=64S3,32N2,64N2 lcm=1-nt35596_fhd_tianma_phantom" ./build.sh bootfix

# 用自己编译的内核替换 kernel，保留 v2 的 initramfs 与 stock DTB
KERNEL_GZ=dist/Image.gz ./build.sh bootfix

# 替换 initramfs 或 stock DTB
RAMDISK_GZ=my-ramdisk.gz DTB=stock.dtb ./build.sh bootfix

# 往 Debian rootfs 注入自定义文件（需要 debugfs）
ROOTFS_OVERLAY=overlay/ ./build.sh full
```

`scripts/bootimg.py` 可单独检查 / 拆解 / 无损重建 Android v0 `boot.img`：

```sh
python3 scripts/bootimg.py info dist/../payload/nikel/boot.img
python3 scripts/bootimg.py extract boot.img work/
```

不带任何覆盖参数构建时，`boot.img` 与 v2 原包**逐字节一致**（SHA-256 `690976e9…3323bb`）。

## 可选：从源码编译内核

```sh
./build-kernel.sh                     # GCC arm64 defconfig
CC=clang ./build-kernel.sh            # clang + LLD
EXTRA_CONFIG=/path/extra.config ./build-kernel.sh
KERNEL_GZ=dist/Image.gz ./build.sh bootfix
```

脚本会自动拒绝超过原厂 LK 28 MiB 上限的 Image。**注意**：v2 镜像使用 Android clang 20 + LTO，并依赖未公开的 `configs/nikel-linux-extra.config` 与内置 DT override 补丁；仅用公开 defconfig 编出的内核不保证能正常启动或点亮屏幕。这一步面向内核开发，普通刷机不需要。

## GitHub Actions 云端一键构建

在仓库 **Actions → Build nikel TWRP packages → Run workflow** 中填入基础包直链 `base_url`、目标 `target` 和可选 `cmdline`，完成后从 Artifacts 下载 `dist/*.zip`。

推送到自己的 GitHub：

```sh
GITHUB_TOKEN=ghp_xxx ./push-to-github.sh <your-github-username>
```

## 分区与已知问题

| 分区 | 内容 |
|---|---|
| `mmcblk0p21` | `boot.img`（kernel gzip + initramfs + 197,185 B stock DTB） |
| `mmcblk0p29` | Debian 13 根文件系统（ext4，约 54 GB） |

- 原厂 LK 限制：内核解压后 ≤ 28 MiB；cmdline 只传前 99 字符；追加的 DTB 必须是 stock DTB。
- 若安装器提示 `resize2fs failed`，系统仍能以 1.5 GB 根分区启动，进 Debian 后执行 `resize2fs /dev/block/mmcblk0p29` 在线扩容即可。
- 开机 30 秒后 `nikel-screen-off.service` 自动熄屏，属省电设计，`nikel-screen on` 点亮。
- WiFi 用 `nikel-wifi`，未安装 NetworkManager（`nmcli` 不存在属正常）。
- 显示排障现状：LK 已在 cmdline 传入 `lcm=1-nt35532_fhd_boe_vdo_lcm`，驱动匹配成功，但 `avdd/vci/vddi/avee` 四路电源在内核中均为 dummy regulator；黑屏根因仍在定位中。

## 致谢

- [TechGigant/linux-nikel](https://github.com/TechGigant/linux-nikel) — 主线内核树
- tadaki — `nikel-linux-v2-TWRP.zip` 镜像、initramfs、rootfs 与 `minidhcp`
- GengWei1997/linux-xiaomi-raphael-uboot — NCM 方案参考
- postmarketOS / Nura — 固定名引导、GPT 镜像思路
