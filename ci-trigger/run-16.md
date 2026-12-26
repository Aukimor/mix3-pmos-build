# CI trigger #16 —— 验证缓存密钥复用路径

run 51913757088 成功，但它是 `kernel-v2-*` 新 key 的冷缓存运行：缓存里没有 config_abuild，
密钥是当场生成的，所以“从缓存恢复密钥”这条分支**没有被执行过**。

为让下次构建真正复用缓存，需处理一个必然问题：abuild-keygen 用 `umask 0007` 生成私钥
（owner pmos=12345），actions/cache 还原后属主变成 runner，pmos 读不到私钥，签名会失败。

本次在 Trust restored abuild key 步骤里对 config_abuild 一并 `chown 12345` + `chmod u+rwX,g+rX`。
本轮预期：命中 kernel-v2 缓存 → 不重编内核 → 直接复用 apk 与密钥完成打包。
