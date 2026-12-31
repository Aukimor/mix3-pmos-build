#!/usr/bin/env python3
"""在已解包的内核源码里，让 i2c@a98000 走 FIFO，绕过 GENI DMA。

perseus 上触摸（stmfts@49）挂在这条总线上，DMA 事务稳定失败：
  gpi a00000.dma-controller: Error in Transaction
  geni_i2c a98000.i2c: DMA txn failed:3
  geni_i2c a98000.i2c: GPI transfer failed: -5
结果 stmfts probe 返回 -EIO，读回全是 0xff，触摸失效。
去掉该节点的 dmas / dma-names 后，geni_i2c 会退回 FIFO 模式。
"""
import pathlib
import re
import sys


TARGET_NODE = "i2c@a98000"


def strip_props(block: str) -> tuple[str, int]:
    removed = 0
    out = []
    lines = block.splitlines(keepends=True)
    i = 0
    while i < len(lines):
        line = lines[i]
        if re.match(r"\s*(dmas|dma-names)\s*=", line):
            removed += 1
            # 吃掉多行属性，直到以分号结尾的那一行
            while not lines[i].rstrip().endswith(";"):
                i += 1
                if i >= len(lines):
                    break
            i += 1
            continue
        out.append(line)
        i += 1
    return "".join(out), removed


def patch_file(path: pathlib.Path) -> int:
    text = path.read_text()
    idx = text.find(TARGET_NODE)
    if idx < 0:
        return 0
    start = text.rfind("\n", 0, idx)
    depth = 0
    end = None
    for pos in range(idx, len(text)):
        ch = text[pos]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                end = pos + 1
                break
    if end is None:
        return 0
    block = text[start:end]
    new_block, removed = strip_props(block)
    if removed:
        path.write_text(text[:start] + new_block + text[end:])
    return removed


def main() -> int:
    root = pathlib.Path(sys.argv[1])
    hits = 0
    for dts in root.rglob("sdm845*.dts*"):
        n = patch_file(dts)
        if n:
            print("%s: 移除 dmas/dma-names %d 处" % (dts, n))
            hits += n
    if not hits:
        print("警告: 没有在 %s 下找到 %s 的 dmas，未做修改" % (root, TARGET_NODE), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
