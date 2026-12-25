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
