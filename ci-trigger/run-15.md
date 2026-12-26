# CI trigger #15 —— abuild 签名密钥随包缓存

run 51913104458 证明索引能被重建，但重建时 apk 自己拒绝缓存的内核包：
`ERROR: linux-postmarketos-qcom-sdm845-7.1_rc1-r1.apk: UNTRUSTED signature`，
进而 `perseus-tweaks: Failed to create index`。

根因：abuild 签名密钥是每台 runner 随机生成的，只缓存 packages 不缓存 config_abuild，
新 runner 拿不到公钥。pmbootstrap 也只在“首次生成密钥”时自动把公钥复制进 config_apk_keys。

本次：
1. actions/cache 同时缓存 `pmos-work/config_abuild`，key 升级为 `kernel-v2-*` 强制一次失效；
2. 新步骤把恢复的公钥复制到 `config_apk_keys`（挂载为 /etc/apk/keys），让缓存的 apk 可验证；
3. 不再删 APKINDEX——密钥可信后原索引签名即可通过。
