# CI trigger #10 —— 修复固件路径并启用 root 公钥登录

根据设备上的 `journalctl -k` 日志，7.1-rc1 DTS 使用 `qcom/sdm845/Xiaomi/perseus/...` 和 `qca/sdm845/Xiaomi/perseus/...`，
而 v26.06 firmware 包安装的是小写 `perseus` 路径，导致 modem/ADSP/CDSP/Venus/蓝牙固件加载失败（-ENOENT）。

perseus-tweaks 现在创建兼容 symlink，并把同一把 SSH 公钥写入 `/root/.ssh/authorized_keys`。
本轮按 full 构建完整镜像（kernel-only marker 已改为 disabled）。
