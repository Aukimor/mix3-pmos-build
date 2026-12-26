#!/bin/bash
# 刷机前静态自检：检查解压出来的 pmOS 镜像是否完整可用。只读文件，不连手机。
set -uo pipefail

IMG_DIR=${1:-}
if [ -z "$IMG_DIR" ] || [ ! -d "$IMG_DIR" ]; then
  echo "用法: $0 <镜像目录>   例如: $0 ./out" >&2
  exit 2
fi

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
IMG_DIR=$(cd "$IMG_DIR" && pwd)
cd "$IMG_DIR" || exit 2

fail=0
ok()   { echo "  OK   $*"; }
bad()  { echo "  FAIL $*"; fail=$((fail + 1)); }
warn() { echo "  WARN $*"; }

echo '== 1. 必需文件'
for f in boot.img xiaomi-perseus.img; do
  if [ -f "$f" ]; then ok "存在 $f ($(du -h --apparent-size "$f" | cut -f1))"; else bad "缺少 $f"; fi
done

echo '== 2. boot.img 结构'
if [ -f boot.img ]; then
  magic=$(dd if=boot.img bs=1 count=8 2>/dev/null)
  if [ "$magic" = 'ANDROID!' ]; then ok 'boot.img 有 ANDROID! 头'; else bad 'boot.img 头部不是 ANDROID!'; fi
  size=$(wc -c < boot.img)
  if [ "$size" -gt 10000000 ] && [ "$size" -lt 80000000 ]; then
    ok "boot.img 大小合理 (${size} 字节)"
  else
    warn "boot.img 大小 ${size} 字节，超出预期范围"
  fi
fi

echo '== 3. Landlock 是否编进内核'
if [ -f boot.img ]; then
  parser=$SCRIPT_DIR/parse-bootimg-config.py
  if command -v python3 >/dev/null 2>&1 && [ -f "$parser" ]; then
    if python3 "$parser" boot.img; then ok 'Landlock/USB/USER_NS 断言通过'; else bad 'Landlock 断言失败'; fi
  else
    warn '缺少 python3 或解析器，跳过内核 config 检查'
  fi
fi

echo '== 4. DTB 附带情况'
if [ -f boot.img ]; then
  if grep -qa 'sdm845-xiaomi-perseus' boot.img 2>/dev/null; then
    ok 'boot.img 内可见 sdm845-xiaomi-perseus 标识'
  else
    warn 'boot.img 未直接搜到 DTB 名称（可能被压缩，不一定有问题）'
  fi
fi

echo '== 5. rootfs 镜像'
if [ -f xiaomi-perseus.img ]; then
  if command -v file >/dev/null 2>&1; then
    desc=$(file -b xiaomi-perseus.img)
    case "$desc" in
      *sparse*) ok "rootfs 是 sparse 镜像";;
      *filesystem*) ok "rootfs 是文件系统镜像";;
      *) warn "rootfs 类型未识别: $desc";;
    esac
  else
    warn '没有 file 命令，跳过类型检查'
  fi
  ok "rootfs 大小 $(wc -c < xiaomi-perseus.img) 字节 ($(du -h --apparent-size xiaomi-perseus.img | cut -f1))"
fi

echo '== 6. dtbs 目录'
if [ -d dtbs ]; then
  n=$(find dtbs -name '*.dtb' | wc -l)
  if [ "$n" -gt 0 ]; then
    ok "dtbs/ 内有 $n 个 dtb"
    if find dtbs -name 'sdm845-xiaomi-perseus.dtb' | grep -q .; then ok '含 sdm845-xiaomi-perseus.dtb'; else bad '缺少 sdm845-xiaomi-perseus.dtb'; fi
  else
    warn 'dtbs/ 为空'
  fi
else
  warn '没有 dtbs/ 目录（pmbootstrap 导出的快照通常不含）'
fi

echo
if [ "$fail" -eq 0 ]; then echo '自检通过，可进入 fastboot 流程。'; exit 0; else echo "$fail 项失败，先别刷。"; exit 1; fi
