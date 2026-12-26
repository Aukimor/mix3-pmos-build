# Xiaomi MIX 3（xiaomi-perseus）pmOS 主线构建仓库

为小米 MIX 3（SDM845，8+128GB）准备无头 SSH 运行的 postmarketOS 主线镜像：
fastboot 直刷 boot/userdata，不依赖 UEFI/GRUB，不改分区表。

## 为什么是这个组合

- pmaports 分支 **v26.06** 里 `device-xiaomi-perseus` 位于 `device/testing/`（未归档），
  `firmware-xiaomi-perseus` 同在 `device/testing/`。v26.12 与 main 已无该设备包
  （main 只剩 `device/archived/`，会被 pmbootstrap 过滤）。
- 内核 `linux-postmarketos-qcom-sdm845` 7.1_rc1 的 `sdm845-7.1-rc1-r0` 源码树含
  `arch/arm64/boot/dts/qcom/sdm845-xiaomi-perseus.dts`，DTB 随内核包安装。
- 上游内核 config 未开 `CONFIG_SECURITY_LANDLOCK`。本仓库的补丁开启 Landlock 及其
  select 的 `SECURITY_NETWORK`/`SECURITY_PATH`，并补上 pmOS 社区检查要求的 `SECURITY_YAMA`。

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

已验证（本机静态核对，2026-12-25）：

- 打补丁后的 config 通过 pmbootstrap 3.13.1 的 pmOS 社区 kconfig 检查（aarch64 / 7.1.0_rc1）。
- 上游 config 只差 4 行即可满足该检查；补丁为纯文本替换，净减 44 字节。
- v26.06 的 `device-xiaomi-perseus` 与 `firmware-xiaomi-perseus` 位于 `device/testing/`。

未验证（需要 arm64 主机 + 真机）：

- 内核能否完整编译、DTB 是否产出。
- boot.img 实际打包结果与 `fastboot boot` 启动。
- USB 网卡、SSH、Landlock 在真机上的运行时表现。
- 工作流 YAML 未用解析器校验（本机无 PyYAML），只做结构级检查。

## 登录凭据（三选一）

镜像里必须有登录方式，否则刷进去也进不去。按优先级：

1. **`keys/authorized_keys`（推荐，纯公钥，不需要任何 Secret）**
   把你的 `~/.ssh/id_ed25519.pub` 贴进这个文件，提交后手动触发构建即可。
   公钥是公开数据，放公开仓库没有泄露风险；只有持私钥的人能登录。
2. **Secret `SSH_PUBKEY`**：值不出现在日志里，效果同上。
3. **Secret `PMOS_PASSWORD`**：pmbootstrap 会明文处理并可能写进日志，只当临时密码用，首次登录后立刻改。

三者都没有时：只有 `ci-trigger/**` 路径触发的构建会继续（build-only，日志打 warning）；
手动触发会直接报错拦下。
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

后续构建补丁会把该传感器固件子包加入设备固件依赖，并提高设备包 pkgrel。当前已发布的 artifact 尚未包含这项补强；需等待新构建成功后再使用它验证传感器支持。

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
