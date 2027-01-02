#!/usr/bin/env python3
"""把 disable-i2c-dma.py 与 stmfts-fix.py 挂进内核 APKBUILD 的 prepare()。

做法：把原来的 prepare() 改名为 prepare_orig_pmos()，再追加一个新的
prepare()，先调用原函数，再执行我们的设备树与触摸驱动修改。幂等：已打过就跳过。
"""
import pathlib
import re
import shutil
import sys

MARK = "# 本地补丁: i2c14 走 FIFO（触摸 DMA 失败）+ FTS5 触摸修复"

WRAPPER = """
%s
prepare() {
	prepare_orig_pmos || exit 1
	python3 "$startdir/disable-i2c-dma.py" "$builddir" || exit 1
	python3 "$startdir/stmfts-fix.py" "$startdir" "$builddir" || exit 1
}
""" % MARK

HELPERS = ("disable-i2c-dma.py", "stmfts-fix.py", "stmfts5-fifo.patch")


def main() -> int:
    aport = pathlib.Path(sys.argv[1])
    apkbuild = aport / "APKBUILD"
    text = apkbuild.read_text()

    here = pathlib.Path(__file__).with_name
    for name in HELPERS:
        src = here(name)
        dst = aport / name
        if not dst.exists() or not dst.samefile(src):
            shutil.copy2(src, dst)

    if MARK in text:
        print("内核 APKBUILD 已含 DMA + FTS5 补丁，跳过")
        return 0

    m = re.search(r"^prepare\s*\(\)\s*\{", text, re.M)
    if not m:
        print("内核 APKBUILD 里找不到 prepare()", file=sys.stderr)
        return 1

    text = text[:m.start()] + "prepare_orig_pmos() {" + text[m.end():]
    text = text.rstrip("\n") + "\n" + WRAPPER
    apkbuild.write_text(text)
    print("已给内核 APKBUILD 挂上 i2c DMA + FTS5 触摸补丁")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
