# REDMI-NODE-4-Linux

红米 Note 4 联发科版（**nikel** / MT6797M / Helio X20）主线 Linux + Debian 13 的 **TWRP 刷机包与一键构建器**。

- 内核：[TechGigant/linux-nikel](https://github.com/TechGigant/linux-nikel)（`nikel-7.4-rc5`，commit `8289e0840`）从源码自编译，clang-19 + LLD + ThinLTO + `-Os`
- 系统：Debian 13（trixie）arm64，由 `debootstrap` 自建
- 硬件资产：`assets/` 自包含（原厂 stock DTB、initramfs、4 个 MTK 闭源 `.ko`、固件、`minidhcp` 与 `nikel-*` 服务）

**完全自包含：构建不需要任何外部刷机包**，只需本仓库、内核源码与 Debian 仓库。

> ⚠️ **仅适用于红米 Note 4 联发科版（nikel / MT6797M）**。骁龙版 mido 硬件完全不同，刷入会变砖；安装器会校验设备型号并拒绝非 nikel 设备。刷机前请备份，完整包会清空 `userdata`。

## 刷机包下载

现成 TWRP 包在 [Releases](https://github.com/guimoyun/REDMI-NODE-4-Linux/releases)（GitHub 仓库单文件上限 100 MiB，因此 220 MiB 的完整包作为 Release 附件提供）：

| 包 | 大小 | 写入分区 | userdata |
|---|---|---|---|
| `nikel-linux-standalone-full-TWRP.zip` | 220 MiB | `boot` (`mmcblk0p21`) + `userdata` (`mmcblk0p29`) | **清空** |
| `nikel-linux-standalone-bootfix-TWRP.zip` | 16 MiB | 仅 `boot` (`mmcblk0p21`) | 保留 |

详细刷机、NCM 连接（`10.15.19.82` / `10.15.19.100`）、WiFi 与排障步骤见 [docs/INSTALL.md](docs/INSTALL.md)。

### 参考镜像归档（`v2-reference`）

最初用于提取硬件资产（initramfs、stock DTB、MTK 闭源模块、固件、`minidhcp`）的 tadaki `nikel-linux-v2-TWRP.zip` 已归档在 [Release v2-reference](https://github.com/guimoyun/REDMI-NODE-4-Linux/releases/tag/v2-reference)，仅作溯源与历史参考；**本项目构建不依赖它们**，日常使用请用上面的 `v1.0` standalone 包。

| 归档文件 | SHA-256 |
|---|---|
| `nikel-linux-v2-full-TWRP.zip`（438 MiB） | `72959dc15e08c17a3c5f27a0d95429ffe5e0469dce69148965312e072cecd697` |
| `nikel-linux-v2-bootfix-TWRP.zip`（14 MiB） | `b33c18afd5e81ce6cc7a14a3eb4514e9435c256407541aed6e964a57de507849` |

原始上游 v2 基础包 SHA-256：`507ce6e7cc5896fa677f4dfc63d89a59250a5659512a4b4a0070ac5a540e2dba`。资产来源与 DTB 差异分析见 [patches/dtb-delta.md](patches/dtb-delta.md)。

## 一键构建

需要 x86_64 Debian/Ubuntu 主机、约 6 GB 可用空间与网络：

```sh
sudo apt install clang-19 lld-19 llvm-19 gcc-aarch64-linux-gnu \
    debootstrap qemu-user-static e2fsprogs zip unzip gzip python3

./build-kernel.sh          # 自动克隆/编译内核 -> dist/Image.gz
./build-standalone.sh all  # 自建 Debian 13 rootfs + 从零构造 boot.img + TWRP 包
```

也可以只出某个包：

```sh
./build-standalone.sh bootfix   # 仅 boot 修复包（用已有 dist/Image.gz）
./build-standalone.sh full      # 仅完整包
```

产物在 `dist/`。安装器先把 zip 暂存到 `/tmp` 再操作分区，因此**包放外置 microSD 或手机内部存储都能刷**；rootfs 流式写入，不占临时空间。

## 一键更新（跟进上游内核）

```sh
./update.sh                       # 同步源码 -> 核对 DTB -> 编译内核 -> 重建全部包
SKIP_KERNEL_SYNC=1 ./update.sh    # 已有源码时跳过同步
JOBS=4 ./update.sh                # 指定编译并行度
```

`update.sh` 依次执行：

1. `scripts/sync-kernel.sh` 浅克隆/快进 `TechGigant/linux-nikel`，commit 记入 `sources/kernel.version`（源码树不入库）
2. `scripts/check_dtb_delta.sh` 将源码 DTB 与 `assets/embedded-nikel.dtb` 逐属性比对，输出 17 处运行时差异，详见 [patches/dtb-delta.md](patches/dtb-delta.md)
3. `build-kernel.sh` 用 clang-19 + LLD + ThinLTO 编译 Image，拒绝超过原厂 LK 28 MiB 上限的结果
4. `build-standalone.sh all` 重建完整包与修复包，并打印 SHA-256

## 自定义构建

通过环境变量覆盖 `config.sh`：

```sh
# 自定义 cmdline（注意原厂 LK 只传前 99 字符）
CMDLINE="bootopt=64S3,32N2,64N2 lcm=1-nt35532_fhd_boe_vdo_lcm" ./build-standalone.sh bootfix

# 指定内核源码树或编译并行度
KERNEL_SRC=/path/to/linux-nikel JOBS=4 ./build-kernel.sh

# 合并额外 Kconfig 片段
EXTRA_CONFIG=my.config ./build-kernel.sh

# 复用已构建的 rootfs 镜像，跳过 debootstrap
ROOTFS_IMG_GZ=/path/to/debian-rootfs.img.gz ./build-standalone.sh full
```

`scripts/bootimg.py` 可单独检查 / 拆解 / 从零构造 Android v0 `boot.img`：

```sh
python3 scripts/bootimg.py extract boot.img work/
python3 scripts/bootimg.py create assets/boot-header.json Image.gz assets/ramdisk.gz boot.img --dtb assets/stock.dtb
```

## GitHub Actions 云端构建

**Actions → Build nikel standalone TWRP packages → Run workflow** 选择 `target`（`all` / `full` / `bootfix`）、可选 `cmdline` 与是否同步源码，完成后从 Artifacts 下载 `dist/*.zip`。推送 `main` 分支也会自动构建。

## 实测构建结果（2026-12-27，clang-19 + ld.lld-19）

| 项 | 结果 |
|---|---|
| 内核 Image | **28,273,152 B（26.96 MiB）**，低于 LK 28 MiB 上限（余量 1.04 MiB） |
| 版本串 | `7.4.0-rc5-nikel-g8289e0840166-dirty` |
| 编译器 | Debian clang 19.1.7 + LLD 19.1.7，ThinLTO + `-Os` |
| 配置 | `y=2181 / m=27`，由 `assets/embedded-nikel.dtb` 的 124 个 `compatible` 反推驱动，禁用 Xen/VirtIO/SCSI/UFS 等无关子系统 |
| Debian rootfs | `debootstrap --arch=arm64 trixie`，205 MiB 压缩，含 4 个 MTK 厂商 `.ko`、固件、`minidhcp` 与全部 `nikel-*` 服务 |
| 完整包 | `nikel-linux-standalone-full-TWRP.zip`，220 MiB |
| boot 修复包 | `nikel-linux-standalone-bootfix-TWRP.zip`，16 MiB |

实机验证建议：先刷 16 MiB 的 `bootfix` 包（只写 `mmcblk0p21`，不清数据），确认能启动、USB 拿到 `10.15.19.100`；再决定是否刷完整包。

## 发布新版本

刷机包不入库，通过 Release 附件发布：

```sh
GITHUB_TOKEN=ghp_xxx ./scripts/publish_release.sh guimoyun REDMI-NODE-4-Linux v1.0 \
    dist/nikel-linux-standalone-full-TWRP.zip \
    dist/nikel-linux-standalone-bootfix-TWRP.zip
```

Token 需 `Contents: Read and write` 与 `Workflows: Read and write` 权限。

## 分区与已知问题

| 分区 | 内容 |
|---|---|
| `mmcblk0p21` | `boot.img`（kernel gzip + initramfs + 197,185 B stock DTB） |
| `mmcblk0p29` | Debian 13 根文件系统（ext4，安装时 `resize2fs` 扩展到整个 userdata） |

- 原厂 LK 限制：内核解压后 ≤ 28 MiB；cmdline 只传前 99 字符；追加的 DTB 必须是 stock DTB。
- 若安装器提示 `resize2fs failed`，系统仍能以 1.5 GB 根分区启动，进 Debian 后执行 `resize2fs /dev/block/mmcblk0p29` 在线扩容即可。
- 开机 30 秒后 `nikel-screen-off.service` 自动熄屏，属省电设计，`nikel-screen on` 点亮。
- WiFi 用 `nikel-wifi`，未安装 NetworkManager（`nmcli` 不存在属正常）。
- 显示排障现状：LK 已在 cmdline 传入 `lcm=1-nt35532_fhd_boe_vdo_lcm`，驱动匹配成功，但 `avdd/vci/vddi/avee` 四路电源在内核中均为 dummy regulator；黑屏根因仍在定位中。

## 致谢

- [TechGigant/linux-nikel](https://github.com/TechGigant/linux-nikel) — 主线内核树
- tadaki — 初始硬件资产（initramfs、`minidhcp`、DTB、MTK 闭源模块与固件）的参考来源
- GengWei1997/linux-xiaomi-raphael-uboot — NCM 方案参考
- postmarketOS / Nura — 固定名引导、GPT 镜像思路
