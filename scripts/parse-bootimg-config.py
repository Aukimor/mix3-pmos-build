#!/usr/bin/env python3
"""从 boot.img 里抽出内嵌内核 config（IKCONFIG）并校验关键选项。"""
import argparse
import gzip
import io
import json
import sys
from pathlib import Path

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
    # 容器/构建
    "CONFIG_USER_NS": "y",
    "CONFIG_MODULES": "y",
}

REQUIRED_LSM_PREFIX = "landlock,"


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


def extract_ikconfig(blob):
    start = blob.find(b"IKCFG_ST")
    if start < 0:
        raise SystemExit("boot.img 内找不到 IKCFG_ST：内核可能未开 CONFIG_IKCONFIG")
    end = blob.find(b"IKCFG_ED", start)
    if end < 0:
        raise SystemExit("boot.img 内找不到 IKCFG_ED")
    payload = blob[start + len(b"IKCFG_ST"):end]
    try:
        return gzip.GzipFile(fileobj=io.BytesIO(payload)).read().decode("utf-8", "replace")
    except OSError as exc:
        raise SystemExit(f"解压内嵌 config 失败: {exc}") from exc


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("image", type=Path, help="待检查的 boot.img")
    ap.add_argument("--json", action="store_true", help="以 JSON 输出结果")
    args = ap.parse_args()

    blob = args.image.read_bytes()
    config = parse_config(extract_ikconfig(blob))

    failures = []
    for key, want in REQUIRED.items():
        have = config.get(key, "n")
        if want is None:
            if have not in ("y", "m"):
                failures.append(f"{key} 期望 y 或 m，实际 {have}")
        elif have != want:
            failures.append(f"{key} 期望 {want}，实际 {have}")

    lsm = config.get("CONFIG_LSM", "")
    if not lsm.startswith(REQUIRED_LSM_PREFIX):
        failures.append(f"CONFIG_LSM 未以 landlock 开头: {lsm!r}")

    result = {
        "image": str(args.image),
        "landlock": config.get("CONFIG_SECURITY_LANDLOCK", "n"),
        "lsm": lsm,
        "failures": failures,
    }
    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        print(f"CONFIG_SECURITY_LANDLOCK={result['landlock']}")
        print(f"CONFIG_LSM={lsm}")
        for item in failures:
            print(f"FAIL: {item}")
        print("PASS" if not failures else f"{len(failures)} 项不满足")
    return 0 if not failures else 1


if __name__ == "__main__":
    sys.exit(main())
