# CI trigger #9 —— 修复 Fix cache ownership 步骤后重跑 kernel-only

run 51895841099 在 `Fix cache ownership` 步骤失败：`sudo chown -R 12345:12345` 之后，
目录属主已变成 12345，紧接着以 runner 用户执行 `chmod` 无权修改权限，导致步骤失败。
已把 `chmod` 也改为 `sudo chmod`。再次触发 kernel-only 验证。
