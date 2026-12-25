# CI trigger #5 —— /usr/bin 修复

run 4 的失败原因已确认：Alpine postcheck 禁止 `/usr/local`，所以 `perseus-tweaks` 包没进入 rootfs。

这次把 `leijun` / `jinfan` 移到 `/usr/bin`，doas 规则和自调用路径同步更新，sha512 也已重算。
