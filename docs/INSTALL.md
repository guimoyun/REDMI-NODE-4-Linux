# 安装与使用说明

适用于 **红米 Note 4 联发科版（nikel / MT6797M / Helio X20）**。骁龙版 mido 硬件不同，安装器会校验设备型号并拒绝刷入。

## 1. 选择刷机包

| 包 | 大小 | 写入分区 | userdata | 用途 |
|---|---|---|---|---|
| `nikel-linux-standalone-full-TWRP.zip` | 220 MiB | `boot` (`mmcblk0p21`) + `userdata` (`mmcblk0p29`) | **清空** | 自编译内核 + 自建 Debian 13，完整重装 |
| `nikel-linux-standalone-bootfix-TWRP.zip` | 16 MiB | 仅 `boot` (`mmcblk0p21`) | 保留 | 只替换内核/boot，保留已有系统与数据 |

两个包都从 Releases 页面下载；GitHub 对仓库内单文件有 100 MiB 限制，因此 220 MiB 的完整包只作为 Release 附件提供。

建议：已有系统只想换内核时先试 16 MiB 的 `bootfix`；需要干净系统时用 `full`。

## 2. 刷入步骤

1. 将 zip 拷到 **FAT32（MBR 分区表）** 格式的 microSD 卡或手机内部存储。
2. 关机后进入 TWRP（音量上 + 电源）。
3. **安装 → 选择 zip → 滑动确认**。安装器会先把 zip 复制到 `/tmp` 再操作分区，因此从 SD 卡或内部存储读取都安全；系统写入的是手机内部 `userdata`，不是 SD 卡。
4. 完整包会清空 `userdata`，刷机前请备份重要数据。无需清除 `cache`（安装器不依赖它）。
5. 完成后重启系统，首次启动会扩展 ext4 根分区。

> 若安装器提示 `resize2fs failed`，系统仍能以 1.5 GB 根分区启动；进 Debian 后执行 `resize2fs /dev/block/mmcblk0p29` 在线扩容即可。

## 3. 连接手机（USB NCM）

系统启动后插上 USB 线，电脑端会出现 CDC-NCM 网卡并自动获得 `10.15.19.100`，手机固定为 `10.15.19.82`（gadget VID/PID `2717:1201`）：

```sh
ssh root@10.15.19.82
# 密码：2026128
```

如果电脑没有自动拿到 IP，手动给主机侧 `usb0`（或对应的 NCM 网卡）配置 `10.15.19.100/24` 即可。NCM 不依赖 WiFi，也不需要 USB 串口。

## 4. WiFi

```sh
nikel-wifi scan                  # 扫描热点
nikel-wifi join "SSID" "PASS"    # 连接并保存配置
nikel-wifi                       # 查看当前网络与状态
nikel-wifi forget                # 删除已保存配置
```

BT/WiFi 由 initramfs 加载 4 个 MTK 闭源模块（`mtk_btif`、`mtk_wmt`、`wlan_gen3`、`btmtk_stp`）并从 `/system/etc/firmware` 补齐校准固件后启动 `wlan0`。系统未安装 NetworkManager，`nmcli` 不存在属正常。

## 5. 其他常用命令

```sh
nikel-screen on | off | status | brightness N   # 屏幕控制
nikel-led ...                                   # LED 控制
```

开机 30 秒后 `nikel-screen-off.service` 会自动熄屏（省电设计），用 `nikel-screen on` 点亮。

## 6. 已知问题：屏幕不亮

当前版本在 v2 上已确认：LK 传入的 `lcm=1-nt35532_fhd_boe_vdo_lcm` 已在 `/proc/cmdline` 中，内核也匹配到 `panel nt35532_fhd_boe_vdo_lcm`，但 dmesg 显示 `avdd/vci/vddi/avee not found, using dummy regulator`。除屏幕不亮外，SSH、NCM、DHCP、WiFi 均正常。显示供电/背光链路仍在定位中，修复后会更新 release。

## 7. 从源码构建

需要 Debian/Ubuntu x86_64 主机、约 6 GB 可用空间与网络访问：

```sh
./build-kernel.sh          # clang-19 + LLD + ThinLTO，从 TechGigant/linux-nikel 编译内核
./build-standalone.sh all  # debootstrap Debian 13 + 从 assets 构造 boot.img + TWRP 包
```

以后上游内核有更新时运行 `./update.sh` 同步源码、核对 DTB 差异并重建。详见根目录 [README.md](../README.md)。
