#!/usr/bin/env python3
"""从 boot.img（或裸内核文件）里抽出内嵌内核 config（IKCONFIG）并校验关键选项。

kernel 在 boot.img 里可能是压缩的（pmOS 的 vmlinuz 就是 gzip 的 Image），
所以这里先找明文 IKCFG_ST，找不到就把内嵌的压缩流解压后再找。
"""
import argparse
import gzip
import io
import json
import sys
import zlib
from pathlib import Path

MARK_ST = b"IKCFG_ST"
MARK_ED = b"IKCFG_ED"

REQUIRED = {
    # DSH 的 Landlock 沙箱依赖
    "CONFIG_SECURITY_LANDLOCK": "y",
    "CONFIG_SECURITY": "y",
    "CONFIG_SECURITY_NETWORK": "y",
    "CONFIG_SECURITY_PATH": "y",
    # 无头 SSH 依赖的 USB 外设 gadget
    "CONFIG_USB_GADGET": "y",
    "CONFIG_USB_CONFIGFS": None,  # y 或 m 均可
    "CONFIG_USB_CONFIGFS_NCM": "y",
    "CONFIG_USB_CONFIGFS_ACM": "y",
    # 容器与模块
    "CONFIG_USER_NS": "y",
    "CONFIG_MODULES": "y",
}

LSM_PREFIX = "landlock,"


def parse_config(text):
    out = {}
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("CONFIG_"):
            key, _, value = line.partition("=")
            out[key] = value.strip('"')
        elif line.startswith("# CONFIG_") and line.endswith("is not set"):
            key = line.split("CONFIG_", 1)[1].split()[0]
            out["CONFIG_" + key] = "n"
    return out


def gunzip_at(blob, offset, limit=256 * 1024 * 1024):
    try:
        obj = zlib.decompressobj(31)  # 31 = gzip
        return obj.decompress(blob[offset:offset + limit])
    except zlib.error:
        return None


def try_extract(data):
    """在 data 里找若干 IKCFG_ST…IKCFG_ED 配对并尝试解压，返回 None 或 config 文本。"""
    pos = 0
    while True:
        start = data.find(MARK_ST, pos)
        if start < 0:
            return None
        end = data.find(MARK_ED, start + len(MARK_ST))
        if end < 0:
            return None
        payload = data[start + len(MARK_ST):end]
        if payload[:3] == b"\x1f\x8b\x08":
            try:
                text = gzip.GzipFile(fileobj=io.BytesIO(payload)).read().decode("utf-8", "replace")
            except OSError:
                text = None
            if text and "CONFIG_" in text:
                return text
        pos = start + 1


def find_config(blob):
    """返回 (config 文本, 说明)；找不到返回 (None, 诊断列表)。"""
    notes = []

    # 1) 明文区域里的 IKCFG_ST（真 kernel 的 config 包在 gzip 里，所以要先验证负载是不是 gzip）
    if MARK_ST in blob:
        notes.append("明文命中 IKCFG_ST")
        text = try_extract(blob)
        if text is not None:
            return text, notes
        notes.append("明文命中的 IKCFG 负载不是有效 gzip（可能是压缩流里的巧合字节），继续扫描内嵌压缩流")

    notes.append(f"明文未命中可用 IKCFG_ST（文件 {len(blob)} 字节）")

    # 2) 找内嵌 gzip 流（0x1f 0x8b 0x08）逐个尝试
    magic = b"\x1f\x8b\x08"
    offsets = []
    start = 0
    while len(offsets) < 8:
        pos = blob.find(magic, start)
        if pos < 0:
            break
        offsets.append(pos)
        start = pos + 1
    notes.append(f"发现 gzip 候选 {len(offsets)} 个: {offsets}")

    for off in offsets:
        data = gunzip_at(blob, off)
        if not data:
            notes.append(f"gzip@{off} 解压失败")
            continue
        notes.append(f"gzip@{off} 解压成功，得到 {len(data)} 字节")
        if MARK_ST in data:
            text = try_extract(data)
            if text is not None:
                notes.append(f"gzip@{off} 解压后命中 IKCFG_ST")
                return text, notes
        # 有的打包会再套一层
        inner = gunzip_at(data, 0)
        if inner and MARK_ST in inner:
            text = try_extract(inner)
            if text is not None:
                notes.append(f"gzip@{off} 解压后再次解压命中 IKCFG_ST")
                return text, notes

    notes.append("所有候选都未命中 IKCFG_ST：内核可能没开 CONFIG_IKCONFIG")
    return None, notes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image", type=Path, help="boot.img 或内核文件")
    ap.add_argument("--json", action="store_true", help="JSON 输出")
    ap.add_argument("--diag", type=Path, help="把诊断写入该文件，供 CI 汇总")
    args = ap.parse_args()

    if not args.image.exists():
        msg = f"文件不存在: {args.image}"
        if args.diag:
            args.diag.write_text(msg + "\n")
        print(f"FAIL: {msg}")
        return 2

    blob = args.image.read_bytes()
    text, notes = find_config(blob)

    lines = [f"文件: {args.image}（{len(blob)} 字节）"] + ["  " + n for n in notes]

    if text is None:
        out = "\n".join(lines + ["结论: 无法抽取内核 config，判为失败"])
        print(out)
        if args.diag:
            args.diag.write_text(out + "\n")
        return 1

    config = parse_config(text)
    failures = []
    for key, want in REQUIRED.items():
        have = config.get(key, "n")
        if want is None:
            if have not in ("y", "m"):
                failures.append(f"{key} 期望 y 或 m，实际 {have}")
        elif have != want:
            failures.append(f"{key} 期望 {want}，实际 {have}")

    lsm = config.get("CONFIG_LSM", "")
    if not lsm.startswith(LSM_PREFIX):
        failures.append(f"CONFIG_LSM 未以 landlock 开头: {lsm!r}")

    lines.append(f"CONFIG_SECURITY_LANDLOCK={config.get('CONFIG_SECURITY_LANDLOCK', 'n')}")
    lines.append(f"CONFIG_LSM={lsm}")
    lines.extend(f"FAIL: {f}" for f in failures)
    lines.append("结论: PASS" if not failures else f"结论: {len(failures)} 项不满足")
    out = "\n".join(lines)
    print(out)
    if args.diag:
        args.diag.write_text(out + "\n")

    if args.json:
        print(json.dumps({"landlock": config.get("CONFIG_SECURITY_LANDLOCK"), "failures": failures}, ensure_ascii=False))
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
