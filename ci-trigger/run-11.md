# CI trigger #11 —— 修复缓存的 APKINDEX 签名失效

run 51905660293 失败在 Install 步骤，真实原因：actions/cache 还原的 packages 目录带着上一次构建机的 APKINDEX.tar.gz，
签名来自另一台 runner 的临时 abuild 私钥，本次 apk 直接拒绝（UNTRUSTED signature）。

workflow 新增 Drop stale package index 步骤，在复用内核包之后删除所有 APKINDEX.tar.gz，让 apk 按当前 runner 的 key 重建索引。
固件兼容链接（Xiaomi/perseus 大小写）与 root 公钥仍随本次 full 构建一起产出。
