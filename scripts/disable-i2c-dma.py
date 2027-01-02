#!/usr/bin/env python3
"""perseus 的 i2c14 必须保留 dmas / dma-names。

r3 内核实测：去掉 dmas/dma-names 后 geni_i2c probe 报
  geni_i2c a98000.i2c: error -ENODEV: Failed to get tx DMA ch
因为该 QUP 的硬件 FIFO 被禁用（GENI_IF_DISABLE_RO 的 FIFO_IF_DISABLE 置位），
geni_i2c 只能走 GPI DMA 模式；没有 dmas 时 probe 失败，i2c14 适配器不注册，
stmfts 根本不 probe。因此本脚本不再修改设备树，仅确认 dmas 仍在。
"""
import pathlib
import re
import sys


def main() -> int:
    root = pathlib.Path(sys.argv[1])
    found = 0
    for dts in root.rglob("sdm845-xiaomi-perseus.dts"):
        found += 1
        text = dts.read_text()
        if "/delete-property/ dmas;" in text:
            print("警告: %s 含 /delete-property/ dmas，硬件 FIFO 被禁用的 QUP 无法 probe" % dts, file=sys.stderr)
            return 1
        if not re.search(r"dma-names\s*=", text):
            print("警告: %s 中缺少 dma-names，i2c14 将无法 probe" % dts, file=sys.stderr)
            return 1
        print("%s: 保留 dmas/dma-names（GPI DMA 必需）" % dts)
    if not found:
        print("警告: 没有在 %s 下找到 sdm845-xiaomi-perseus.dts" % root, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
