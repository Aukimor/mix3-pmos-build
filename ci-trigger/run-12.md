# CI trigger #12 —— firmware 兼容链接改写 usr/lib

run 51911783237 失败于 perseus-tweaks 打包：abuild postcheck 报 `Packages must not put anything under /lib`，
因为 Alpine 的 /lib 是 usr/lib 的符号链接，包内不能直接写 /lib 路径。

符号链接改为安装到 usr/lib/firmware/...，链接目标也写成 /usr/lib/firmware/...（运行时 /lib 与 /usr/lib 等价）。
