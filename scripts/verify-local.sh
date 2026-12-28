#!/bin/bash
# 本地静态校验：语法、工作流结构、跨文件版本一致性。不需要 arm64 主机。
set -uo pipefail

cd "$(dirname "$0")/.." || exit 1
fail=0
ok()   { echo "  OK   $*"; }
bad()  { echo "  FAIL $*"; fail=$((fail + 1)); }
skip() { echo "  SKIP $*"; }

echo '== 1. shell 语法'
for f in scripts/*.sh; do
  if bash -n "$f" 2>/dev/null; then ok "bash -n $f"; else bad "bash -n $f"; fi
done

echo '== 2. python 语法'
for f in scripts/*.py; do
  if python3 -c "import ast,sys; ast.parse(open(sys.argv[1], encoding='utf-8').read())" "$f" 2>/dev/null; then
    ok "ast.parse $f"
  else
    bad "ast.parse $f"
  fi
done

echo '== 3. 工作流结构'
if python3 scripts/test-perseus-diag.py; then
  ok "开机诊断快照模拟测试"
else
  bad "开机诊断快照模拟测试"
fi

WF=.github/workflows/build-pmos-perseus.yml
if [ -f "$WF" ]; then
  grep -qP '\t' "$WF" && bad "$WF 含 tab（YAML 禁止）" || ok "$WF 无 tab"
  for key in '^on:' '^jobs:' '^  build:' 'runs-on: ubuntu-24.04-arm'; do
    grep -qE "$key" "$WF" && ok "$WF 含 $key" || bad "$WF 缺 $key"
  done
  # 只允许已声明的非敏感选项。
  unexpected=$(grep -oE 'inputs\.[A-Za-z0-9_-]+' "$WF" | sort -u | grep -Ev '^inputs\.(task|ui|allow_key_only)$' || true)
  if [ -n "$unexpected" ]; then bad "$WF 引用了非预期 inputs: $unexpected"; else ok "$WF 仅使用允许的构建选项"; fi
  if grep -qE 'inputs\.[A-Za-z_]+.*(PASSWORD|PUBKEY)' "$WF"; then bad "$WF 从 inputs 取敏感值"; else ok "$WF 敏感值只来自 secrets"; fi
  if grep -qE 'secrets\.[A-Z_]+' "$WF"; then ok "$WF 通过 secrets. 取敏感值"; else bad "$WF 未使用 secrets."; fi
  # 不允许把密码写进日志或命令行回显
  # 只拦真正的变量展开（echo "$PW" / echo "${PMOS_PASSWORD}"），不拦提到变量名的提示文案
  if grep -qE 'echo[^|]*(\$\{?PW\}?|\$\{?PMOS_PASSWORD\}?)' "$WF"; then
    bad "$WF 可能回显密码变量"
  else
    ok "$WF 未回显密码变量"
  fi
else
  bad "缺少 $WF"
fi

echo '== 4. 跨文件版本一致性'
wf_commit=$(grep -oE 'PMAPORTS_COMMIT: [0-9a-f]{40}' "$WF" 2>/dev/null | awk '{print $2}')
wf_pmb=$(grep -oE 'PMBOOTSTRAP_COMMIT: [0-9a-f]{40}' "$WF" 2>/dev/null | awk '{print $2}')
sh_commit=$(grep -oE 'PIN_COMMIT:-[0-9a-f]{40}' scripts/prepare-pmaports.sh | sed 's/.*:-//')
sh_pmb=$(grep -oE 'PMBOOTSTRAP_COMMIT:-[0-9a-f]{40}' scripts/prepare-pmaports.sh | sed 's/.*:-//')

[ -n "$wf_commit" ] && ok "工作流 pmaports commit: $wf_commit" || bad '工作流缺少 PMAPORTS_COMMIT'
[ -n "$sh_commit" ] && ok "prepare 默认 commit: $sh_commit" || skip 'prepare 未硬编码 commit'
if [ -n "$wf_commit" ] && [ -n "$sh_commit" ] && [ "$wf_commit" != "$sh_commit" ]; then
  bad "pmaports commit 不一致: 工作流 $wf_commit vs prepare $sh_commit"
fi
if [ -n "$wf_pmb" ]; then ok "工作流 pmbootstrap commit: $wf_pmb"; else bad '工作流缺少 PMBOOTSTRAP_COMMIT'; fi
[ -n "$sh_pmb" ] && skip "prepare 未固定 pmbootstrap（由工作流负责）"

# README 里的固定版本必须能在工作流里找到
if [ -f README.md ]; then
  for c in "$wf_commit" "$wf_pmb"; do
    [ -z "$c" ] && continue
    grep -q "$c" README.md && ok "README 记录 $c" || bad "README 未记录 $c"
  done
fi

echo '== 5. 上游 config sha512 长度'
sha=$(grep -oE 'UPSTREAM_CFG_SHA512:-[0-9a-f]+' scripts/prepare-pmaports.sh | sed 's/.*:-//')
if [ "${#sha}" -eq 128 ]; then ok "UPSTREAM_CFG_SHA512 长度 128"; else bad "UPSTREAM_CFG_SHA512 长度 ${#sha}"; fi

echo '== 5b. perseus-tweaks 打包约束（对应两类真实构建失败）'
APK=pmaports-overlay/device/testing/perseus-tweaks/APKBUILD
if [ -f "$APK" ]; then
  # 失败之一：abuild postcheck 报 Packages must not put anything under /lib
  if grep -qE '\$pkgdir/lib/' "$APK"; then
    bad "$APK 写入了 \$pkgdir/lib/（abuild 会拒绝，应改用 usr/lib）"
  else
    ok "$APK 未写入 \$pkgdir/lib/"
  fi
  # 符号链接目标必须是 /usr/lib 下的绝对路径，否则运行时解析不到
  badlink=$(grep -oE '^\s*ln -s [^ ]+' "$APK" | awk '{print $3}' | grep -v '^/usr/lib/' || true)
  if [ -n "$badlink" ]; then bad "$APK 有非 /usr/lib 的链接目标: $badlink"; else ok "$APK 链接目标均在 /usr/lib 下"; fi
  # 固件兼容链接必须覆盖 DTS 使用的大小写路径
  grep -q 'sdm845/Xiaomi/perseus' "$APK" && ok "$APK 覆盖 DTS 的 Xiaomi/perseus 路径" || bad "$APK 缺少 Xiaomi/perseus 兼容链接"
  # 电源键服务：缺 evtest(--grab) 就退化成“任何按键都唤醒”，功能失效
  grep -qE '^depends=".*evtest' "$APK" && ok "$APK 依赖 evtest" || bad "$APK 缺 evtest 依赖"
  for p in perseus-keyd perseus-screen-toggle perseus-keyd.service; do
    grep -q "$p" "$APK" && ok "$APK 含 $p" || bad "$APK 缺 $p"
  done
  for p in qca/crbtfw21.tlv root-authorized_keys 60-perseus-sshd.conf; do
    grep -q "$p" "$APK" && ok "$APK 含 $p" || bad "$APK 缺 $p"
  done
else
  bad "缺少 $APK"
fi

echo '== 5c. 工作流缓存必须同时含 packages 与 abuild 密钥'
if [ -f "$WF" ]; then
  grep -q 'pmos-work/packages' "$WF" && ok '缓存含 packages' || bad '缓存缺 packages'
  grep -q 'pmos-work/config_abuild' "$WF" && ok '缓存含 config_abuild（签名密钥）' || bad '缓存缺 config_abuild，会再次 UNTRUSTED signature'
  grep -q 'config_apk_keys' "$WF" && ok '恢复后会把公钥补进 config_apk_keys' || bad '缺少公钥信任步骤'
fi

echo '== 6. 可选：对已存在的 config 跑 pmOS kconfig 检查'
CFG=${PMAPORTS_DIR:-}/device/community/linux-postmarketos-qcom-sdm845/config-postmarketos-qcom-sdm845.aarch64
PMB_SRC=${PMB_SRC:-}
if [ -n "${PMAPORTS_DIR:-}" ] && [ -f "$CFG" ] && [ -n "$PMB_SRC" ] && [ -d "$PMB_SRC/pmb" ]; then
  for sym in SECURITY_LANDLOCK SECURITY_NETWORK SECURITY_PATH SECURITY_YAMA; do
    if grep -qx "CONFIG_$sym=y" "$CFG"; then ok "$CFG 含 CONFIG_$sym=y"; else bad "$CFG 缺 CONFIG_$sym=y"; fi
  done
  grep -q '^CONFIG_LSM="landlock,' "$CFG" && ok 'CONFIG_LSM 以 landlock 开头' || bad 'CONFIG_LSM 未以 landlock 开头'
else
  skip '未提供 PMAPORTS_DIR + PMB_SRC，跳过内核 config 检查'
fi

echo
if [ "$fail" -eq 0 ]; then echo "全部检查通过"; exit 0; else echo "$fail 项失败"; exit 1; fi