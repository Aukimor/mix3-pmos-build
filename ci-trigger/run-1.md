# CI trigger

推送本文件（或本目录下任意文件）会触发 `build-pmos-perseus` 工作流的 build-only 运行。

- 用途：验证 arm64 runner + pmaports/pmbootstrap 固定版本 + 内核 config 补丁 + 镜像导出这条链。
- build-only 表示没有配置 `PMOS_PASSWORD` / `SSH_PUBKEY`，产出的镜像不可登录，仅供校验。
- 第 1 次触发。
