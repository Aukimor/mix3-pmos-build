# CI trigger #3

修复上一轮的问题后重新触发。

上一轮（51801052706）：内核编译成功、镜像导出成功，但第 13 步 `Assert Landlock` 失败，
导致 `Upload artifacts` 被跳过，产物没保存下来。

这一轮改了三处：

1. `parse-bootimg-config.py` 支持内核被压缩的情况（先在明文找 IKCFG_ST，再逐个尝试内嵌 gzip 流）；
2. 调整为**先上传产物、再断言**，断言失败也能拿到镜像；
3. 断言诊断写进 `$RUNNER_TEMP/diag.txt`，并由新步骤追加到 issue #1，方便无鉴权读取。

另加了 ccache 缓存，后续重建会更快。
