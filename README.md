# REDMI-NODE-4-Linux

红米 Note 4 联发科版（**nikel** / MT6797M / Helio X20）主线 Linux + Debian 13 的 **TWRP 刷机包与一键构建器**。

基于 [TechGigant/linux-nikel](https://github.com/TechGigant/linux-nikel)（`nikel-7.4-rc5`，commit `8289e0840`）。内核从源码自编译，Debian 13 由 `debootstrap` 自建；仓库内 `assets/` 保存了必要的硬件资产，**构建不再依赖 v2 基础包**。一条命令产出可直接从 SD 卡经 TWRP 安装的完整包与修复包。

> ⚠️ **仅适用于红米 Note 4 联发科版（nikel / MT6797M）**。骁龙版 mido 硬件完全不同，刷入会变砖；安装器会校验设备型号并拒绝非 nikel 设备。刷机前请备份，完整包会清空 `userdata`。

## 刷机包下载

现成的 TWRP 包放在本仓库 [Releases](https://github.com/guimoyun/REDMI-NODE-4-Linux/releases)（GitHub 仓库内单文件上限 100 MiB，因此 220 MiB 的完整包只作为 Release 附件提供）：

| 包 | 说明 |
|---|---|
| `nikel-linux-standalone-full-TWRP.zip` | 220 MiB，自编译内核 + 自建 Debian 13，清空 `userdata` |
| `nikel-linux-standalone-bootfix-TWRP.zip` | 16 MiB，仅替换 `boot`，保留数据与系统 |

详细刷机、NCM 连接、WiFi 与排障步骤见 [docs/INSTALL.md](docs/INSTALL.md)。

## 复现 v2 构建（可选，需要 v2 基础包）

不依赖 v2 的自包含构建见下文 [完全自包含构建](#完全自包含构建不依赖-v2-整包)，推荐优先使用。

### 1. 准备基础包（434 MiB）

GitHub 单文件上限 100 MiB，但 Release 资产上限 2 GiB，因此基础包不入库、改放 Release。任选其一：

```bash
# 方式 A（推荐）：上传一次到本仓库 Release v2，之后本地和 Actions 都自动下载
GITHUB_TOKEN=ghp_xxx ./scripts/upload_release.sh guimoyun /path/to/nikel-linux-v2-TWRP.zip

# 方式 B：把 zip 放到 payload/ 下
cp /path/to/nikel-linux-v2-TWRP.zip payload/

# 方式 C：用直链，构建时自动下载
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

详细步骤见 [docs/INSTALL.md](docs/INSTALL.md)。简要：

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
python3 scripts/bootimg.py info boot.img
python3 scripts/bootimg.py extract boot.img work/
```

不带任何覆盖参数构建时，`boot.img` 与 v2 原包**逐字节一致**（SHA-256 `690976e9…3323bb`）。

## 从 v2 原包提取素材

```sh
./scripts/extract_base.sh extracted/
```

可从已验证的 v2 包中提取全部可复用组件：

| 产物 | 说明 |
|---|---|
| `kernel.gz` / `kernel.raw` | 已编译内核（9.0 MiB gzip / 20.0 MiB Image） |
| `ramdisk.gz` | initramfs（含 `init`、`minidhcp`、WiFi/蓝牙固件） |
| `stock.dtb` | 197,185 B 原厂 DTB，追加在 kernel gzip 后供 LK 使用 |
| `embedded-nikel.dtb` | 46,016 B v2 内核内嵌的完整主线 nikel DTB |
| `rootfs.img.gz` | Debian 13 根文件系统 |
| `modules.txt` | 外置 `.ko` 清单（仅 `mtk_wmt`、`btmtk_stp`、`wlan_gen3`、`mtk_btif` 四个厂商 WiFi/蓝牙模块，其余驱动全内建） |

与公开源码 DTB 逐属性对比后，v2 的 DT override 只有 **17 处差异**，详见 [patches/v2-dtb-delta.md](patches/v2-dtb-delta.md)。因此不存在未公开的 DTB/面板补丁；真正无法逐字恢复的只有 `configs/nikel-linux-extra.config` 的文本（镜像未开 `CONFIG_IKCONFIG`），但可依据内嵌 DTB、模块清单和内核驱动字符串重建功能等价配置。

用提取出的组件打包自己编译的内核：

```sh
KERNEL_GZ=dist/Image.gz RAMDISK_GZ=extracted/ramdisk.gz DTB=extracted/stock.dtb ./build.sh bootfix
```

## 一键更新（复现 v2 + 跟进上游内核）

```sh
./update.sh                       # 同步内核源码 → 提取素材 → 对比 DTB → 构建全部包 → 校验哈希
SKIP_KERNEL_SYNC=1 ./update.sh    # 已有源码时跳过同步
```

`update.sh` 做五件事：

1. `scripts/sync-kernel.sh` 浅克隆/快进 `TechGigant/linux-nikel`（`nikel-7.4-rc5`），把 commit 记入 `sources/kernel.version`。源码树约 2.1 GB，不入库，按需同步。
2. `scripts/extract_base.sh` 从 v2 基础包提取 kernel、initramfs、stock DTB、内嵌主线 DTB、rootfs 与模块清单。
3. `scripts/check_dtb_delta.sh` 编译源码 DTB 并与 v2 内嵌 DTB 逐属性比对（预期 17 处运行时差异）。
4. `./build.sh all` 重建全部 TWRP 包。
5. 校验 `boot.img` 与 `rootfs.img.gz` 的 SHA-256；无自定义覆盖时输出 `REPRODUCIBLE: byte-for-byte identical to v2`。

以后上游内核有新 commit，只需 `./update.sh` 即可同步源码、核对 DTB 差异并重新出包；若要用新内核替换 v2 的 Image，再走下面的 `build-kernel.sh` + `KERNEL_GZ`。

## 完全自包含构建（不依赖 v2 整包）

仓库内的 `assets/`（约 7.5 MiB）已一次性保存了 v2 中无法从公开源码生成的硬件相关资产，之后构建**不再需要 434 MiB 的 v2 基础包**：

| 资产 | 用途 |
|---|---|
| `assets/stock.dtb` | 原厂 LK 要求追加的 197,185 B stock DTB |
| `assets/ramdisk.gz` + `boot-header.json` | initramfs（USB NCM/ACM gadget、`minidhcp`）与 boot.img 头参数 |
| `assets/embedded-nikel.dtb` | 46,016 B v2 内核内嵌主线 DTB，用于反推必需驱动 |
| `assets/vendor/*.ko`、`firmware/*` | 4 个 MT6797 闭源 WiFi/蓝牙模块与固件 |
| `assets/sbin/minidhcp`、`scripts/*`、`systemd/*` | USB DHCP 服务器、`nikel-wifi` / `nikel-screen` 等自研脚本与服务 |

```sh
./build-kernel.sh          # 从源码编译内核（clang-19 + ThinLTO + DTB 派生配置）
./build-standalone.sh all  # 自建 Debian 13 rootfs + 从零生成 boot.img + TWRP 包
# 或只重建 boot 修复包：./build-standalone.sh bootfix
```

- `scripts/nikel_config.py` 从 `embedded-nikel.dtb` 的 124 个 `compatible` 自动反推驱动并全部内建（`=y`），裁掉 arm64 defconfig 里大量其他厂商驱动（191 个 PINCTRL、38 个 ACPI、45 个 QCOM 等），启用 `CONFIG_LTO_CLANG_THIN`，并对齐 `CONFIG_LOCALVERSION` 到 `7.4.0-rc5-nikel-g8289e0840166-dirty`。
- `scripts/bootimg.py create` 从 `assets/boot-header.json` 从零构造 Android v0 `boot.img`，已验证可与 v2 原 `boot.img` 逐字节一致。
- `scripts/build_rootfs.sh` 用 `debootstrap --arch=arm64 trixie` 从 Debian 仓库构建最小系统，安装 SSH/WiFi/蓝牙/NCM/Mesa 等包，再注入 `assets/` 的固件、模块与 nikel 服务，生成 ext4 镜像并 gzip。
- 两个脚本都会拒绝超过原厂 LK 28 MiB 上限的 Image；需要重新提取资产时运行 `./scripts/extract_assets.sh <v2-zip>`。

### 实测构建结果（2026-12-27，编译机 clang-19 + ld.lld-19）

| 项 | 结果 |
|---|---|
| 内核 Image | **28,273,152 B（26.96 MiB）**，低于 LK 28 MiB 上限（余量 1.04 MiB） |
| 版本串 | `7.4.0-rc5-nikel-g8289e0840166-dirty`（与 v2 的 `/lib/modules/` 目录对齐） |
| 编译器 | Debian clang 19.1.7 + LLD 19.1.7，ThinLTO + `-Os` |
| 配置 | `y=2181 / m=27`，由 `embedded-nikel.dtb` 的 124 个 compatible 反推驱动，禁用 Xen/VirtIO/SCSI/UFS 等无关子系统 |
| 自建 Debian rootfs | `debootstrap --arch=arm64 trixie`，205 MiB 压缩，含 4 个 MTK 厂商 `.ko`、固件、`minidhcp` 与全部 `nikel-*` 服务 |
| 完整包 | `nikel-linux-standalone-full-TWRP.zip`，220 MiB（自编译内核 + 自建 Debian，**完全不依赖 v2 基础包**） |
| boot 修复包 | `nikel-linux-standalone-bootfix-TWRP.zip`，16 MiB（仅替换 boot，保留现有 Debian 与数据） |

实机验证建议：先刷 16 MiB 的 `bootfix` 包（只写 `mmcblk0p21`，不清数据），确认能启动、USB 拿到 `10.15.19.100`、屏幕是否正常；再决定是否刷完整包。

## GitHub Actions 云端一键构建

在仓库 **Actions → Build nikel TWRP packages → Run workflow** 中选择目标 `target`、可选 `cmdline` 与是否同步内核源码 `sync_kernel`，完成后从 Artifacts 下载 `dist/*.zip`。若已按方式 A 上传了 Release `v2`，基础包会自动下载；否则手动填 `base_url`。推送 `main` 分支也会自动构建。

推送代码与刷机包到本仓库（`guimoyun/REDMI-NODE-4-Linux`）：

```sh
GITHUB_TOKEN=ghp_xxx REPO=REDMI-NODE-4-Linux ./push-to-github.sh guimoyun
GITHUB_TOKEN=ghp_xxx ./scripts/publish_release.sh guimoyun REDMI-NODE-4-Linux v1.0 \
    dist/nikel-linux-standalone-full-TWRP.zip \
    dist/nikel-linux-standalone-bootfix-TWRP.zip
```

`GITHUB_TOKEN` 需要 `repo` 权限（或 fine-grained token 对本仓库的 `Contents: Read and write`）。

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
