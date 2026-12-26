# CI trigger #6 —— sensors 固件补强

`device-xiaomi-perseus` 的 nonfree-firmware 依赖显式加入 `firmware-xiaomi-perseus-sensors`。

- 影响：Perseus 传感器校准、配置与 ACDB 文件进入 rootfs；
- 工作流诊断会打印相关依赖安装日志；
- 设备包 pkgrel 提升为 1；
- 其他镜像内容不变。
