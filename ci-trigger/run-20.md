# CI trigger #20 —— perseus FTS5 触摸修复 v2（run-19 上机仍不行：错误事件 0xf3）

run-19（commit a8163932）内核已部署，触摸仍无响应：
- 触摸时 IRQ 正常计数，但 stmfts 反复打印 error code: 0xffffffffffff；
- 对照 xgd16/device-monitor（同为 MIX 3 / 7.1.0-rc1-sdm845）的实测修复，补上：
  * 上电前先拉复位，保持 500ms，释放后等 100ms；
  * stmfts5_configure 轮询 CONTROLLER_READY（最多 20×25ms）；
  * input_open 在 scan mode 0xff 后补发 MS_MT_SENSE_ON(0x93)；
  * resume 后重新下发 scan mode + 0x93；增加 shutdown 回调；
  * 错误事件打印原始 8 字节 FIFO 数据，便于确认是芯片错误事件还是读回垃圾；
- 同时修复 disable-i2c-dma.py：原脚本只匹配基础 dtsi 节点、在 perseus 上找不到节点
  返回 1，被后续 stmfts-fix.py 成功掩盖；现改为在 &i2c14 覆盖节点里
  /delete-property/ dmas 与 dma-names，并在 APKBUILD prepare() 中对每一步 || exit 1；
- 内核 pkgrel +2 → +3（r3）强制重编缓存。
