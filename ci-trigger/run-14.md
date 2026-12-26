# CI trigger #14 —— 索引删除失败与重建

run 51912704254 仍报 UNTRUSTED signature，说明上一步删索引没生效：
`sudo chmod -R u+rwX,go+rX` 之后目录属主是 12345 且 runner 只有读+执行权限，
`find -delete` 无权删除，错误被 `2>/dev/null || true` 吞掉了。

两处修正：
1. 先 `sudo find ... -exec rm -f` 删索引，再 chown/chmod，顺序反过来；删完打印剩余索引做验证。
2. install 前跑 `pmbootstrap index`，用当前 runner 的 abuild key 重建本地仓库索引，
   缓存的 kernel apk 仍算已编译，不必重编内核。
