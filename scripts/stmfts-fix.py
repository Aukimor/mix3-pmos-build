#!/usr/bin/env python3
"""在已解包的内核源码里应用 perseus 触摸修复（stmfts FTS5）：

1. drivers/input/touchscreen/stmfts.c：应用 stmfts5-fifo.patch（来自
   Mechres/xiaomi-mi8-dipper kernel/0002-input-stmfts-bound-fts5-fifo-reads.patch）：
   - 只读取 FIFO 中实际排队的事件（先 8 字节，再按 event[7]&0x1f 读剩余），
     不再固定读 256 字节；
   - 事件 ID 取高 4 位，遇到 status/user 报告后继续解析后续 release；
   - 输入打开时设置主动多点扫描 0x01（原 v4 代码写 0xff）；
   - 校验 slot ID 不超过分配的槽位数。
2. arch/arm64/boot/dts/qcom/sdm845-xiaomi-perseus.dts：
   - 触摸节点补标准 reset-gpios = <&tlmm 32 GPIO_ACTIVE_LOW>；
   - ts_int_default 中断脚由 bias-pull-down 改为 bias-pull-up。
"""
import pathlib
import re
import subprocess
import sys


def patch_dts(dts: pathlib.Path) -> None:
    text = dts.read_text()
    node = re.search(
        r'compatible = "st,stmfts5", "st,stmfts", "st,fts";.*?\n\t\};',
        text,
        re.S,
    )
    if not node:
        raise SystemExit("DTS 中找不到 stmfts5 触摸节点")
    block = node.group(0)
    if "reset-gpios = <&tlmm 32" not in block:
        block, n = re.subn(
            r'(interrupts-extended = <&tlmm 31 IRQ_TYPE_LEVEL_LOW>;\n)',
            r'\1\t\treset-gpios = <&tlmm 32 GPIO_ACTIVE_LOW>;\n',
            block,
            count=1,
        )
        if n != 1:
            raise SystemExit("DTS 触摸节点中找不到 interrupts-extended")
        text = text[:node.start()] + block + text[node.end():]
    m = re.search(r'ts_int_default: ts-int-default-state \{(.*?)\n\t\};', text, re.S)
    if not m:
        raise SystemExit("DTS 中找不到 ts_int_default 引脚状态")
    block = m.group(0)
    if "bias-pull-down;" in block:
        new_block = block.replace("bias-pull-down;", "bias-pull-up;", 1)
        text = text[:m.start()] + new_block + text[m.end():]
    dts.write_text(text)
    print("已修正 perseus DTS：reset-gpios + ts_int_default 上拉")


def main() -> int:
    startdir = pathlib.Path(sys.argv[1])
    builddir = pathlib.Path(sys.argv[2])

    driver = builddir / "drivers/input/touchscreen/stmfts.c"
    if not driver.is_file():
        raise SystemExit(f"找不到 {driver}")
    src = driver.read_text()
    if "STMFTS5_SCAN_ACTIVE_MULTI_TOUCH" not in src:
        patch = startdir / "stmfts5-fifo.patch"
        if not patch.is_file():
            raise SystemExit(f"找不到 {patch}")
        res = subprocess.run(["patch", "-p1", "-N", "-i", str(patch)], cwd=builddir)
        if res.returncode != 0:
            raise SystemExit(f"stmfts5-fifo.patch 应用失败: rc={res.returncode}")
        print("已应用 stmfts5-fifo.patch")
    else:
        print("stmfts5-fifo.patch 已应用，跳过")

    dts = builddir / "arch/arm64/boot/dts/qcom/sdm845-xiaomi-perseus.dts"
    if not dts.is_file():
        raise SystemExit(f"找不到 {dts}")
    patch_dts(dts)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
