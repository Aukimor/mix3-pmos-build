# CI trigger #4 —— 功能增强版

在上一轮成功的基础上加：

- Alpine 源换成 `mirrors.aliyun.com`（国内可达）
- `locale = zh_CN.UTF-8` + `musl-locales` / `musl-locales-lang`
- 时区 `Asia/Shanghai`（沿用）
- 用户名 `user`
- 新增本地包 `perseus-tweaks`：`leijun` / `jinfan` 屏幕开关、doas 免密、root 仅公钥 SSH
- 内核 cmdline 追加 `consoleblank=15`

未包含：GNOME/Phosh（需另建 UI 变体）、root 密码登录、默认密码 1234。
