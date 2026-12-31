#!/usr/bin/env python3
"""按目录内实际字节重算 APKBUILD 的 sha512sums。

仓库里 perseus-diag 脚本曾因结尾缺一个换行，导致 APKBUILD 声明的
sha512 与 pmaports 工作副本里的字节永远不一致，构建连续失败 11 次。
这里以落盘文件为准重算，杜绝该类漂移。
"""
import hashlib
import pathlib
import re
import sys


def main() -> int:
    d = pathlib.Path(sys.argv[1])
    ab = d / "APKBUILD"
    text = ab.read_text()
    m = re.search(r'^source="(.*?)"$', text, re.S | re.M)
    if not m:
        print("APKBUILD 中找不到 source= 块", file=sys.stderr)
        return 1
    files = [ln.strip() for ln in m.group(1).splitlines() if ln.strip()]
    lines = []
    for f in files:
        p = d / f
        if not p.is_file():
            print("source 列出的文件不存在: %s" % f, file=sys.stderr)
            return 1
        lines.append("%s  %s" % (hashlib.sha512(p.read_bytes()).hexdigest(), f))
    block = 'sha512sums="\n' + "\n".join(lines) + '\n"'
    text = re.sub(r'sha512sums="[^"]*"', block, text, count=1, flags=re.S)
    ab.write_text(text)
    print("已按实际字节重算 sha512sums（%d 个文件）" % len(files))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
