# v2 内核内置 DTB 与公开源码 DTB 的差异

用 `scripts/extract_base.sh` 从 v2 的 `Image` 中提取出内嵌设备树 `embedded-nikel.dtb`（46,016 B，1,548 条属性），与公开仓库 `TechGigant/linux-nikel@8289e0840` 的 `arch/arm64/boot/dts/mediatek/mt6797-xiaomi-nikel.dts` 编译出的 `mt6797-xiaomi-nikel.dtb`（1,536 条属性）逐属性比对，**只有 17 处差异**：

| 节点 | 属性 | 差异 |
|---|---|---|
| `/chosen` | `bootargs` | v2 在启动时填入 `console=tty0 clk_ignore_unused pd_ignore_unused maxcpus=10 nr_cpus=10 cpuidle.off=1 loglevel=7 ignore_loglevel panic=10 log_buf_len=4M` |
| `/chosen/framebuffer@5e605000` | 全部 9 项 | v2 追加了 LK 留下的第二个 `simple-framebuffer`（1080×1920，`a8r8g8b8`，stride 4352，含 clocks/power-domains） |
| `/reserved-memory/framebuffer@5e605000` | `reg` | v2 保留该 framebuffer 区间 |
| `/mmc@11230000` | `xiaomi,nikel-writable-partitions` | v2 加入 `boot recovery system cust cache metadata userdata` |
| `/mmc@11230000` | `mmc-hs400-1_8v` | 源码有、v2 移除（eMMC HS400 兼容处理） |
| `/reserved-memory/ramoops@44410000` | `console-size` | 64 KiB → 128 KiB |
| `/reserved-memory/ramoops@44410000` | `record-size` | 4 KiB → 16 KiB |
| `/reserved-memory/ramoops@44410000` | `pmsg-size` | v2 新增 64 KiB |
| `/reserved-memory/ramoops@44410000` | `#address-cells` / `#size-cells` | v2 新增 `<2>` |

## 结论

v2 **没有隐藏的 DTB/面板驱动补丁**：它直接编译公开源码的 `mt6797-xiaomi-nikel.dts`，运行时通过内核 built-in DT override 机制（`of_overlay_fdt_apply`）动态打上上面这些差异。也就是说：

- 无需寻找缺失的 DT override 源码，这 17 处可以完整复现（写成 overlay 片段或直接改 DTS）；
- 可以直接复用 `embedded-nikel.dtb` 作为自己编译内核的内置 DTB，或用 `stock.dtb`（197,185 B，原厂 MT6797 DTB）追加在 kernel gzip 尾部以兼容原厂 LK。

## 复现命令

```sh
./scripts/extract_base.sh extracted/
# 得到 extracted/{kernel.gz,ramdisk.gz,stock.dtb,embedded-nikel.dtb,rootfs.img.gz,modules.txt}

# 用 v2 的 ramdisk + stock DTB 打包自己编译的内核
KERNEL_GZ=dist/Image.gz RAMDISK_GZ=extracted/ramdisk.gz DTB=extracted/stock.dtb ./build.sh bootfix
```
