# CI trigger #8 —— 修复 ccache 权限后重跑 kernel-only

上一轮 kernel-only 的真实失败原因已在 issue #1 抓到：

  ccache: error: failed to create temporary file for /home/pmos/.ccache/tmp/...: Permission denied

原因是 actions/cache 还原出的目录属主是 runner 用户，而 chroot 里 pmos 的 UID 是 12345。
已在缓存还原后加 chown 修正。这次重新只编内核，验证能否编过。
