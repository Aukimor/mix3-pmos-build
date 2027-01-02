#!/usr/bin/env python3
"""让 perseus 的 i2c14 走 FIFO，绕过 GENI DMA。

perseus 上触摸挂在 i2c14（a98000.i2c）上，GENI DMA 事务失败：
  gpi a00000.dma-controller: Error in Transaction
  geni_i2c a98000.i2c: DMA txn failed:3
  geni_i2c a98000.i2c: GPI transfer failed: -5
dmas/dma-names 同时来自基础 sdm845.dtsi 与 perseus 的 &i2c14 覆盖节点，
只在覆盖节点里删除属性无法去掉基础节点继承的属性；这里在 &i2c14 覆盖
节点里写入 /delete-property/ dmas 与 /delete-property/ dma-names，
dtc 合并后会真正删掉，geni_i2c 便退回 FIFO 模式。
"""
import pathlib
import re
import sys


def find_block(text: str, idx: int) -> tuple[int, int]:
    open_brace = text.find("{", idx)
    if open_brace < 0:
        return -1, -1
    depth = 0
    for pos in range(open_brace, len(text)):
        ch = text[pos]
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return open_brace, pos + 1
    return -1, -1


def strip_props(block: str) -> tuple[str, int]:
    removed = 0
    out = []
    lines = block.splitlines(keepends=True)
    i = 0
    while i < len(lines):
        line = lines[i]
        if re.match(r"\s*(dmas|dma-names)\s*=", line):
            removed += 1
            while not lines[i].rstrip().endswith(";"):
                i += 1
                if i >= len(lines):
                    break
            i += 1
            continue
        out.append(line)
        i += 1
    return "".join(out), removed


def patch_perseus(path: pathlib.Path) -> int:
    text = path.read_text()
    idx = text.find("&i2c14 {")
    if idx < 0:
        return 0
    open_brace, end = find_block(text, idx)
    if open_brace < 0:
        return 0
    block = text[idx:end]
    if "/delete-property/ dmas;" in block:
        print("%s: dmas 已删除，跳过" % path)
        return 1
    first_nl = block.find("\n")
    head = block[:first_nl + 1]
    body = block[first_nl + 1:]
    body, removed = strip_props(body)
    if removed < 2:
        print("警告: %s 的 &i2c14 节点中只找到 %d 处 dmas/dma-names" % (path, removed), file=sys.stderr)
        return 0
    new_block = head + "\t/delete-property/ dmas;\n\t/delete-property/ dma-names;\n" + body
    path.write_text(text[:idx] + new_block + text[end:])
    print("%s: &i2c14 移除 dmas/dma-names %d 处（/delete-property/）" % (path, removed))
    return removed


def main() -> int:
    root = pathlib.Path(sys.argv[1])
    hits = 0
    found = 0
    for dts in root.rglob("sdm845-xiaomi-perseus.dts"):
        found += 1
        hits += patch_perseus(dts)
    if not found:
        print("警告: 没有在 %s 下找到 sdm845-xiaomi-perseus.dts" % root, file=sys.stderr)
        return 1
    if not hits:
        print("警告: 没有在 perseus DTS 的 &i2c14 节点中移除 dmas/dma-names", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
