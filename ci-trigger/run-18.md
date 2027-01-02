# CI trigger #18 —— FTS5 触摸修复（kernel-only）

设备现象：MIX 3 的 stmfts5 驱动读事件全为 0xff（unknown FTS5 event 0xff），
即使 DTB 补了 reset-gpios 并把中断脚改为上拉也一样。

本次改动（只编内核，不重建 rootfs）：
- 应用 Mi 8 的 stmfts5 FIFO 修复补丁：按 FIFO 计数有界读取（8 字节 + 剩余）、
  事件 ID 取高 4 位、遇到 status/user 报告继续解析、主动多点扫描 0x01、校验 slot ID；
- perseus DTS 触摸节点补 reset-gpios = <&tlmm 32 GPIO_ACTIVE_LOW>，
  ts_int_default 改为 bias-pull-up；
- 内核 pkgrel 升到 r2，强制缓存失效重编；
- kernel-only 产物（内核 APK）发布到 GitHub Release 以便下载验证。
