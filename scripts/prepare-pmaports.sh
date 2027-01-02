#!/bin/bash
# 为 linux-postmarketos-qcom-sdm845 生成开启 Landlock 的 config，并改写 APKBUILD 的 pkgrel / sha512。
# 幂等：重复执行结果一致。只改 pmaports 工作副本，不提交、不推送。
set -euo pipefail

PMAPORTS_DIR=${PMAPORTS_DIR:?需要设置 PMAPORTS_DIR 指向 v26.06 的 pmaports 工作副本}
PIN_COMMIT=${PIN_COMMIT:-cc8ac8a7dc4fa1c06ee9bc7b35146e72d512467d}
UPSTREAM_CFG_SHA512=${UPSTREAM_CFG_SHA512:-36d173adc2e9225cfa110ddb6775cd5fc24c4712b469df06d61d4d095f0af5ea1e062ac88f951a5d27715389b109ed7bf17a23e207d3d7fe5a69d2eb277d24cd}

KPKG_REL=device/community/linux-postmarketos-qcom-sdm845
KPKG_DIR=$PMAPORTS_DIR/$KPKG_REL
CFG_NAME=config-postmarketos-qcom-sdm845.aarch64
DEVINFO=$PMAPORTS_DIR/device/testing/device-xiaomi-perseus/deviceinfo
RAW_BASE=https://gitlab.nura.eco/nura/pmaports/-/raw

die() { echo "错误: $*" >&2; exit 1; }

# --- 前置检查 ---------------------------------------------------------------
[ -d "$PMAPORTS_DIR/.git" ] || die "$PMAPORTS_DIR 不是 git 工作副本"
[ -f "$DEVINFO" ] || die "缺少 $DEVINFO：该分支的 perseus 设备包不在 device/testing/，请检查 PMAPORTS_REF"
[ -f "$KPKG_DIR/APKBUILD" ] || die "缺少 $KPKG_DIR/APKBUILD"

head_commit=$(git -C "$PMAPORTS_DIR" rev-parse HEAD)
if [ "$head_commit" != "$PIN_COMMIT" ]; then
  echo "警告: pmaports HEAD=$head_commit，与固定 commit $PIN_COMMIT 不一致；继续但结果未按固定版本核对。"
fi

grep -q 'deviceinfo_codename="xiaomi-perseus"' "$DEVINFO" || die "deviceinfo codename 不是 xiaomi-perseus"
grep -q 'deviceinfo_dtb="qcom/sdm845-xiaomi-perseus"' "$DEVINFO" || die "deviceinfo_dtb 不是 qcom/sdm845-xiaomi-perseus"

# --- 取上游 config 并校验 ---------------------------------------------------
tmp_cfg=$(mktemp)
trap 'rm -f "$tmp_cfg"' EXIT
url="$RAW_BASE/$PIN_COMMIT/$KPKG_REL/$CFG_NAME"
echo "下载上游 config: $url"
curl -fsSL --retry 3 --retry-delay 2 "$url" -o "$tmp_cfg"

actual=$(sha512sum "$tmp_cfg" | awk '{print $1}')
[ "$actual" = "$UPSTREAM_CFG_SHA512" ] || die "上游 config sha512 不匹配: 期望 $UPSTREAM_CFG_SHA512 实际 $actual"

# --- 打补丁 ----------------------------------------------------------------
python3 - "$tmp_cfg" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()
edits = [
    ("# CONFIG_SECURITY_LANDLOCK is not set", "CONFIG_SECURITY_LANDLOCK=y"),
    ("# CONFIG_SECURITY_NETWORK is not set", "CONFIG_SECURITY_NETWORK=y"),
    ("# CONFIG_SECURITY_PATH is not set", "CONFIG_SECURITY_PATH=y"),
    ("# CONFIG_SECURITY_YAMA is not set", "CONFIG_SECURITY_YAMA=y"),
]
for old, new in edits:
    if new in text:
        continue
    if old not in text:
        raise SystemExit(f"config 中既没有 {old!r} 也没有 {new!r}")
    text = text.replace(old, new, 1)


def enable(text, name):
    """把 CONFIG_<name> 置为 =y；缺失或已禁用则启用，已启用则保持（幂等）。"""
    on = f"CONFIG_{name}=y"
    if on in text:
        return text
    off = f"# CONFIG_{name} is not set"
    if off in text:
        return text.replace(off, on, 1)
    m = f"CONFIG_{name}=m\n"
    if m in text:
        return text.replace(m, on + "\n", 1)
    return text.rstrip("\n") + "\n" + on + "\n"


# MIX 3 触摸屏（ST FTS）。stmfts 依赖 LEDS_CLASS，一并确保。
for name in ("TOUCHSCREEN_STMFTS", "LEDS_CLASS"):
    text = enable(text, name)
path.write_text(text)
PY

# --- 具体校验补丁结果 ------------------------------------------------------
for sym in SECURITY_LANDLOCK SECURITY_NETWORK SECURITY_PATH SECURITY_YAMA TOUCHSCREEN_STMFTS LEDS_CLASS; do
  grep -qx "CONFIG_$sym=y" "$tmp_cfg" || die "补丁后缺少 CONFIG_$sym=y"
done
grep -q '^CONFIG_LSM="landlock,' "$tmp_cfg" || die 'CONFIG_LSM 未把 landlock 列在首位'

cfg_sha=$(sha512sum "$tmp_cfg" | awk '{print $1}')
echo "补丁后 config sha512: $cfg_sha"

# --- 写回 pmaports ---------------------------------------------------------
install -m644 "$tmp_cfg" "$KPKG_DIR/$CFG_NAME"

python3 - "$KPKG_DIR/APKBUILD" "$CFG_NAME" "$cfg_sha" <<'PY'
import re, sys
from pathlib import Path

apkbuild = Path(sys.argv[1])
cfg_name = sys.argv[2]
cfg_sha = sys.argv[3]
text = apkbuild.read_text()

m = re.search(r'^pkgrel=(\d+)$', text, re.M)
if not m:
    raise SystemExit('APKBUILD 中找不到 pkgrel=')
pkgrel = int(m.group(1))
# 每次运行把 pkgrel 固定为「上游 + 2」（Landlock + FTS5 触摸补丁），保证幂等
if not text.startswith('# 本地补丁: 开启 Landlock'):
    text = '# 本地补丁: 开启 Landlock / SECURITY_YAMA（见仓库 scripts/prepare-pmaports.sh）\n' + text
    pkgrel_upstream = pkgrel
else:
    pkgrel_upstream = pkgrel - 2
text = re.sub(r'^pkgrel=\d+

pattern = r'^[0-9a-f]{128}  ' + re.escape(cfg_name) + r'$'
if not re.search(pattern, text, re.M):
    raise SystemExit(f'APKBUILD 中找不到 {cfg_name} 的 sha512 行')
text = re.sub(pattern, f'{cfg_sha}  {cfg_name}', text, count=1, flags=re.M)
apkbuild.write_text(text)
print('已改写 APKBUILD: pkgrel=' + str(pkgrel_upstream + 2))
PY

echo "完成: $KPKG_DIR/$CFG_NAME"
echo "完成: $KPKG_DIR/APKBUILD"
# 触摸所在的 i2c@a98000 上 GENI DMA 稳定失败（EIO），改走 FIFO
python3 "$(cd "$(dirname "$0")" && pwd)/patch-kernel-apkbuild.py" "$KPKG_DIR"

# --- 设备包：内核 cmdline 保持控制台常亮 -------------------------------------
# consoleblank 的单位是秒：旧版这里写 consoleblank=15 表示开机 15 秒后自动熄灭
# 虚拟控制台；再叠加 loglevel=3（只打印 KERN_ERR），结果是开机十几秒后屏幕
# 全黑且没有任何可读输出。现改为 consoleblank=0 并移除 loglevel。
DEV_DIR=$PMAPORTS_DIR/device/testing/device-xiaomi-perseus
CMDLINE=$DEV_DIR/kernel-cmdline.conf
[ -f "$CMDLINE" ] || die "缺少 $CMDLINE"

sed -i -e "/^consoleblank=/d" -e "/^loglevel=/d" "$CMDLINE"
printf "consoleblank=0\n" >> "$CMDLINE"
echo "kernel-cmdline.conf 已清理 consoleblank/loglevel，设置 consoleblank=0"

cmdline_sha=$(sha512sum "$CMDLINE" | awk '{print $1}')
python3 - "$DEV_DIR/APKBUILD" "$cmdline_sha" <<'PY'
import re, sys
from pathlib import Path
apkbuild = Path(sys.argv[1]); sha = sys.argv[2]
text = apkbuild.read_text()
pattern = r"^[0-9a-f]{128}  kernel-cmdline\.conf$"
if not re.search(pattern, text, re.M):
    raise SystemExit("设备 APKBUILD 里找不到 kernel-cmdline.conf 的 sha512 行")
text = re.sub(pattern, f"{sha}  kernel-cmdline.conf", text, count=1, flags=re.M)
apkbuild.write_text(text)
print("已更新 device-xiaomi-perseus APKBUILD 的 kernel-cmdline.conf sha512")
PY

# --- 设备包：显式安装 sensors 固件 ------------------------------------------
python3 - "$DEV_DIR/APKBUILD" <<'PY'
import re, sys
from pathlib import Path

apkbuild = Path(sys.argv[1])
text = apkbuild.read_text()
marker = '# 本地补丁: 显式安装 sensors 固件'

if 'firmware-xiaomi-perseus-sensors' not in text:
    old = '\t\tfirmware-xiaomi-perseus\n'
    if old not in text:
        raise SystemExit('设备 APKBUILD 的 nonfree_firmware 依赖里找不到 firmware-xiaomi-perseus')
    text = text.replace(old, old + '\t\tfirmware-xiaomi-perseus-sensors\n', 1)

m = re.search(r'^pkgrel=(\d+)$', text, re.M)
if not m:
    raise SystemExit('设备 APKBUILD 中找不到 pkgrel=')
if not text.startswith(marker):
    pkgrel_upstream = int(m.group(1))
    text = marker + '\n' + text
else:
    pkgrel_upstream = int(m.group(1)) - 1

text = re.sub(r'^pkgrel=\d+$', f'pkgrel={pkgrel_upstream + 1}', text, count=1, flags=re.M)
apkbuild.write_text(text)
print('已给 device-xiaomi-perseus 增加 firmware-xiaomi-perseus-sensors 依赖，pkgrel=' + str(pkgrel_upstream + 1))
PY

# --- 附加包 perseus-tweaks -------------------------------------------------
OVERLAY_DIR=$(cd "$(dirname "$0")/.." && pwd)/pmaports-overlay/device/testing/perseus-tweaks
[ -d "$OVERLAY_DIR" ] || die "缺少 overlay 包目录: $OVERLAY_DIR"
DEST=$PMAPORTS_DIR/device/testing/perseus-tweaks
mkdir -p "$DEST"
cp -a "$OVERLAY_DIR"/. "$DEST"/
chmod 644 "$DEST"/*
echo "已安装 overlay 包到 $DEST"
echo "完成: 设备包 cmdline 与 perseus-tweaks"

# --- 附加包 perseus-charging-led（充电呼吸灯） ------------------------------
CHG_OVERLAY_DIR=$(cd "$(dirname "$0")/.." && pwd)/pmaports-overlay/device/testing/perseus-charging-led
[ -d "$CHG_OVERLAY_DIR" ] || die "缺少 overlay 包目录: $CHG_OVERLAY_DIR"
CHG_DEST=$PMAPORTS_DIR/device/testing/perseus-charging-led
mkdir -p "$CHG_DEST"
cp -a "$CHG_OVERLAY_DIR"/. "$CHG_DEST"/
chmod 644 "$CHG_DEST"/*
chmod 755 "$CHG_DEST"/perseus-charging-led.post-install
echo "已安装 overlay 包到 $CHG_DEST"
echo "完成: 设备包 cmdline 与 perseus-tweaks/charging-led"

# --- 附加包 perseus-diag（开机诊断快照） ------------------------------------
DIAG_OVERLAY_DIR=$(cd "$(dirname "$0")/.." && pwd)/pmaports-overlay/device/testing/perseus-diag
[ -d "$DIAG_OVERLAY_DIR" ] || die "缺少 overlay 包目录: $DIAG_OVERLAY_DIR"
DIAG_DEST=$PMAPORTS_DIR/device/testing/perseus-diag
mkdir -p "$DIAG_DEST"
cp -a "$DIAG_OVERLAY_DIR"/. "$DIAG_DEST"/
chmod 644 "$DIAG_DEST"/*
chmod 755 "$DIAG_DEST"/perseus-diag.post-install
# 以落盘字节重算校验和：仓库脚本曾因结尾缺换行导致校验和永远不匹配
python3 "$(cd "$(dirname "$0")" && pwd)/regen-apkbuild-sums.py" "$DIAG_DEST"
echo "已安装 overlay 包到 $DIAG_DEST"
echo "完成: 设备包 cmdline 与 perseus-tweaks/charging-led/diag", f'pkgrel={pkgrel_upstream + 2}', text, count=1, flags=re.M)

pattern = r'^[0-9a-f]{128}  ' + re.escape(cfg_name) + r'$'
if not re.search(pattern, text, re.M):
    raise SystemExit(f'APKBUILD 中找不到 {cfg_name} 的 sha512 行')
text = re.sub(pattern, f'{cfg_sha}  {cfg_name}', text, count=1, flags=re.M)
apkbuild.write_text(text)
print('已改写 APKBUILD: pkgrel=' + str(pkgrel_upstream + 1))
PY

echo "完成: $KPKG_DIR/$CFG_NAME"
echo "完成: $KPKG_DIR/APKBUILD"
# 触摸所在的 i2c@a98000 上 GENI DMA 稳定失败（EIO），改走 FIFO
python3 "$(cd "$(dirname "$0")" && pwd)/patch-kernel-apkbuild.py" "$KPKG_DIR"

# --- 设备包：内核 cmdline 保持控制台常亮 -------------------------------------
# consoleblank 的单位是秒：旧版这里写 consoleblank=15 表示开机 15 秒后自动熄灭
# 虚拟控制台；再叠加 loglevel=3（只打印 KERN_ERR），结果是开机十几秒后屏幕
# 全黑且没有任何可读输出。现改为 consoleblank=0 并移除 loglevel。
DEV_DIR=$PMAPORTS_DIR/device/testing/device-xiaomi-perseus
CMDLINE=$DEV_DIR/kernel-cmdline.conf
[ -f "$CMDLINE" ] || die "缺少 $CMDLINE"

sed -i -e "/^consoleblank=/d" -e "/^loglevel=/d" "$CMDLINE"
printf "consoleblank=0\n" >> "$CMDLINE"
echo "kernel-cmdline.conf 已清理 consoleblank/loglevel，设置 consoleblank=0"

cmdline_sha=$(sha512sum "$CMDLINE" | awk '{print $1}')
python3 - "$DEV_DIR/APKBUILD" "$cmdline_sha" <<'PY'
import re, sys
from pathlib import Path
apkbuild = Path(sys.argv[1]); sha = sys.argv[2]
text = apkbuild.read_text()
pattern = r"^[0-9a-f]{128}  kernel-cmdline\.conf$"
if not re.search(pattern, text, re.M):
    raise SystemExit("设备 APKBUILD 里找不到 kernel-cmdline.conf 的 sha512 行")
text = re.sub(pattern, f"{sha}  kernel-cmdline.conf", text, count=1, flags=re.M)
apkbuild.write_text(text)
print("已更新 device-xiaomi-perseus APKBUILD 的 kernel-cmdline.conf sha512")
PY

# --- 设备包：显式安装 sensors 固件 ------------------------------------------
python3 - "$DEV_DIR/APKBUILD" <<'PY'
import re, sys
from pathlib import Path

apkbuild = Path(sys.argv[1])
text = apkbuild.read_text()
marker = '# 本地补丁: 显式安装 sensors 固件'

if 'firmware-xiaomi-perseus-sensors' not in text:
    old = '\t\tfirmware-xiaomi-perseus\n'
    if old not in text:
        raise SystemExit('设备 APKBUILD 的 nonfree_firmware 依赖里找不到 firmware-xiaomi-perseus')
    text = text.replace(old, old + '\t\tfirmware-xiaomi-perseus-sensors\n', 1)

m = re.search(r'^pkgrel=(\d+)$', text, re.M)
if not m:
    raise SystemExit('设备 APKBUILD 中找不到 pkgrel=')
if not text.startswith(marker):
    pkgrel_upstream = int(m.group(1))
    text = marker + '\n' + text
else:
    pkgrel_upstream = int(m.group(1)) - 1

text = re.sub(r'^pkgrel=\d+$', f'pkgrel={pkgrel_upstream + 1}', text, count=1, flags=re.M)
apkbuild.write_text(text)
print('已给 device-xiaomi-perseus 增加 firmware-xiaomi-perseus-sensors 依赖，pkgrel=' + str(pkgrel_upstream + 1))
PY

# --- 附加包 perseus-tweaks -------------------------------------------------
OVERLAY_DIR=$(cd "$(dirname "$0")/.." && pwd)/pmaports-overlay/device/testing/perseus-tweaks
[ -d "$OVERLAY_DIR" ] || die "缺少 overlay 包目录: $OVERLAY_DIR"
DEST=$PMAPORTS_DIR/device/testing/perseus-tweaks
mkdir -p "$DEST"
cp -a "$OVERLAY_DIR"/. "$DEST"/
chmod 644 "$DEST"/*
echo "已安装 overlay 包到 $DEST"
echo "完成: 设备包 cmdline 与 perseus-tweaks"

# --- 附加包 perseus-charging-led（充电呼吸灯） ------------------------------
CHG_OVERLAY_DIR=$(cd "$(dirname "$0")/.." && pwd)/pmaports-overlay/device/testing/perseus-charging-led
[ -d "$CHG_OVERLAY_DIR" ] || die "缺少 overlay 包目录: $CHG_OVERLAY_DIR"
CHG_DEST=$PMAPORTS_DIR/device/testing/perseus-charging-led
mkdir -p "$CHG_DEST"
cp -a "$CHG_OVERLAY_DIR"/. "$CHG_DEST"/
chmod 644 "$CHG_DEST"/*
chmod 755 "$CHG_DEST"/perseus-charging-led.post-install
echo "已安装 overlay 包到 $CHG_DEST"
echo "完成: 设备包 cmdline 与 perseus-tweaks/charging-led"

# --- 附加包 perseus-diag（开机诊断快照） ------------------------------------
DIAG_OVERLAY_DIR=$(cd "$(dirname "$0")/.." && pwd)/pmaports-overlay/device/testing/perseus-diag
[ -d "$DIAG_OVERLAY_DIR" ] || die "缺少 overlay 包目录: $DIAG_OVERLAY_DIR"
DIAG_DEST=$PMAPORTS_DIR/device/testing/perseus-diag
mkdir -p "$DIAG_DEST"
cp -a "$DIAG_OVERLAY_DIR"/. "$DIAG_DEST"/
chmod 644 "$DIAG_DEST"/*
chmod 755 "$DIAG_DEST"/perseus-diag.post-install
# 以落盘字节重算校验和：仓库脚本曾因结尾缺换行导致校验和永远不匹配
python3 "$(cd "$(dirname "$0")" && pwd)/regen-apkbuild-sums.py" "$DIAG_DEST"
echo "已安装 overlay 包到 $DIAG_DEST"
echo "完成: 设备包 cmdline 与 perseus-tweaks/charging-led/diag"