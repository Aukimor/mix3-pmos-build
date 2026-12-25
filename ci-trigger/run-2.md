# CI trigger #2

这次带登录公钥（`keys/authorized_keys`），产出的镜像是可 SSH 登录的。

- 触发方式：push 到 `ci-trigger/**`，避免需要 token 调 workflow_dispatch。
- 与上一次 build-only 的区别：`Prepare login key` 会读出公钥，`ssh_keys=true`，镜像写入 authorized_keys。
- concurrency 设了 `cancel-in-progress`，所以这一次会把仍在编译的 build-only 运行取消掉，是有意的。
