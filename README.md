# Xiaomi MIX 3（xiaomi-perseus）pmOS 主线构建仓库

为小米 MIX 3（SDM845，8+128GB）准备 postmarketOS 主线镜像：
fastboot 直刷 boot/userdata，不依赖 UEFI/GRUB，不改分区表。
默认构建触屏中文桌面（Phosh），也可选无头服务器（console）变体。

## 最新整合镜像（推荐刷这个）

- Artifact：`pmos-perseus-images-phosh-8f18e204d21f5e8bd64b9fd7ff3f3cdaac0e2869`（1,252,195,641 字节）
- 构建：run 52071697999（2026-12-27，commit 8f18e204）
- 包含：Phosh 触屏桌面 + 中文 + Landlock + **充电呼吸灯（perseus-charging-led）** + **开机诊断快照（perseus-diag）** + 日志降噪（loglevel=3）
- 刷机：解压到含 `flash-perseus.bat` 的目录 → 手机进 fastboot → 双击脚本选「完整刷入」
- 上机验证清单见 `docs/ondevice-checklist.md`

历史镜像（情境保留）：`95f45c02`（初版完整/无头）、`c59f10d3`（+充电灯）、`8f18e204`（最终整合）。

## 为什么是这个组合

- pmaports 分支 **v26.06** 里 `device-xiaomi-perseus` 位于 `device/testing/`（未归档），
  `firmware-xiaomi-perseus` 同在 `device/testing/`。v26.12 与 main 已无该设备包
  （main 只剩 `device/archived/`，会被 pmbootstrap 过滤）。
- 内核 `linux-postmarketos-qcom-sdm845` 7.1_rc1 的 `sdm845-7.1-rc1-r0` 源码树含
  `arch/arm64/boot/dts/qcom/sdm845-xiaomi-perseus.dts`，DTB 随内核包安装。
- 上游内核 config 未开 `CONFIG_SECURITY_LANDLOCK`。本仓库的补丁开启 Landlock 及其
  select 的 `SECURITY_NETWORK`/`SECURITY_PATH`，并补上 pmOS 社区检查要求的 `SECURITY_YAMA`。

## 两种变体（ui 输入）

启动构建时用 `ui` 输入选择版本：

| 变体 | 用途 | 装机包（除内核）|
|---|---|---|
| `phosh`（默认）| 触屏中文桌面，开机能当手机/平板用 | GNOME 系触屏桌面，含 `font-noto-cjk`（中文字体）、`ibus` + `ibus-libpinyin`（拼音输入）；**不装** `perseus-tweaks`（电源键交给桌面处理） |
| `console` | 无头服务器，SSH 登录 | `musl-locales` 中文 locale、`doas`、`perseus-tweaks`（电源键熄屏） |

两种变体共用同一内核：开启 Landlock、`CONFIG_TOUCHSCREEN_STMFTS=y`（MIX 3 触摸屏驱动，主线驱动不需外部固件）。

产物命名带变体：`pmos-perseus-images-<ui>-<commit>`。

## 固定版本

| 组件 | 固定值 |
|---|---|
| pmaports 分支 | `v26.06` |
| pmaports commit | `cc8ac8a7dc4fa1c06ee9bc7b35146e72d512467d` |
| pmbootstrap | `3.13.1`，commit `1766d7e3661764f159cc9d9dc01f9ea8747582e0` |
| 内核包 | `linux-postmarketos-qcom-sdm845` 7.1_rc1，tag `sdm845-7.1-rc1-r0` |
| 上游 config sha512 | `36d173adc2e9225cfa110ddb6775cd5fc24c4712b469df06d61d4d095f0af5ea1e062ac88f951a5d27715389b109ed7bf17a23e207d3d7fe5a69d2eb277d24cd` |
| 打补丁后 config sha512 | `7dd404656032983f55aa7d9d3726936a305c29c547b27c9cb2ad96854be1047a947d9bba89e75c317755da99b4e4e12a6e67c4e3d2433b369114b97edc03e825` |

## 用法

```sh
git clone --branch v26.06 https://gitlab.nura.eco/nura/pmaports.git pmaports
git -C pmaports checkout cc8ac8a7dc4fa1c06ee9bc7b35146e72d512467d
git clone https://gitlab.nura.eco/nura/pmbootstrap.git && git -C pmbootstrap checkout 1766d7e

PMAPORTS_DIR=$PWD/pmaports ./scripts/prepare-pmaports.sh
./scripts/verify-local.sh
```

CI 形态见 `.github/workflows/build-pmos-perseus.yml`；上机步骤见 `docs/ondevice-checklist.md`。

## 已验证 / 未验证

已验证（截至 2026-12-26）：

- 打补丁后的 config 通过 pmbootstrap 3.13.1 的 pmOS 社区 kconfig 检查（aarch64 / 7.1.0_rc1）。
- CI 完整构建成功：run `51913757088`（commit `666eeb41`），随后 run `51915293181`（commit `fe48881a`）验证了内核 APK 缓存复用（全程约 4.5 分钟），两轮 Landlock 编译断言均为 PASS。
- 真机（2026-12-26，早期镜像 `95f45c02`）：USB NCM 枚举成功、`ssh user@172.16.42.1` 公钥登录成功、`/sys/kernel/security/lsm` 输出含 `landlock`。
- 真机日志确认 `ath10k_snoc` 已加载，但 DTS 使用 `qcom/sdm845/Xiaomi/perseus/...`、`qca/sdm845/Xiaomi/perseus/...` 而固件包安装在小写 `perseus/`，导致 modem/蓝牙/Venus 固件加载 `error -2`；该问题已在 `fe48881a` 镜像中通过兼容符号链接修复。
- 当前最新产物：artifact `pmos-perseus-images-fe48881adb2cfee4d5622ba8f00cb3be191f2ad3`，610,692,753 字节，含固件兼容链接、root 公钥、sensors 固件依赖。

未验证：

- `fe48881a` 这一版镜像尚未在真机上刷写验证：WiFi/蓝牙固件加载是否恢复、root 免密 SSH 是否可用均待上机确认。
- 工作流 YAML 未用解析器校验（本机无 PyYAML），只做结构级检查。

## 硬件外设支持现状（主线内核 · 已编入本次构建）

| 外设 | 设备树节点 | 内核驱动 | 状态 |
|---|---|---|---|
| 触摸屏 (ST) | `st_fts @ i2c14` | `TOUCHSCREEN_STMFTS=y` | ✅ 已支持（本次新增，无需外部固件） |
| 呼吸灯 | `pmi8998_lpg led@5`（白/状态灯） | `LEDS_QCOM_LPG=m` | ✅ 已支持；附 `perseus-charging-led`：充电常亮、充满变暗、断开熄灭 |
| 后摄双色闪光灯 | `pmi8998_flash` | `LEDS_QCOM_FLASH=m` | ✅ 已支持（可当手电照明） |
| 屏幕背光 | `pmi8998_wled` | `BACKLIGHT_QCOM_WLED=y` | ✅ 已支持 |
| 振动马达 | `pmi8998_haptics` |（内建） | ✅ 已启用 |
| 充电 / 电量计 | `pmi8998_charger` / `pmi8998_fg` |（内建） | ✅ 已启用 |
| WiFi | `wcn3990` | `ATH10K` + 滑盖天线固件 | ✅ 已支持 |
| 蓝牙 | `uart9` `wcn3990-bt`（专属固件 crnv21.bin 已指定） | `BTQCOMSMD` | ✅ DTS/config 就绪（待真机验证） |
| NFC | `i2c3 nxp-nci` | `NFC_NXP_NCI_I2C=m` | ✅ 驱动已开（待真机验证） |
| UFS / USB / 显示 / GPU / 视频 / Modem |（主线 DTS 已启用） | 内建 | ✅ 已支持 |
| 主摄 / 长焦相机、指纹、人脸 | — | 上游应用未支持 | ❌ 无驱动（上游无此方案，暂不处理） |

## 登录凭据（普通用户 `user`）

完整构建默认使用固定密码。在仓库 Settings → Secrets and variables → Actions → Secrets 新建 `PMOS_PASSWORD`，使用专用于此设备的单行密码。后续构建沿用该值，缺失时停止；已有系统不会随之变更。不要在公开镜像上复用其他密码。

公钥可与密码同时使用：优先 `SSH_PUBKEY` Secret，否则读取 `keys/authorized_keys`。确认所有授权公钥均可信，且自己持有匹配私钥。仅手动构建勾选 `allow_key_only` 且未设置密码时，才允许凭公钥构建并随机生成不可查回的用户密码；这可能影响解锁和提权。仅编译内核不需要登录凭据。

[Windows USB 登录及黑屏排查](docs/ondevice-checklist.md#7-windows-usb-登录与黑屏排查)。设置用户密码并不保证 SSH 服务允许密码认证。

## 功能增强版构建结果

run `51856414428` 已成功（commit `9e75b866`）：

- `zh_CN.UTF-8`，`Asia/Shanghai` 时区；
- Alpine 源改为 `https://mirrors.aliyun.com/alpine/`；
- 默认用户改为 `user`；
- 追加 `musl-locales`、`musl-locales-lang`、`doas`；
- `perseus-tweaks` 成功打包，包含 `leijun` / `jinfan`，路径为 `/usr/bin/`；
- 内核 cmdline 追加 `consoleblank=15`；
- Landlock 断言仍通过：`CONFIG_SECURITY_LANDLOCK=y`。

该版本 artifact `pmos-perseus-images-9e75b86656d245e101dd497517d2d4855e56909a` 为 610,685,536 字节（582.4 MiB）；
上一版为 610,663,349 字节（582.4 MiB），artifact 压缩包只增加 22,187 字节。
raw rootfs 的准确展开大小需要从 GitHub artifact 下载后再测量；当前 CI 已加入 `ls -lhL out` 与 `du --apparent-size` 诊断。

## 驱动与固件补强

对照 v26.06 的 perseus 与 beryllium 设备包后发现：perseus 的 nonfree-firmware 依赖原来没有显式带上 `firmware-xiaomi-perseus-sensors`。该子包包含 Perseus 专用的传感器校准、配置与 ACDB 文件；仅凭 `install_if` 不能保证被安装。

构建补丁已把该传感器固件子包加入设备固件依赖并提高设备包 pkgrel；`95f45c02` 起已包含，`fe48881a` 继续包含。

## 构建加速

工作流缓存使用 pmbootstrap 实际的 Alpine 架构目录 `cache_ccache_aarch64`（不是内核目录名 `arm64`），
并同时缓存 distfiles/APK；构建并行数改为 runner 的 `nproc`。此前的 `cache_ccache_arm64` 路径不命中，
所以之前几轮主要是冷编译；这次修正只影响后续运行。
## Windows 一键刷入

脚本：[`scripts/flash-perseus.ps1`](scripts/flash-perseus.ps1)，双击入口：[`scripts/flash-perseus.bat`](scripts/flash-perseus.bat)（兼容旧入口 `flash-perseus.cmd`）。

1. 下载 artifact zip 并解压到仓库目录或其子目录；
2. 确保 `fastboot.exe` 在 PATH 中；
3. 手机进入 fastboot，双击 `scripts\flash-perseus.bat`；
4. 脚本校验 perseus + 解锁状态，可选临时 `fastboot boot` 验证；
5. 临时启动验证后需要手动让手机重新进入 fastboot，脚本再继续；
6. 输入 `FLASH PERSEUS` 确认后执行 `erase dtbo`、`flash boot`、`flash userdata`、`reboot`。

参数：`-ImageDir`、`-Fastboot`、`-SkipTempBoot`、`-SkipDtboErase`。
完整流程见 [docs/ondevice-checklist.md](docs/ondevice-checklist.md)。
## 内核 APK 缓存与 kernel-only 构建

- 工作流按「补丁后内核 config 的 sha512 + pkgver + pkgrel」做缓存 key，缓存 `$WORK/packages`。内核未改时，`install` 直接复用已编译的内核 apk，跳过约 60 分钟的编译。
- `workflow_dispatch` 新增输入 `task`：`full`（默认，完整镜像）或 `kernel-only`（只编译内核包，不导出镜像、不跑 Landlock 断言）。kernel-only 也可用于首次填充内核缓存。
- 注：首次配置缓存时仍会完整编译一次，此后同 key 的运行才能命中。
- 缓存条目同时保存 `packages` 与 `config_abuild`（abuild 签名密钥，每台 runner 随机生成；key 前缀 `kernel-v2-`）。恢复后脚本会把 config_abuild 属主改为 UID 12345、把公钥复制进 `config_apk_keys`，避免 `UNTRUSTED signature`。
- 2026-12-26 run `51915293181`（commit `fe48881a`）已验证缓存命中：未重新编译内核，约 4.5 分钟产出镜像。

## 刷机前静态自检

解压 artifact 后、进 fastboot 之前，可在电脑上跑：

    bash scripts/precheck-images.sh <解压目录>

检查 boot.img 头、大小、内嵌 Landlock 断言、DTB 标识、rootfs 文件类型与 dtbs 是否存在。纯只读，不连手机。
## sensors 固件补强构建结果（2026-12-26）

run `51879763468` 成功（commit `95f45c02`）：

- 设备包依赖已显式包含 `firmware-xiaomi-perseus-sensors`，pkgrel=1；
- Landlock 断言仍通过；
- artifact `pmos-perseus-images-95f45c0226f28326363109821eb68b079f594e5c` 为 610,688,496 字节（582.4 MiB）；
- out/ 内实际大小：boot.img 28M、initramfs 14M、vmlinuz 15M、xiaomi-perseus.img 970M（raw rootfs）。