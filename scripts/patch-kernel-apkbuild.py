#!/usr/bin/env python3
"""把 disable-i2c-dma.py 挂进内核 APKBUILD 的 prepare()。

做法：把原来的 prepare() 改名为 prepare_orig_pmos()，再追加一个新的
prepare()，先调用原函数，再执行我们的设备树修改。幂等：已打过就跳过。
"""
import pathlib
import re
import shutil
import sys

MARK = "# 本地补丁: i2c@a98000 走 FIFO（触摸 DMA 失败）"

WRAPPER = """
%s
prepare() {
\tprepare_orig_pmos
\tpython3 "$startdir/disable-i2c-dma.py" "$builddir"
}
""" % MARK


def main() -> int:
    aport = pathlib.Path(sys.argv[1])
    apkbuild = aport / "APKBUILD"
    text = apkbuild.read_text()

    if MARK in text:
        print("内核 APKBUILD 已含 DMA 补丁，跳过")
        return 0

    m = re.search(r"^prepare\s*\(\)\s*\{", text, re.M)
    if not m:
        print("内核 APKBUILD 里找不到 prepare()", file=sys.stderr)
        return 1

    text = text[:m.start()] + "prepare_orig_pmos() {" + text[m.end():]
    text = text.rstrip("\n") + "\n" + WRAPPER
    apkbuild.write_text(text)

    helper = pathlib.Path(__file__).with_name("disable-i2c-dma.py")
    shutil.copy2(helper, aport / "disable-i2c-dma.py")
    print("已给内核 APKBUILD 挂上 i2c DMA 补丁")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
