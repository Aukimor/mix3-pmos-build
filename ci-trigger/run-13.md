# CI trigger #13 —— packages 缓存属主修复

run 51912219891 的 usr/lib 改动已生效（postcheck 不再报 /lib 警告），但打包最后一步失败：
`can't create /home/pmos/packages//pmos/aarch64/perseus-tweaks-1-r1.apk: Permission denied`。

原因：actions/cache 还原的 `pmos-work/packages` 属主是 runner 用户，而 chroot 内 pmos 用户 UID 为 12345。
之前 Fix cache ownership 只覆盖 cache_ccache_aarch64 与 cache_distfiles，漏了 packages。

现在在 Restore kernel package 之后统一 chown + 删陈旧 APKINDEX 合为一步。
