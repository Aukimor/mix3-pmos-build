# 上机清单：Xiaomi MIX 3（perseus）刷 pmOS 主线

> 目标形态：构建默认是触屏中文桌面（Phosh）；若选 console 变体则是无头 SSH 常驻、屏幕只用于调试。
> 以下命令在主机执行，手机进 fastboot。

#### 充电呼吸灯（两种变体都带）

`perseus-charging-led` 提供充电状态灯：接入充电器约 10 秒内呼吸灯点亮，
充满后变暗，拔出后熄灭。基于 `pmi8998_lpg` 状态灯，系统定时器每 10s 轮询。

## 变体差异（ui 输入）

- **phosh（默认）**：开机进桌面。首次进入建议先在设置里添加拼音输入源
  （设置 → 键盘/输入法 → 输入源 → 添加 → Chinese · Pinyin），再打开“虚拟键盘”。
- **console**：无头服务器，SSH 登录 `user@172.16.42.1`（USB 网络）或局域网 IP。
- 两者共用同一内核与固件，刷写步骤完全一样。

## 0. 前置

- 已解锁 bootloader（小米官方解锁流程），`fastboot oem device-info` 显示 unlocked。
- 主机有 `fastboot`（android-tools / platform-tools）。
- 手上要有**原始 boot 分区备份途径**：MIUI fastboot 线刷包（含 `boot.img`）或此前自己导出的备份。

### Windows 一键刷入脚本

仓库提供 [`scripts/flash-perseus.ps1`](../scripts/flash-perseus.ps1) 和双击入口 [`scripts/flash-perseus.bat`](../scripts/flash-perseus.bat)（旧入口 `flash-perseus.cmd` 也保留）。

1. 安装 Android Platform-Tools（`fastboot.exe` 在 PATH 中）。
2. 下载并解压 artifact，放到仓库目录或其子目录（脚本会递归找 `boot.img` 和 `xiaomi-perseus.img`）。
3. 手机进入 fastboot，双击 `scripts\flash-perseus.bat`。
4. 脚本会校验 `perseus`、bootloader 解锁状态，可选先 `fastboot boot` 临时启动验证；
   临时启动后手机会进入 pmOS，脚本会提示你重新进入 fastboot 再继续。
5. 输入 `FLASH PERSEUS` 后执行 `erase dtbo`、`flash boot`、`flash userdata`、`reboot`。

可选参数：`-ImageDir C:\mix3-pmos`、`-Fastboot C:\platform-tools\fastboot.exe`、`-SkipTempBoot`、`-SkipDtboErase`；
`-SkipTempBoot` 会跳过临时启动验证，`-SkipDtboErase` 不推荐。

## 1. 采集分区信息（只读，先存证）

```sh
fastboot getvar current-slot
fastboot getvar partition-size:boot
fastboot getvar partition-size:dtbo
fastboot getvar partition-size:userdata
fastboot getvar product
```

把输出存成文本留档。`partition-size:userdata` 决定 rootfs 镜像能否放得下：
pmOS 的 `xiaomi-perseus.img` 会整段写入 userdata，尺寸不够会失败。

## 2. 擦除 dtbo（主线 DTB 与 Android dtbo 冲突）

```sh
fastboot erase dtbo
```

这是 pmOS wiki 对 perseus 的既有步骤。擦除后原 Android 若还要用，需要重新刷回 dtbo。

## 3. 先临时启动，不写盘

```sh
fastboot boot out/boot.img
```

这一步把 boot.img 通过内存加载，不改分区。观察：

- 屏幕是否出现 pmOS 启动画面（出现过即内核与 DTB 基本可用）。
- 主机是否多出一个 USB 网卡（`ip link` 里新接口，如 `enx...` / `usb0`）。

> 注意：`fastboot boot` 与真正刷入 boot 分区的启动路径不完全等价（bootloader 传入的 cmdline 可能不同），
> 因此它通过不代表刷入后一定通过。反过来它失败则一定有问题。

## 4. 拿到 SSH（USB 外设网卡）

pmOS initramfs 会创建 USB 网络 gadget，手机固定 `172.16.42.1`，主机由 `unudhcpd` 分到 `172.16.42.2`。

```sh
ip -br addr                      # 找新出现的以太网接口
sudo dhclient -v <接口名>        # 或等 NetworkManager 自动接管
ssh -i ~/.ssh/mix3_pmos_ed25519 user@172.16.42.1
```

拿不到地址时（主机侧常见）：

```sh
sudo ip addr add 172.16.42.2/24 dev <接口名>
ssh -i ~/.ssh/mix3_pmos_ed25519 user@172.16.42.1
```

仍不通就看 IPv6 link-local：

```sh
ping6 -c3 ff02::1%<接口名>
ip -6 neigh show dev <接口名>
ssh -i ~/.ssh/mix3_pmos_ed25519 user@fe80::<手机地址>%<接口名>
```

## 5. 确认 Landlock 真的生效

```sh
cat /sys/kernel/security/lsm
```

输出里必须含 `landlock`（逗号分隔的已激活 LSM 列表）。再补两条：

```sh
grep -c landlock /sys/kernel/security/lsm
zcat /proc/config.gz | grep -E '^CONFIG_SECURITY_(LANDLOCK|NETWORK|PATH|YAMA)='
```

若 `/sys/kernel/security/lsm` 不含 landlock，说明内核没编进去或 LSM 顺序没生效——
此时 DSH 的 Landlock 沙箱不可用，先别继续，回到构建侧查 `out/boot.img`（CI 里有同样的断言）。

## 6. 刷入（确认前 4 步都通过后再做）

```sh
fastboot flash boot out/boot.img
fastboot -S 64M flash userdata out/xiaomi-perseus.img
fastboot reboot
```

- `-S 64M` 让 fastboot 分块传输，避免大镜像一次写入失败。
- **刷完必须用 `fastboot reboot`，不要长按电源键关机**：pmOS wiki 明确警告这可能让 rootfs 未落盘而损坏。
- userdata 会被整段覆盖，Android 侧数据不保留。

## 7. 首次开机后的固定动作

```sh
ssh -i ~/.ssh/mix3_pmos_ed25519 user@172.16.42.1
doas passwd user                      # 换掉构建用的临时密码（若未设置可跳过）
mkdir -p ~/.ssh && chmod 700 ~/.ssh
# 从主机: ssh-copy-id -i ~/.ssh/mix3_pmos_ed25519.pub user@172.16.42.1
doas rc-update show | grep sshd        # 或 systemctl is-enabled sshd
doas apk add --no-cache dropbear       # 可选：第二通道，sshd 出问题时救命
```

当前镜像（commit `fe48881a` 起）的登录方式：

- `user` 用户：使用仓库 `keys/authorized_keys` 里的公钥登录。
- `root` 用户：已把同一把公钥写入 `/root/.ssh/authorized_keys`，可直接 `ssh -i ~/.ssh/mix3_pmos_ed25519 root@172.16.42.1`（无需密码；`PermitRootLogin prohibit-password`）。
- 对应私钥在本机 `/root/.ssh/mix3_pmos_ed25519`（刷机前需要拷到操作主机）。
- `build` 时随机生成、未设 `PMOS_PASSWORD` 时的用户密码不可知；`doas` 询问密码时改用 root 登录即可。

`leijun` 关闭屏幕，`jinfan` 打开屏幕；控制台空闲 15 秒自动熄屏。
`firmware-xiaomi-perseus-sensors` 已加入设备固件依赖（`95f45c02` 起）。
`fe48881a` 起的镜像包含固件兼容符号链接：`/lib/firmware/qcom/sdm845/Xiaomi/perseus/` 指向小写 `perseus/`，`/lib/firmware/qca/sdm845/Xiaomi/perseus` 指向 `qca/perseus`，并补了 `qca/crbtfw21.tlv`、`qca/perseus/crbtfw21.tlv`。

## 8. 回滚

```sh
# 回到 Android：从 MIUI fastboot 线刷包刷回 boot 与 dtbo
fastboot flash boot  <stock>/boot.img
fastboot flash dtbo  <stock>/dtbo.img
fastboot reboot
```

若无法进 fastboot，可用 EDL 模式（9008）配合厂商工具恢复；这一步本仓库未验证。

## 已知坑

- `fastboot` 卡在 `< waiting for device >`：拔插数据线后重试，必要时换 USB 2.0 线。
- 别用长按电源键关机代替 `fastboot reboot`（见第 6 步）。
- `otg=N`：perseus 的 OTG 主机模式不可用，别指望插 U 盘/键盘；USB 只走外设 gadget。
- 屏幕脱胶时排线可能接触不良：把 SSH 当唯一可靠通道，屏幕只作辅助。
- Windows 把 pmOS 的 USB NCM 识别成 Android ADB 接口（VID_18D1 PID_D001）：设备管理器里卸载对应 OPLUS/Google ADB 驱动后重新插线，让它按 NCM 重新枚举。
- `ath10k_snoc` 已加载但 `ip link` 无 `wlan0`、`dmesg` 报 `Direct firmware load ... failed with error -2`：确认系统是否升级到 `fe48881a` 或更新镜像（该版修复了 `Xiaomi/perseus` 固件路径大小写）。
